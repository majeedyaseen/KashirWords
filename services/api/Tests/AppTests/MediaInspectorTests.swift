@testable import App
import ContractKit
import Foundation
import Testing

/// Hand-made files: just enough structure to carry a size.
enum SampleFile {
    static func png(_ width: Int, _ height: Int) -> Data {
        func be(_ value: Int) -> [UInt8] { [24, 16, 8, 0].map { UInt8(value >> $0 & 0xFF) } }
        return Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A] + be(13) + Array("IHDR".utf8) + be(width) + be(height) + [8, 2, 0, 0, 0] + be(0))
    }

    static func jpeg(_ width: Int, _ height: Int, marker: UInt8 = 0xC0) -> Data {
        let app0: [UInt8] = [0xFF, 0xE0, 0, 4, 1, 2], tables: [UInt8] = [0xFF, 0xC4, 0, 3, 9]
        return Data([0xFF, 0xD8] + app0 + tables + [0xFF, 0xFF, marker, 0, 11, 8, UInt8(height >> 8), UInt8(height & 0xFF), UInt8(width >> 8), UInt8(width & 0xFF), 1, 1, 0x11, 0])
    }

    static func webp(_ chunk: String, _ body: [UInt8]) -> Data {
        Data(Array("RIFF".utf8) + [0, 0, 0, 0] + Array("WEBP".utf8) + Array(chunk.utf8) + [0, 0, 0, 0] + body + [UInt8](repeating: 0, count: 20))
    }
}

@Suite("Media inspection")
struct MediaInspectorTests {
    @Test("Every recording of the released app is recognised, with a plausible duration")
    func legacyRecordings() throws {
        let paths = Set(LegacyContent.lexicon.values.map(\.audio))
        #expect(paths.count == 61)
        for path in paths {
            let data = try Data(contentsOf: LegacyContent.appRoot.appending(path: path))
            #expect(MediaInspector.detectType(data) == "audio/mpeg", "\(path)")
            let duration = try #require(MediaInspector.inspect(data, type: "audio/mpeg")?.durationMs, "\(path)")
            #expect((400...6000).contains(duration), "\(path): \(duration)")
        }
    }

    @Test("Duration agrees with macOS (afinfo), within the encoder's padding", arguments: [
        ("Animals/bear", 1255), ("Colors/green", 1450), ("Fruits/watermelon", 1161), ("Numbers/seventeen", 1809), ("Vegetables/turnip", 1160),
    ])
    func duration(_ name: String, _ expected: Int) throws {
        let duration = try #require(MediaInspector.inspect(API.recording(name), type: "audio/mpeg")?.durationMs)
        #expect(abs(duration - expected) <= 100, "\(duration)")
    }

    @Test("Image sizes")
    func images() {
        func size(_ data: Data) -> [Int?]? {
            guard let type = MediaInspector.detectType(data), let info = MediaInspector.inspect(data, type: type) else { return nil }
            return [info.width, info.height]
        }
        #expect(size(SampleFile.png(640, 480)) == [640, 480])
        #expect(size(SampleFile.jpeg(1200, 800)) == [1200, 800])
        #expect(size(SampleFile.jpeg(300, 200, marker: 0xC2)) == [300, 200]) // progressive
        #expect(size(SampleFile.webp("VP8 ", [0, 0, 0, 0x9D, 0x01, 0x2A, 0x80, 0x02, 0xE0, 0x01])) == [640, 480])
        #expect(size(SampleFile.webp("VP8L", [0x2F, 0x7F, 0xC2, 0x77, 0x00])) == [640, 480])
        #expect(size(SampleFile.webp("VP8X", [0, 0, 0, 0, 0x7F, 0x02, 0x00, 0xDF, 0x01, 0x00])) == [640, 480])
    }

    @Test("Other types, damaged and truncated files are refused without crashing")
    func unusable() throws {
        #expect(MediaInspector.detectType(Data("<svg onload=alert(1)>".utf8)) == nil)
        #expect(MediaInspector.detectType(Data("GIF89a".utf8)) == nil)
        #expect(MediaInspector.detectType(Data()) == nil)
        #expect(MediaInspector.inspect(Data("ID3".utf8) + Data(repeating: 0, count: 5000), type: "audio/mpeg") == nil)
        #expect(MediaInspector.inspect(SampleFile.png(0, 10), type: "image/png") == nil)
        let samples = [("audio/mpeg", try API.recording()), ("image/png", SampleFile.png(9, 9)), ("image/jpeg", SampleFile.jpeg(9, 9)), ("image/webp", SampleFile.webp("VP8X", []))]
        for (type, data) in samples {
            for length in 0..<min(data.count, 80) { _ = MediaInspector.inspect(data.prefix(length), type: type) }
        }
        #expect(MediaInspector.inspect(SampleFile.jpeg(9, 9).prefix(12), type: "image/jpeg") == nil)
    }
}
