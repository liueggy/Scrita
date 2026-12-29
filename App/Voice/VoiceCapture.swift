import AVFoundation
import Foundation

enum VoiceOutput: Sendable {
    case partial(String, Double)
    case final(String)
    case failed
}

@MainActor
final class VoiceCapture {
    enum CaptureError: Error { case unavailable }

    private let engine = AVAudioEngine()
    private var pipe: VoiceAudioPipe?
    private var restore: (() -> Void)?
    private var tapped = false

    func start(language: String, report: @escaping @MainActor @Sendable (VoiceOutput) -> Void) throws {
        let audio = AVAudioSession.sharedInstance()
        let category = audio.category, mode = audio.mode, options = audio.categoryOptions
        do {
            try audio.setCategory(.record, mode: .measurement, options: [.allowBluetooth])
            restore = {
                try? audio.setActive(false, options: .notifyOthersOnDeactivation)
                try? audio.setCategory(category, mode: mode, options: options)
            }
            try audio.setActive(true)
            guard audio.isInputAvailable else { throw CaptureError.unavailable }
            let input = engine.inputNode
            let format = input.outputFormat(forBus: 0)
            guard format.channelCount > 0, format.sampleRate > 0,
                  let pipe = VoiceAudioPipe(format: format, language: language, report: report)
            else { throw CaptureError.unavailable }
            self.pipe = pipe
            input.installTap(onBus: 0, bufferSize: 2048, format: format, block: pipe.tap)
            tapped = true
            engine.prepare()
            try engine.start()
        } catch {
            cancel()
            throw error
        }
    }

    func finish() {
        stopInput()
        pipe?.finish()
    }

    func cancel() {
        stopInput()
        pipe?.cancel()
        pipe = nil
    }

    private func stopInput() {
        if tapped {
            engine.inputNode.removeTap(onBus: 0)
            engine.stop()
            tapped = false
        }
        restore?()
        restore = nil
    }
}

/// Only copy audio on the tap thread. Resampling, JSON decoding and inference
/// run serially. A bounded backlog fails visibly instead of dropping words.
private final class VoiceAudioPipe: @unchecked Sendable {
    private static let queue = DispatchQueue(label: "scrita.voice.inference", qos: .userInitiated)
    private let slots = DispatchSemaphore(value: 24)
    private let stopped = DispatchWorkItem {}
    private let converter: AVAudioConverter
    private let report: @MainActor @Sendable (VoiceOutput) -> Void
    private var stream: TinyASRStream?

    init?(format: AVAudioFormat, language: String,
          report: @escaping @MainActor @Sendable (VoiceOutput) -> Void) {
        guard let target = AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1),
              let converter = AVAudioConverter(from: format, to: target) else { return nil }
        self.converter = converter
        self.report = report
        Self.queue.async {
            guard !self.stopped.isCancelled else { return }
            do {
                self.stream = try TinyASRStream(model: VoiceModelFiles.model, vad: VoiceModelFiles.vad,
                                                language: language)
            } catch { self.fail() }
        }
    }

    var tap: AVAudioNodeTapBlock {
        { [weak self] buffer, _ in self?.enqueue(buffer) }
    }

    private func enqueue(_ buffer: AVAudioPCMBuffer) {
        guard !stopped.isCancelled, buffer.frameLength > 0 else { return }
        guard slots.wait(timeout: .now()) == .success else { fail(); return }
        guard buffer.format == converter.inputFormat,
              let copy = AVAudioPCMBuffer(pcmFormat: buffer.format, frameCapacity: buffer.frameLength)
        else { slots.signal(); fail(); return }
        copy.frameLength = buffer.frameLength
        let from = UnsafeMutableAudioBufferListPointer(buffer.mutableAudioBufferList)
        let to = UnsafeMutableAudioBufferListPointer(copy.mutableAudioBufferList)
        for (src, dst) in zip(from, to) {
            guard let input = src.mData, let output = dst.mData, src.mDataByteSize <= dst.mDataByteSize
            else { slots.signal(); fail(); return }
            memcpy(output, input, Int(src.mDataByteSize))
        }
        Self.queue.async {
            defer { self.slots.signal() }
            guard !self.stopped.isCancelled, let stream = self.stream else { return }
            do { try self.convert(copy, with: stream) } catch { self.fail() }
        }
    }

    private func convert(_ input: AVAudioPCMBuffer?, with stream: TinyASRStream) throws {
        let rate = converter.outputFormat.sampleRate / converter.inputFormat.sampleRate
        let capacity = AVAudioFrameCount(ceil(Double(input?.frameLength ?? 0) * rate)) + 256
        guard let pcm = AVAudioPCMBuffer(pcmFormat: converter.outputFormat, frameCapacity: capacity) else {
            throw VoiceCapture.CaptureError.unavailable
        }
        var provided = false
        var error: NSError?
        let status = converter.convert(to: pcm, error: &error) { _, state in
            guard let input else { state.pointee = .endOfStream; return nil }
            guard !provided else { state.pointee = .noDataNow; return nil }
            provided = true
            state.pointee = .haveData
            return input
        }
        guard status != .error else { throw VoiceCapture.CaptureError.unavailable }
        guard let channel = pcm.floatChannelData?[0], pcm.frameLength > 0 else { return }
        let samples = UnsafeBufferPointer(start: channel, count: Int(pcm.frameLength))
        let text = try stream.push(samples)
        let magnitude = samples.reduce(0.0) { $0 + Double($1 * $1) } / Double(samples.count)
        emit(.partial(text, min(1, sqrt(magnitude) * 9)))
    }

    func finish() {
        Self.queue.async {
            guard !self.stopped.isCancelled, let stream = self.stream else { return }
            defer { self.stream = nil }
            do {
                try self.convert(nil, with: stream)
                self.emit(.final(try stream.finish()))
            } catch { self.fail() }
        }
    }

    func cancel() {
        stopped.cancel()
        Self.queue.async { self.stream = nil }
    }

    private func fail() {
        guard !stopped.isCancelled else { return }
        cancel()
        emit(.failed)
    }

    private func emit(_ event: VoiceOutput) {
        DispatchQueue.main.async { [report] in report(event) }
    }
}
