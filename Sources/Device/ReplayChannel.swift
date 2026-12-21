// Shared by the app and its ReplayKit upload extension. No TCP listener or screen files.
import Foundation
import Darwin

enum ReplayChannel {
    static let maxBytes = 2 * 1024 * 1024
    enum Failure: Error { case unavailable, disconnected, invalidFrame }

    static func socketPath() throws -> String {
        guard let group = Bundle.main.object(forInfoDictionaryKey: "ReplayGroup") as? String,
              let root = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)
        else { throw Failure.unavailable }
        return root.appendingPathComponent("md.sock").path
    }

    static func open(_ path: String, server: Bool) throws -> Int32 {
        var address = sockaddr_un()
        let bytes = path.utf8CString
        guard bytes.count <= MemoryLayout.size(ofValue: address.sun_path) else { throw Failure.unavailable }
        address.sun_family = sa_family_t(AF_UNIX)
        address.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: bytes.map { UInt8(bitPattern: $0) }) }
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { throw Failure.unavailable }
        var noSignal: Int32 = 1
        var limit = timeval(tv_sec: 2, tv_usec: 0)
        let size = socklen_t(address.sun_len)
        if server { unlink(path) }
        let result = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                server ? Darwin.bind(fd, $0, size) : Darwin.connect(fd, $0, size)
            }
        }
        guard result == 0, !server || listen(fd, 1) == 0,
              setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &noSignal, socklen_t(MemoryLayout.size(ofValue: noSignal))) == 0,
              setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &limit, socklen_t(MemoryLayout.size(ofValue: limit))) == 0
        else { close(fd); throw Failure.unavailable }
        return fd
    }

    static func sendFrame(_ data: Data, at stamp: Double, to fd: Int32) throws {
        guard !data.isEmpty, data.count <= maxBytes else { throw Failure.invalidFrame }
        var header = [UInt64(data.count), stamp.bitPattern]
        try header.withUnsafeMutableBytes { try transfer($0, fd, writing: true) }
        try data.withUnsafeBytes { try transfer(UnsafeMutableRawBufferPointer(mutating: $0), fd, writing: true) }
    }

    static func receive(from fd: Int32) throws -> (Data, Double) {
        var header = [UInt64](repeating: 0, count: 2)
        try header.withUnsafeMutableBytes { try transfer($0, fd, writing: false) }
        let stamp = Double(bitPattern: header[1])
        guard header[0] > 0, header[0] <= maxBytes, stamp.isFinite, stamp > 0 else { throw Failure.invalidFrame }
        var data = Data(count: Int(header[0]))
        try data.withUnsafeMutableBytes { try transfer($0, fd, writing: false) }
        return (data, stamp)
    }

    private static func transfer(_ buffer: UnsafeMutableRawBufferPointer, _ fd: Int32, writing: Bool) throws {
        var offset = 0
        while offset < buffer.count {
            let address = buffer.baseAddress!.advanced(by: offset)
            let n = writing ? Darwin.write(fd, address, buffer.count - offset) : Darwin.read(fd, address, buffer.count - offset)
            if n < 0 && errno == EINTR { continue }
            guard n > 0 else { throw Failure.disconnected }
            offset += n
        }
    }
}
