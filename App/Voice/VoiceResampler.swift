import AVFoundation

/// Keep the tap's reusable buffers out of the inference queue. Only the
/// immutable input format is consulted on the tap thread.
final class VoiceResampler {
    enum Failure: Error { case conversion }

    private let inputFormat: AVAudioFormat
    private let converter: AVAudioConverter

    init?(format: AVAudioFormat) {
        guard format.channelCount > 0, format.sampleRate > 0,
              let target = AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1),
              let converter = AVAudioConverter(from: format, to: target) else { return nil }
        self.inputFormat = format
        self.converter = converter
    }

    func copyInput(_ buffer: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
        guard buffer.format == inputFormat, buffer.frameLength > 0,
              let copy = AVAudioPCMBuffer(pcmFormat: inputFormat, frameCapacity: buffer.frameLength)
        else { return nil }
        copy.frameLength = buffer.frameLength
        let from = UnsafeMutableAudioBufferListPointer(buffer.mutableAudioBufferList)
        let to = UnsafeMutableAudioBufferListPointer(copy.mutableAudioBufferList)
        guard from.count == to.count else { return nil }
        for (src, dst) in zip(from, to) {
            guard let input = src.mData, let output = dst.mData, src.mDataByteSize == dst.mDataByteSize
            else { return nil }
            memcpy(output, input, Int(src.mDataByteSize))
        }
        return copy
    }

    /// Called serially, once per buffer and once with nil to flush the tail.
    func convert(_ input: AVAudioPCMBuffer?) throws -> AVAudioPCMBuffer? {
        let rate = converter.outputFormat.sampleRate / inputFormat.sampleRate
        let capacity = AVAudioFrameCount(ceil(Double(input?.frameLength ?? 0) * rate)) + 256
        guard let pcm = AVAudioPCMBuffer(pcmFormat: converter.outputFormat, frameCapacity: capacity)
        else { throw Failure.conversion }
        var provided = false
        var error: NSError?
        let status = converter.convert(to: pcm, error: &error) { _, state in
            guard let input else { state.pointee = .endOfStream; return nil }
            guard !provided else { state.pointee = .noDataNow; return nil }
            provided = true
            state.pointee = .haveData
            return input
        }
        if let error { throw error }
        guard status != .error else { throw Failure.conversion }
        return pcm.frameLength == 0 ? nil : pcm
    }
}
