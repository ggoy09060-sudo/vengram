import Foundation
import AVFoundation
import OpusBinding
import AudioWaveform

/// The voice message format as Telegram records it: Ogg Opus, 48 kHz mono, 16-bit samples, written in
/// frames of 960 samples (TGOggOpusWriter, the recorder's encoder), with Telegram's 100-peak 5-bit
/// waveform.
enum VGOpusCodec {
    static let sampleRate: Double = 48000.0
    private static let frameSamples = 960

    /// Decodes an Ogg Opus stream to 48 kHz mono samples.
    static func decode(_ data: Data) -> [Int16]? {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("vg-opus-\(UInt64.random(in: 1 ... UInt64.max)).ogg")
        defer {
            try? FileManager.default.removeItem(at: url)
        }
        guard (try? data.write(to: url)) != nil, let reader = OggOpusReader(path: url.path) else {
            return nil
        }
        var result: [Int16] = []
        var buffer = [Int16](repeating: 0, count: 5760)
        while true {
            let capacity = Int32(buffer.count)
            let read = buffer.withUnsafeMutableBytes { raw -> Int32 in
                return reader.read(raw.baseAddress!, bufSize: capacity)
            }
            if read <= 0 {
                break
            }
            result.append(contentsOf: buffer[0 ..< min(buffer.count, Int(read))])
        }
        return result.isEmpty ? nil : result
    }

    /// Encodes 48 kHz mono samples as Ogg Opus; the duration is what the encoder wrote.
    static func encode(_ samples: [Int16]) -> (data: Data, duration: Double)? {
        let dataItem = TGDataItem()
        let writer = TGOggOpusWriter()
        guard writer.begin(with: dataItem) else {
            return nil
        }
        var frame = [Int16](repeating: 0, count: VGOpusCodec.frameSamples)
        var offset = 0
        while offset < samples.count {
            let valid = min(VGOpusCodec.frameSamples, samples.count - offset)
            for i in 0 ..< VGOpusCodec.frameSamples {
                frame[i] = i < valid ? samples[offset + i] : 0
            }
            let written = frame.withUnsafeMutableBytes { raw -> Bool in
                return writer.writeFrame(raw.bindMemory(to: UInt8.self).baseAddress, frameByteCount: UInt(raw.count))
            }
            if !written {
                return nil
            }
            offset += VGOpusCodec.frameSamples
        }
        guard writer.writeFrame(nil, frameByteCount: 0) else {
            return nil
        }
        return (dataItem.data(), writer.encodedDuration())
    }

    /// Telegram's voice waveform: 100 peaks scaled to 0…31, packed 5 bits each (as ManagedAudioRecorder).
    static func waveform(_ samples: [Int16]) -> Data? {
        guard !samples.isEmpty else {
            return nil
        }
        var peaks = [Int16](repeating: 0, count: 100)
        for (i, sample) in samples.enumerated() {
            let index = i * 100 / samples.count
            let value = sample == Int16.min ? Int16.max : abs(sample)
            if peaks[index] < value {
                peaks[index] = value
            }
        }
        let sum = peaks.reduce(Int64(0)) { $0 + Int64($1) }
        let calculatedPeak = max(Int64(2500), Int64(Double(sum) * 1.8 / 100.0))
        let scaled = peaks.map { peak -> Int16 in
            return Int16(clamping: min(31, min(Int64(peak), calculatedPeak) * 31 / calculatedPeak))
        }
        let raw = scaled.withUnsafeBufferPointer { Data(buffer: $0) }
        return AudioWaveform(bitstream: AudioWaveform(samples: raw, peak: 31).makeBitstream(), bitsPerSample: 5).makeBitstream()
    }

    /// The audio track of a media file (video, music) as 48 kHz mono samples; nil without an audio track.
    /// At most `maxSeconds` are read.
    static func extractAudio(url: URL, maxSeconds: Double) -> [Int16]? {
        let asset = AVURLAsset(url: url)
        guard let track = asset.tracks(withMediaType: .audio).first, let reader = try? AVAssetReader(asset: asset) else {
            return nil
        }
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: VGOpusCodec.sampleRate,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false
        ]
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: settings)
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else {
            return nil
        }
        reader.add(output)
        reader.timeRange = CMTimeRange(start: .zero, duration: CMTime(seconds: maxSeconds, preferredTimescale: 600))
        guard reader.startReading() else {
            return nil
        }
        var samples: [Int16] = []
        while let buffer = output.copyNextSampleBuffer() {
            guard let block = CMSampleBufferGetDataBuffer(buffer) else {
                continue
            }
            let length = CMBlockBufferGetDataLength(block)
            var chunk = [Int16](repeating: 0, count: length / 2)
            let status = chunk.withUnsafeMutableBytes { raw -> OSStatus in
                return CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: length - length % 2, destination: raw.baseAddress!)
            }
            if status == kCMBlockBufferNoErr {
                samples.append(contentsOf: chunk)
            }
        }
        if reader.status == .failed || samples.isEmpty {
            return nil
        }
        return samples
    }
}
