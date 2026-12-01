import Darwin
import Foundation

public enum Paths {
    static var support: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Glowline")
    }

    public static var socket: String {
        if let p = ProcessInfo.processInfo.environment["GLOWLINE_SOCK"], !p.isEmpty { return p }
        return support.appendingPathComponent("glowline.sock").path
    }

    public static var home: String {
        if let p = ProcessInfo.processInfo.environment["GLOWLINE_HOME"], !p.isEmpty { return p }
        return support.path
    }

    public static var rules: String {
        (home as NSString).appendingPathComponent("rules.json")
    }

    public static var layout: String {
        (home as NSString).appendingPathComponent("layout.json")
    }

    public static var plugins: String {
        (home as NSString).appendingPathComponent("plugins")
    }
}

public enum UnixSocket {
    static func address(_ path: String) -> sockaddr_un? {
        var a = sockaddr_un()
        a.sun_family = sa_family_t(AF_UNIX)
        let bytes = Array(path.utf8)
        guard bytes.count < MemoryLayout.size(ofValue: a.sun_path) else { return nil }
        withUnsafeMutableBytes(of: &a.sun_path) { p in
            for (i, b) in bytes.enumerated() { p[i] = b }
        }
        return a
    }

    static func with(_ a: sockaddr_un, _ body: (UnsafePointer<sockaddr>, socklen_t) -> Int32) -> Int32 {
        var a = a
        return withUnsafePointer(to: &a) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { body($0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
    }

    public static func connect(_ path: String) -> Int32? {
        guard let a = address(path) else { return nil }
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { return nil }
        if with(a, { Darwin.connect(fd, $0, $1) }) != 0 {
            close(fd)
            return nil
        }
        var on: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
        return fd
    }

    public static func listen(_ path: String) -> Int32? {
        guard let a = address(path) else { return nil }
        let dir = (path as NSString).deletingLastPathComponent
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        unlink(path)
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { return nil }
        let old = umask(0o177)
        let bound = with(a) { Darwin.bind(fd, $0, $1) }
        umask(old)
        guard bound == 0, chmod(path, 0o600) == 0, Darwin.listen(fd, 16) == 0 else {
            close(fd)
            return nil
        }
        return fd
    }

    public static func request(_ path: String, _ lines: [String]) -> String? {
        guard let fd = connect(path) else { return nil }
        defer { close(fd) }
        var tv = timeval(tv_sec: 3, tv_usec: 0)
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))
        let out = Array(lines.map { $0 + "\n" }.joined().utf8)
        guard out.withUnsafeBytes({ write(fd, $0.baseAddress, $0.count) }) == out.count else { return nil }
        var got: [UInt8] = []
        var buf = [UInt8](repeating: 0, count: 4096)
        while !got.contains(10) {
            let n = read(fd, &buf, buf.count)
            if n <= 0 { break }
            got.append(contentsOf: buf[0..<n])
        }
        let end = got.firstIndex(of: 10) ?? got.count
        return got.isEmpty ? nil : String(decoding: got[0..<end], as: UTF8.self)
    }
}
