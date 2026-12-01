import Foundation
import GlowlineCore

final class PluginRunner {
    struct State {
        var lastRun: Date?
        var lastError: String?
        var commandCount: Int = 0
    }

    static let timeoutSeconds: TimeInterval = 10
    static let rescanInterval: TimeInterval = 30

    let directory: String
    private let onCommands: ([Command]) -> Void
    private let onStatusChange: () -> Void
    private(set) var enabled = false
    private(set) var specs: [PluginSpec] = []
    private var timers: [String: Timer] = [:]
    private var states: [String: State] = [:]
    private var inFlight: Set<String> = []
    private var activeSources: Set<String> = []
    private var rescanTimer: Timer?

    init(directory: String = Paths.plugins, onCommands: @escaping ([Command]) -> Void, onStatusChange: @escaping () -> Void) {
        self.directory = directory
        self.onCommands = onCommands
        self.onStatusChange = onStatusChange
        specs = PluginSpec.discover(in: directory)
    }

    func setEnabled(_ on: Bool) {
        if enabled == on { return }
        enabled = on
        if on {
            reload()
            rescanTimer = Timer.scheduledTimer(withTimeInterval: PluginRunner.rescanInterval, repeats: true) { [weak self] _ in
                self?.reload()
            }
        } else {
            stopAll()
        }
        onStatusChange()
    }

    func stopAll() {
        rescanTimer?.invalidate()
        rescanTimer = nil
        for timer in timers.values { timer.invalidate() }
        timers.removeAll()
        let toClear = activeSources.sorted()
        activeSources.removeAll()
        if !toClear.isEmpty {
            onCommands(toClear.map { .clear(source: $0) })
        }
    }

    func reload() {
        let discovered = PluginSpec.discover(in: directory)
        let byPath = Dictionary(uniqueKeysWithValues: discovered.map { ($0.path, $0) })
        let oldByPath = Dictionary(uniqueKeysWithValues: specs.map { ($0.path, $0) })
        specs = discovered

        for (path, old) in oldByPath where byPath[path] == nil {
            timers[path]?.invalidate()
            timers[path] = nil
            states[path] = nil
            if activeSources.remove(old.source) != nil {
                onCommands([.clear(source: old.source)])
            }
        }

        guard enabled else {
            onStatusChange()
            return
        }

        for spec in discovered {
            if let old = oldByPath[spec.path], old == spec, timers[spec.path] != nil {
                continue
            }
            if let old = oldByPath[spec.path], old.source != spec.source, activeSources.remove(old.source) != nil {
                onCommands([.clear(source: old.source)])
            }
            timers[spec.path]?.invalidate()
            timers[spec.path] = Timer.scheduledTimer(withTimeInterval: spec.interval, repeats: true) { [weak self] _ in
                self?.run(spec)
            }
            run(spec)
        }
        onStatusChange()
    }

    private func run(_ spec: PluginSpec) {
        guard enabled, !inFlight.contains(spec.path) else { return }
        inFlight.insert(spec.path)
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let outcome = PluginRunner.execute(spec, timeout: PluginRunner.timeoutSeconds)
            DispatchQueue.main.async {
                guard let self else { return }
                self.inFlight.remove(spec.path)
                guard self.enabled, self.specs.contains(where: { $0.path == spec.path }) else { return }
                self.states[spec.path] = State(lastRun: Date(), lastError: outcome.error, commandCount: outcome.commands.count)
                if outcome.error == nil {
                    if outcome.commands.isEmpty {
                        if self.activeSources.remove(spec.source) != nil {
                            self.onCommands([.clear(source: spec.source)])
                        }
                    } else {
                        self.activeSources.insert(spec.source)
                        self.onCommands(outcome.commands)
                    }
                }
                self.onStatusChange()
            }
        }
    }

    private static func execute(_ spec: PluginSpec, timeout: TimeInterval) -> (commands: [Command], error: String?) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: spec.path)
        let outPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = FileHandle.nullDevice

        let lock = NSLock()
        var output = Data()
        var timedOut = false
        let readGroup = DispatchGroup()
        readGroup.enter()
        DispatchQueue.global(qos: .utility).async {
            let data = outPipe.fileHandleForReading.readDataToEndOfFile()
            lock.lock()
            output = data
            lock.unlock()
            readGroup.leave()
        }

        do {
            try process.run()
        } catch {
            try? outPipe.fileHandleForWriting.close()
            try? outPipe.fileHandleForReading.close()
            return ([], "failed to launch")
        }
        try? outPipe.fileHandleForWriting.close()

        let killer = DispatchWorkItem {
            if process.isRunning {
                lock.lock()
                timedOut = true
                lock.unlock()
                process.terminate()
                let pid = process.processIdentifier
                DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 0.5) {
                    if process.isRunning && pid > 0 { kill(pid, SIGKILL) }
                }
            }
        }
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + timeout, execute: killer)
        process.waitUntilExit()
        killer.cancel()
        _ = readGroup.wait(timeout: .now() + 1)
        try? outPipe.fileHandleForReading.close()

        lock.lock()
        let wasTimedOut = timedOut
        let rawData = output
        lock.unlock()

        if wasTimedOut {
            return ([], "timed out after \(Int(timeout))s")
        }
        if process.terminationStatus != 0 {
            return ([], "exited with status \(process.terminationStatus)")
        }
        let text = String(decoding: rawData, as: UTF8.self)
        let commands = PluginOutput.parse(text, pluginName: spec.name, defaultZone: spec.zone)
        return (commands, nil)
    }

    func statusEntries() -> [[String: Any]] {
        specs.map { spec in
            var entry: [String: Any] = [
                "name": spec.name,
                "source": spec.source,
                "interval": Int(spec.interval),
                "zone": spec.zone.rawValue,
            ]
            if let state = states[spec.path] {
                if let at = state.lastRun { entry["lastRun"] = Int(at.timeIntervalSince1970) }
                if let err = state.lastError { entry["error"] = err }
                entry["commands"] = state.commandCount
            }
            return entry
        }
    }

    var note: String {
        let count = specs.count
        if !enabled {
            return count == 0
                ? "Off. Put executable scripts in plugins/ and turn on to run them."
                : "Off. \(count) executable script\(count == 1 ? "" : "s") found in plugins/."
        }
        if count == 0 {
            return "On. No executable scripts found in plugins/ yet."
        }
        let failures = specs.compactMap { states[$0.path]?.lastError }.count
        if failures > 0 {
            return "On. Running \(count) script\(count == 1 ? "" : "s") (\(failures) with errors)."
        }
        return "On. Running \(count) script\(count == 1 ? "" : "s") from plugins/."
    }
}
