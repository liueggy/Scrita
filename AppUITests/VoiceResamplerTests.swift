import AVFoundation
import XCTest

/// Exercise the app's actual AVAudioConverter on iOS without microphone access
/// or model downloads. Include a short last buffer, like lifting mid-tap.
final class VoiceResamplerTests: XCTestCase {
    func testDeviceAndHeadsetRatesPreserveDurationAndPitch() throws {
        let formats: [(Double, AVAudioChannelCount)] = [(48_000, 1), (44_100, 2), (16_000, 1), (8_000, 1)]
        for (rate, channels) in formats {
            let format = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: rate, channels: channels))
            let resampler = try XCTUnwrap(VoiceResampler(format: format))
            let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 2048))
            var samples = [Float]()
            func collect(_ output: AVAudioPCMBuffer?) throws {
                guard let output else { return }
                XCTAssertEqual(output.format.sampleRate, 16_000)
                XCTAssertEqual(output.format.channelCount, 1)
                let floats = try XCTUnwrap(output.floatChannelData)
                samples.append(contentsOf: UnsafeBufferPointer(start: floats[0], count: Int(output.frameLength)))
            }

            for start in stride(from: 0, to: Int(rate), by: 2048) {
                let frames = min(2048, Int(rate) - start)
                buffer.frameLength = AVAudioFrameCount(frames)
                let floats = try XCTUnwrap(buffer.floatChannelData)
                for index in 0..<frames {
                    let value = Float(sin(2 * Double.pi * 330 * Double(start + index) / rate)) * 0.25
                    for channel in 0..<Int(channels) { floats[channel][index] = value }
                }
                let copy = try XCTUnwrap(resampler.copyInput(buffer))
                // Hardware can immediately reuse the tap buffer.
                for channel in 0..<Int(channels) {
                    floats[channel].update(repeating: 0, count: frames)
                }
                try collect(resampler.convert(copy))
            }
            try collect(resampler.convert(nil))
            let crossings = zip(samples, samples.dropFirst()).filter { $0.0 <= 0 && $0.1 > 0 }.count
            XCTAssertEqual(Double(samples.count), 16_000, accuracy: 128, "Input rate \(rate)")
            XCTAssertEqual(Double(crossings), 330, accuracy: 5, "Input rate \(rate)")
            XCTAssertTrue(samples.allSatisfy { $0.isFinite })
        }
    }

    func testEmptyAndChangedRouteBuffersAreRejected() throws {
        let input = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1))
        let changed = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1))
        let resampler = try XCTUnwrap(VoiceResampler(format: input))
        let empty = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: input, frameCapacity: 64))
        XCTAssertNil(resampler.copyInput(empty))
        let other = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: changed, frameCapacity: 64))
        other.frameLength = 64
        XCTAssertNil(resampler.copyInput(other))
    }
}
