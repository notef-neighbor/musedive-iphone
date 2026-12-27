#if !targetEnvironment(simulator)
import Foundation
import CoreImage
import CoreMedia
import Darwin

// One listener per explicit preparation. Closing the peer wakes a blocked read on Stop.
final class ReplayReceiver: @unchecked Sendable {
    private let io = DispatchQueue(label: "MuseDive.broadcast")
    private let lock = NSLock()
    private var peer: Int32 = -1
    private var listener: DispatchSourceRead?
    private var path: String?

    func start(path: String? = nil, queue: DispatchQueue, frame: @escaping (CVPixelBuffer, Double) -> Void,
               ready: @escaping @MainActor () -> Void, ended: @escaping @MainActor () async -> Void) throws {
        let path = try path ?? ReplayChannel.socketPath()
        let fd = try ReplayChannel.open(path, server: true)
        self.path = path
        let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: io)
        listener = source
        source.setCancelHandler { close(fd) }
        source.setEventHandler { [weak self] in
            guard let self else { return }
            let client = accept(fd, nil, nil)
            guard client >= 0 else { return }
            self.lock.lock()
            guard let active = self.listener else { self.lock.unlock(); close(client); return }
            active.cancel()
            self.peer = client
            self.lock.unlock()
            defer {
                self.lock.lock()
                self.peer = -1
                close(client)
                self.lock.unlock()
                Task { @MainActor in await ended() }
            }
            let context = CIContext(options: [.cacheIntermediates: false])
            var first = true
            while true {
                do {
                    let (data, stamp) = try ReplayChannel.receive(from: client)
                    guard (0...1).contains(CMClockGetTime(CMClockGetHostTimeClock()).seconds - stamp) else { return }
                    try autoreleasepool {
                        guard let image = CIImage(data: data), image.extent.width > 0, image.extent.height > 0,
                              image.extent.width <= 768, image.extent.height <= 768 else { throw ReplayChannel.Failure.invalidFrame }
                        var buffer: CVPixelBuffer?
                        guard CVPixelBufferCreate(nil, Int(image.extent.width), Int(image.extent.height),
                                                  kCVPixelFormatType_32BGRA, [kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary,
                                                  &buffer) == kCVReturnSuccess, let buffer else { throw ReplayChannel.Failure.invalidFrame }
                        context.render(image, to: buffer)
                        queue.sync { frame(buffer, stamp) }
                    }
                    if first { first = false; Task { @MainActor in ready() } }
                } catch { return }
            }
        }
        source.resume()
    }

    func stop() {
        lock.lock(); defer { lock.unlock() }
        listener?.cancel()
        listener = nil
        if let path { unlink(path); self.path = nil }
        if peer >= 0 { shutdown(peer, SHUT_RDWR) }
    }
    deinit { stop() }
}
#endif
