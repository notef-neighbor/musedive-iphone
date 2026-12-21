import ReplayKit
import CoreImage
import Darwin

final class SampleHandler: RPBroadcastSampleHandler {
    private let context = CIContext(options: [.cacheIntermediates: false])
    private var fd: Int32 = -1
    private var last = -Double.infinity
    private var monitor: DispatchSourceRead?
    private let lock = NSLock()

    override func broadcastStarted(withSetupInfo setupInfo: [String: NSObject]?) {
        do {
            let socket = try ReplayChannel.open(ReplayChannel.socketPath(), server: false)
            let source = DispatchSource.makeReadSource(fileDescriptor: socket, queue: .global())
            source.setCancelHandler { close(socket) }
            source.setEventHandler { [weak self] in self?.finish() }
            lock.lock()
            fd = socket
            monitor = source
            lock.unlock()
            source.resume()
        } catch { finishBroadcastWithError(error) }
    }

    override func processSampleBuffer(_ sampleBuffer: CMSampleBuffer, with type: RPSampleBufferType) {
        guard type == .video, let pixels = sampleBuffer.imageBuffer else { return }
        let now = CMClockGetTime(CMClockGetHostTimeClock()).seconds
        guard now - last >= 1.0 / 15 else { return }
        last = now
        let image = CIImage(cvPixelBuffer: pixels)
        let scale = min(1, 768 / max(image.extent.width, image.extent.height))
        let small = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let rect = CGRect(x: 0, y: 0, width: floor(small.extent.width), height: floor(small.extent.height))
        guard let jpeg = context.jpegRepresentation(of: small.cropped(to: rect), colorSpace: CGColorSpaceCreateDeviceRGB(),
                options: [CIImageRepresentationOption(rawValue: kCGImageDestinationLossyCompressionQuality as String): 0.85]) else { return }
        do {
            lock.lock(); defer { lock.unlock() }
            guard fd >= 0 else { return }
            try ReplayChannel.sendFrame(jpeg, at: now, to: fd)
        } catch { finish() }
    }

    private func finish() {
        if disconnect() {
            finishBroadcastWithError(NSError(domain: "MuseDive", code: 1, userInfo: [NSLocalizedDescriptionKey: "MuseDive stopped screen sharing."]))
        }
    }
    private func disconnect() -> Bool {
        lock.lock(); defer { lock.unlock() }
        guard fd >= 0 else { return false }
        fd = -1
        monitor?.cancel()
        monitor = nil
        return true
    }
    override func broadcastPaused() { finish() }
    override func broadcastFinished() { _ = disconnect() }
}
