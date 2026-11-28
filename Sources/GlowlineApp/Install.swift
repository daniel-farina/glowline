import AppKit
import ServiceManagement
import SwiftUI

enum CommandLineTool {
    static var bundled: String? {
        let p = Bundle.main.bundlePath + "/Contents/Resources/bin/glowline"
        return FileManager.default.isExecutableFile(atPath: p) ? p : nil
    }

    static var userBin: String { NSHomeDirectory() + "/.local/bin" }

    static func command(_ tool: String, into dir: String) -> String {
        "mkdir -p \"\(dir)\" && ln -sf \"\(tool)\" \"\(dir)/glowline\""
    }

    static func link(_ tool: String, into dir: String) throws {
        let fm = FileManager.default
        try fm.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let dest = dir + "/glowline"
        if (try? fm.destinationOfSymbolicLink(atPath: dest)) != nil || fm.fileExists(atPath: dest) {
            try fm.removeItem(atPath: dest)
        }
        try fm.createSymbolicLink(atPath: dest, withDestinationPath: tool)
    }

    static func ask() {
        let a = NSAlert()
        guard let tool = bundled else {
            a.messageText = "The command line tool is not in this build"
            a.informativeText = "Build Glowline with scripts/bundle.sh, or download a release, to get the glowline command."
            a.runModal()
            return
        }
        let system = command(tool, into: "/usr/local/bin")
        a.messageText = "Install the glowline command"
        a.informativeText = "The command lives inside the app. Glowline can link it into \(userBin), which needs no password. Make sure that folder is on your PATH.\n\nFor /usr/local/bin, copy the command and run it in a terminal with sudo:\n\n\(system)"
        a.addButton(withTitle: "Link in ~/.local/bin")
        a.addButton(withTitle: "Copy Command")
        a.addButton(withTitle: "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        switch a.runModal() {
        case .alertFirstButtonReturn:
            let done = NSAlert()
            do {
                try link(tool, into: userBin)
                done.messageText = "Linked"
                done.informativeText = "\(userBin)/glowline now points at this app. Try: glowline demo"
            } catch {
                done.messageText = "Could not link the command"
                done.informativeText = error.localizedDescription
            }
            done.runModal()
        case .alertSecondButtonReturn:
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString("sudo sh -c '\(system)'", forType: .string)
        default:
            break
        }
    }
}

enum LoginItem {
    static var enabled: Bool { SMAppService.mainApp.status == .enabled }

    static func set(_ on: Bool) -> String? {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            return nil
        } catch {
            return error.localizedDescription
        }
    }
}

struct StartupSection: View {
    @State private var atLogin = LoginItem.enabled
    @State private var problem: String?

    var body: some View {
        Section("Startup") {
            Toggle("Open at login", isOn: Binding(get: { atLogin }, set: { on in
                problem = LoginItem.set(on)
                atLogin = LoginItem.enabled
            }))
            if let problem {
                Text(problem).font(.caption).foregroundStyle(.secondary)
            }
            Button("Install Command Line Tool...") { CommandLineTool.ask() }
            Text("Puts the glowline command on your PATH so scripts and other apps can post to the bar.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}
