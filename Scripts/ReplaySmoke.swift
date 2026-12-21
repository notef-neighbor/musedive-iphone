// Host-side integration test. Only a synthetic colour tile travels through the socket.
import Foundation
import CoreImage
import CoreMedia
import Darwin

@main
struct ReplaySmoke {
    static var now: Double { CMClockGetTime(CMClockGetHostTimeClock()).seconds }

    @MainActor
    static func main() async throws {
        let path = "/tmp/md-\(UUID().uuidString)"
        let queue = DispatchQueue(label: "test.frames")
        let context = CIContext()
        let image = CIImage(color: .red).cropped(to: CGRect(x: 0, y: 0, width: 128, height: 192))
        let data = context.jpegRepresentation(of: image, colorSpace: CGColorSpaceCreateDeviceRGB())!
        for mode in ["stop", "disconnect", "stale", "malformed", "truncated", "cancel"] {
            let receiver = ReplayReceiver()
            var ready = false, ended = false
            try receiver.start(path: path, queue: queue, frame: { buffer, _ in
                precondition(CVPixelBufferGetWidth(buffer) == 128 && CVPixelBufferGetHeight(buffer) == 192)
            }, ready: { ready = true }, ended: { ended = true })
            if mode == "cancel" {
                receiver.stop()
                precondition(!FileManager.default.fileExists(atPath: path))
                continue
            }
            let fd = try ReplayChannel.open(path, server: false)
            defer { close(fd) }
            let valid = mode == "stop" || mode == "disconnect"
            switch mode {
            case "truncated", "malformed":
                let header = [UInt64(mode == "truncated" ? 48 : ReplayChannel.maxBytes + 1), now.bitPattern]
                _ = header.withUnsafeBytes { Darwin.write(fd, $0.baseAddress!, $0.count) }
                shutdown(fd, SHUT_WR)
            default:
                try ReplayChannel.sendFrame(data, at: now - (valid ? 0 : 3), to: fd)
            }
            for _ in 0..<300 where !ready && !ended { try await Task.sleep(for: .milliseconds(10)) }
            precondition(ready == valid, mode)
            if mode == "disconnect" { shutdown(fd, SHUT_WR) } else if mode == "stop" { receiver.stop() }
            for _ in 0..<200 where !ended { try await Task.sleep(for: .milliseconds(10)) }
            precondition(ended, mode)
            receiver.stop()
            precondition(!FileManager.default.fileExists(atPath: path))
        }
        print("PASS ReplaySmoke (synthetic JPEG, Stop, disconnect, stale, oversized, truncated, cancel)")
    }
}
