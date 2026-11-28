import Darwin
import Foundation
import GlowlineCore

final class Server {
    let path: String
    let handle: (String) -> String?
    private var fd: Int32 = -1
    private var accepter: DispatchSourceRead?
    private var clients: [Int32: (DispatchSourceRead, [UInt8])] = [:]

    init(path: String, handle: @escaping (String) -> String?) {
        self.path = path
        self.handle = handle
    }

    func start() -> Bool {
        guard let l = UnixSocket.listen(path) else { return false }
        fd = l
        let src = DispatchSource.makeReadSource(fileDescriptor: l, queue: .main)
        src.setEventHandler { [weak self] in self?.accept() }
        src.resume()
        accepter = src
        return true
    }

    func stop() {
        accepter?.cancel()
        if fd >= 0 { close(fd) }
        unlink(path)
    }

    private func accept() {
        let c = Darwin.accept(fd, nil, nil)
        guard c >= 0 else { return }
        var on: Int32 = 1
        setsockopt(c, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
        let src = DispatchSource.makeReadSource(fileDescriptor: c, queue: .main)
        src.setEventHandler { [weak self] in self?.read(c) }
        src.setCancelHandler { close(c) }
        clients[c] = (src, [])
        src.resume()
    }

    private func drop(_ c: Int32) {
        clients[c]?.0.cancel()
        clients[c] = nil
    }

    private func read(_ c: Int32) {
        var buf = [UInt8](repeating: 0, count: 4096)
        let n = Darwin.read(c, &buf, buf.count)
        guard n > 0, var entry = clients[c] else { return drop(c) }
        entry.1.append(contentsOf: buf[0..<n])
        while let nl = entry.1.firstIndex(of: 10) {
            let line = String(decoding: entry.1[0..<nl], as: UTF8.self)
            entry.1.removeSubrange(0...nl)
            guard let reply = handle(line) else { continue }
            let out = Array((reply + "\n").utf8)
            _ = out.withUnsafeBytes { write(c, $0.baseAddress, $0.count) }
        }
        if entry.1.count > 65536 { return drop(c) }
        clients[c] = entry
    }
}
