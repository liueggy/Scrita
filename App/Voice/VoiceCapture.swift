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
            #if compiler(>=6.2)
            try audio.setCategory(.record, mode: .measurement, options: [.allowBluetoothHFP])
            #else
            try audio.setCategory(.record, mode: .measurement, options: [.allowBluetooth])
            #endif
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
    private let resampler: VoiceResampler
    private let report: @MainActor @Sendable (VoiceOutput) -> Void
    private var stream: TinyASRStream?

    init?(format: AVAudioFormat, language: String,
          report: @escaping @MainActor @Sendable (VoiceOutput) -> Void) {
        guard let resampler = VoiceResampler(format: format) else { return nil }
        self.resampler = resampler
        self.report = report
        Self.queue.async {
            guard !self.stopped.isCancelled else { return }
            do {
                let info = ProcessInfo.processInfo
                let lowPower = info.isLowPowerModeEnabled ||
                    info.thermalState == .serious || info.thermalState == .critical
                self.stream = try TinyASRStream(model: VoiceModelFiles.model, vad: VoiceModelFiles.vad,
                                                language: language, lowPower: lowPower)
            } catch { self.fail() }
        }
    }

    var tap: AVAudioNodeTapBlock {
        { [weak self] buffer, _ in self?.enqueue(buffer) }
    }

    private func enqueue(_ buffer: AVAudioPCMBuffer) {
        guard !stopped.isCancelled, buffer.frameLength > 0 else { return }
        guard slots.wait(timeout: .now()) == .success else { fail(); return }
        guard let copy = resampler.copyInput(buffer) else { slots.signal(); fail(); return }
        Self.queue.async {
            defer { self.slots.signal() }
            guard !self.stopped.isCancelled, let stream = self.stream else { return }
            do { try self.convert(copy, with: stream) } catch { self.fail() }
        }
    }

    private func convert(_ input: AVAudioPCMBuffer?, with stream: TinyASRStream) throws {
        guard let pcm = try resampler.convert(input), let channel = pcm.floatChannelData?[0] else { return }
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
