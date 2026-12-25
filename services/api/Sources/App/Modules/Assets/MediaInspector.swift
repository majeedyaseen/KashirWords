import Foundation

/// Reads the real type, duration and dimensions from a file's bytes. File names and declared types
/// are never trusted. It reads structure only; it does not decode the audio or pixels.
enum MediaInspector {
    struct Info: Equatable, Sendable {
        var durationMs: Int?
        var width: Int?
        var height: Int?
    }

    /// The type from the leading bytes, or nil for anything the policy does not allow.
    static func detectType(_ data: Data) -> String? {
        let bytes = [UInt8](data.prefix(16))
        if bytes.starts(with: [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]) { return "image/png" }
        if bytes.starts(with: [0xFF, 0xD8, 0xFF]) { return "image/jpeg" }
        if bytes.count >= 12, bytes.starts(with: Array("RIFF".utf8)), bytes[8..<12].elementsEqual("WEBP".utf8) { return "image/webp" }
        if bytes.starts(with: Array("ID3".utf8)) || MP3Frame(bytes, at: 0) != nil { return "audio/mpeg" }
        return nil
    }

    /// nil when the file has the right signature but its structure cannot be read.
    static func inspect(_ data: Data, type: String) -> Info? {
        let bytes = [UInt8](data)
        switch type {
        case "audio/mpeg": return mp3Duration(bytes).map { Info(durationMs: $0) }
        case "image/png": return size(png(bytes))
        case "image/jpeg": return size(jpeg(bytes))
        case "image/webp": return size(webp(bytes))
        default: return nil
        }
    }

    private static func size(_ size: (Int, Int)?) -> Info? {
        guard let (width, height) = size, width > 0, height > 0 else { return nil }
        return Info(width: width, height: height)
    }

    // MARK: MP3

    /// An MPEG-1/2/2.5 Layer III frame header.
    struct MP3Frame {
        let length: Int
        let seconds: Double

        init?(_ bytes: [UInt8], at offset: Int) {
            guard offset + 4 <= bytes.count, bytes[offset] == 0xFF, bytes[offset + 1] & 0xE0 == 0xE0 else { return nil }
            let version = (bytes[offset + 1] >> 3) & 3, layer = (bytes[offset + 1] >> 1) & 3
            let bitrateIndex = Int(bytes[offset + 2] >> 4), rateIndex = Int((bytes[offset + 2] >> 2) & 3)
            guard version != 1, layer == 1, (1...14).contains(bitrateIndex), rateIndex < 3 else { return nil }
            let isMPEG1 = version == 3
            let bitrates = isMPEG1
                ? [0, 32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320]
                : [0, 8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160]
            let sampleRate = [44100, 48000, 32000][rateIndex] / (isMPEG1 ? 1 : version == 2 ? 2 : 4)
            let padding = Int((bytes[offset + 2] >> 1) & 1)
            length = (isMPEG1 ? 144 : 72) * bitrates[bitrateIndex] * 1000 / sampleRate + padding
            seconds = Double(isMPEG1 ? 1152 : 576) / Double(sampleRate)
        }
    }

    private static func mp3Duration(_ bytes: [UInt8]) -> Int? {
        var offset = 0
        if bytes.count > 10, bytes.starts(with: Array("ID3".utf8)) {
            let size = bytes[6..<10].reduce(0) { $0 << 7 | Int($1 & 0x7F) }
            offset = 10 + size + (bytes[5] & 0x10 != 0 ? 10 : 0)
        }
        let start = offset
        var frames = 0, seconds = 0.0, frameBytes = 0, inSync = false
        while offset + 4 <= bytes.count {
            // After a gap, one matching header could be chance; ask for two in a row.
            if let frame = MP3Frame(bytes, at: offset), inSync || MP3Frame(bytes, at: offset + frame.length) != nil {
                // An encoder's information frame (Xing/Info) is silent and not part of the recording.
                let isInfo = frames == 0 && contains(bytes[offset..<min(offset + 64, bytes.count)], ["Xing", "Info"])
                if !isInfo { seconds += frame.seconds }
                frames += 1
                frameBytes += frame.length
                offset += frame.length
                inSync = true
            } else {
                offset += 1
                inSync = false
            }
        }
        guard frames >= 2, seconds > 0, frameBytes * 2 >= bytes.count - start else { return nil }
        return Int((seconds * 1000).rounded())
    }

    private static func contains(_ bytes: ArraySlice<UInt8>, _ words: [String]) -> Bool {
        let text = String(decoding: bytes, as: Unicode.ASCII.self)
        return words.contains { text.contains($0) }
    }

    // MARK: Images

    private static func png(_ b: [UInt8]) -> (Int, Int)? {
        guard b.count >= 33, b[12..<16].elementsEqual("IHDR".utf8) else { return nil }
        return (bigEndian(b[16..<20]), bigEndian(b[20..<24]))
    }

    private static func jpeg(_ b: [UInt8]) -> (Int, Int)? {
        var offset = 2
        while offset + 9 < b.count {
            guard b[offset] == 0xFF else { return nil }
            let marker = b[offset + 1]
            if marker == 0xFF { offset += 1; continue } // fill byte
            if marker == 0x01 || (0xD0...0xD7).contains(marker) { offset += 2; continue } // no length
            // Start-of-frame markers carry the size; C4, C8 and CC are something else.
            if (0xC0...0xCF).contains(marker), ![0xC4, 0xC8, 0xCC].contains(marker) {
                return (bigEndian(b[offset + 7..<offset + 9]), bigEndian(b[offset + 5..<offset + 7]))
            }
            if marker == 0xDA || marker == 0xD9 { return nil } // image data before any size
            let length = bigEndian(b[offset + 2..<offset + 4])
            guard length >= 2 else { return nil }
            offset += 2 + length
        }
        return nil
    }

    private static func webp(_ b: [UInt8]) -> (Int, Int)? {
        guard b.count >= 30 else { return nil }
        switch String(decoding: b[12..<16], as: Unicode.ASCII.self) {
        case "VP8 ":
            guard b[23..<26].elementsEqual([0x9D, 0x01, 0x2A]) else { return nil }
            return ((Int(b[27]) << 8 | Int(b[26])) & 0x3FFF, (Int(b[29]) << 8 | Int(b[28])) & 0x3FFF)
        case "VP8L":
            guard b[20] == 0x2F else { return nil }
            let bits = Int(b[21]) | Int(b[22]) << 8 | Int(b[23]) << 16 | Int(b[24]) << 24
            return ((bits & 0x3FFF) + 1, (bits >> 14 & 0x3FFF) + 1)
        case "VP8X":
            return ((Int(b[24]) | Int(b[25]) << 8 | Int(b[26]) << 16) + 1, (Int(b[27]) | Int(b[28]) << 8 | Int(b[29]) << 16) + 1)
        default: return nil
        }
    }

    private static func bigEndian(_ bytes: ArraySlice<UInt8>) -> Int { bytes.reduce(0) { $0 << 8 | Int($1) } }
}
