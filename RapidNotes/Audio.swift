import AVFoundation
import ScreenCaptureKit

// Keep system sound separate so playback speed and seeking apply to both tracks.
final class SystemTrack: NSObject, SCStreamOutput, SCStreamDelegate {
    var stream: SCStream?
    private var file: AVAudioFile?
    private let url: URL
    private var started: Double?
    private var pauseStart: Double?
    private var pausedTime = 0.0
    var failure: ((Error) -> Void)?
    init(url: URL) { self.url = url }
    private var now: Double { ProcessInfo.processInfo.systemUptime }
    func start() async throws {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let display = content.displays.first else { throw failureMessage("No display is available for system sound.") }
        let filter = SCContentFilter(display: display, excludingWindows: [])
        let config = SCStreamConfiguration()
        config.capturesAudio = true
        config.excludesCurrentProcessAudio = true
        config.sampleRate = 48000
        config.channelCount = 2
        config.width = 2
        config.height = 2
        config.minimumFrameInterval = CMTime(seconds: 1, preferredTimescale: 1)
        let capture = SCStream(filter: filter, configuration: config, delegate: self)
        try capture.addStreamOutput(self, type: .audio, sampleHandlerQueue: .main)
        stream = capture
        try await capture.startCapture()
    }
    func begin() { started = now }
    func pause() { pauseStart = now }
    func resume() { if let p = pauseStart { pausedTime += now - p }; pauseStart = nil }
    func finish() {
        started = nil
        file = nil
        if let capture = stream { Task { try? await capture.stopCapture() } }
        stream = nil
    }
    func stream(_ stream: SCStream, didStopWithError error: Error) {
        DispatchQueue.main.async { if self.started != nil { self.failure?(error) } }
    }
    func stream(_ stream: SCStream, didOutputSampleBuffer sample: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .audio, let start = started, pauseStart == nil,
              let desc = sample.formatDescription, let asbd = CMAudioFormatDescriptionGetStreamBasicDescription(desc),
              let format = AVAudioFormat(streamDescription: asbd), sample.numSamples > 0,
              let pcm = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: UInt32(sample.numSamples)) else { return }
        pcm.frameLength = pcm.frameCapacity
        guard CMSampleBufferCopyPCMDataIntoAudioBufferList(sample, at: 0, frameCount: Int32(sample.numSamples), into: pcm.mutableAudioBufferList) == noErr else { return }
        do {
            if file == nil { file = try AVAudioFile(forWriting: url, settings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: format.sampleRate,
                AVNumberOfChannelsKey: Int(format.channelCount), AVEncoderBitRateKey: 96000
            ], commonFormat: format.commonFormat, interleaved: format.isInterleaved) }
            guard let file else { return }
            let target = Int64((now - start - pausedTime) * format.sampleRate) - Int64(sample.numSamples)
            var gap = target - file.length
            if gap > Int64(format.sampleRate * 0.1), let silence = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4096) {
                while gap > 0 {
                    silence.frameLength = UInt32(min(gap,4096))
                    for buffer in UnsafeMutableAudioBufferListPointer(silence.mutableAudioBufferList) {
                        if let data = buffer.mData { memset(data, 0, Int(buffer.mDataByteSize)) }
                    }
                    try file.write(from: silence)
                    gap -= Int64(silence.frameLength)
                }
            }
            try file.write(from: pcm)
        } catch { started = nil; failure?(error) }
    }
}
func failureMessage(_ message: String) -> NSError {
    NSError(domain: "RapidNotes", code: 1, userInfo: [NSLocalizedDescriptionKey:message])
}
