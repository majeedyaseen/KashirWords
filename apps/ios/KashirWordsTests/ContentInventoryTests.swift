import CryptoKit
import XCTest
@testable import KashirWords

/// Proves that the bundled legacy content still matches `docs/CONTENT_INVENTORY.md` exactly:
/// 61 words, 6 units, 12 lessons and 61 MP3 recordings with byte-identical sizes and SHA-256
/// prefixes. The expected values below are copied verbatim from that document — if this test
/// fails, content was lost or altered (iOS M0, master plan §8 "preserve the 61 bundled words").
final class ContentInventoryTests: XCTestCase {

    private struct ExpectedWord {
        let id: String
        let english: String
        let roman: String
        let visual: String
        let lesson: String
        let audio: String
        let bytes: Int
        let sha256Prefix: String
    }

    private struct ExpectedLesson {
        let unit: String
        let unitTitle: String
        let id: String
        let title: String
        let wordCount: Int
        let exerciseCount: Int
    }

    func testInventoryHasSixtyOneWordsSixUnitsAndTwelveLessons() throws {
        let content = try LegacyContentSource().load(bundle: try appBundle())

        XCTAssertEqual(content.words.count, 61)
        XCTAssertEqual(Set(content.words.map(\.id)).count, 61, "Word IDs must be unique")
        XCTAssertEqual(content.words.compactMap(\.legacyKey).sorted(), Self.expectedWords.map(\.id).sorted())

        XCTAssertEqual(content.courses.map(\.legacyKey), ["kashmiri-basics"])
        let units = content.courses[0].units
        XCTAssertEqual(units.count, 6)
        XCTAssertEqual(units.map(\.legacyKey), ["vegetables", "relations", "numbers", "fruits", "colors", "animals"])

        let lessons = units.flatMap { unit in unit.lessons.map { (unit, $0) } }
        XCTAssertEqual(lessons.count, 12)
        XCTAssertEqual(lessons.count, Self.expectedLessons.count)
        for (actual, expected) in zip(lessons, Self.expectedLessons) {
            XCTAssertEqual(actual.0.legacyKey, expected.unit)
            XCTAssertEqual(actual.0.id, SeedIdentity.id(.unit, expected.unit))
            XCTAssertEqual(actual.0.categoryId, SeedIdentity.id(.category, expected.unit))
            XCTAssertEqual(actual.0.title, expected.unitTitle)
            XCTAssertEqual(actual.1.legacyKey, expected.id)
            XCTAssertEqual(actual.1.id, SeedIdentity.id(.lesson, expected.id))
            XCTAssertEqual(actual.1.title, expected.title)
            XCTAssertEqual(actual.1.wordIds.count, expected.wordCount, "\(expected.id) word count")
            XCTAssertEqual(actual.1.exerciseCount, expected.exerciseCount, "\(expected.id) exerciseCount")
        }
    }

    func testEveryWordMatchesTheInventoryRow() throws {
        let content = try LegacyContentSource().load(bundle: try appBundle())
        let lessonByWord = Dictionary(
            uniqueKeysWithValues: content.courses.flatMap(\.units).flatMap(\.lessons)
                .flatMap { lesson in lesson.wordIds.map { ($0, lesson.legacyKey) } }
        )

        for expected in Self.expectedWords {
            guard let word = content.wordsById[SeedIdentity.id(.word, expected.id)] else {
                XCTFail("Missing word \(expected.id)")
                continue
            }
            XCTAssertEqual(word.legacyKey, expected.id)
            XCTAssertEqual(word.english, expected.english, expected.id)
            XCTAssertEqual(word.kashmiriRoman, expected.roman, expected.id)
            XCTAssertEqual(
                word.writtenForms,
                [Contract.WrittenForm(script: .latin, value: expected.roman, verificationStatus: .legacy)],
                "\(expected.id): legacy words carry only their legacy romanisation (no Kashmiri script)"
            )
            XCTAssertEqual(word.visual.map { "\($0.kind.rawValue):\($0.value)" }, expected.visual, expected.id)
            XCTAssertEqual(word.audioAssetId, SeedIdentity.id(.asset, expected.audio), expected.id)
            XCTAssertEqual(word.audioAssetId.flatMap { content.assets[$0]?.bundlePath }, expected.audio, expected.id)
            XCTAssertEqual(lessonByWord[word.id] ?? nil, expected.lesson, expected.id)
        }
    }

    /// The inventory keeps the legacy dots, but a learner must see the thing itself.
    @MainActor
    func testNoWordIsShownAsAPlainDot() throws {
        let content = try LegacyContentSource().load(bundle: try appBundle())
        let dotted = content.words.filter { WordArt.dots.contains($0.visual?.value ?? "") }
        XCTAssertEqual(dotted.count, 4)
        for word in dotted {
            switch WordArt.replacing(word) {
            case .image(let name)?: XCTAssertNotNil(UIImage(named: name), "\(name) is not in the asset catalog")
            case .emoji(let value)?: XCTAssertFalse(WordArt.dots.contains(value))
            case nil: XCTFail("\(word.english) is still a dot")
            }
        }

        var edited = try XCTUnwrap(dotted.first)
        edited.visual = WordVisual(kind: .emoji, value: "🥗")
        XCTAssertNil(WordArt.replacing(edited), "a picture chosen by an editor wins")
    }

    func testEveryRecordingIsBundledByteIdentical() throws {
        let bundle = try appBundle()
        for expected in Self.expectedWords {
            guard let url = BundleAssetLocator.url(forBundlePath: expected.audio, in: bundle) else {
                XCTFail("Missing MP3 \(expected.audio)")
                continue
            }
            let data = try Data(contentsOf: url)
            XCTAssertEqual(data.count, expected.bytes, "\(expected.audio) size")
            let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
            XCTAssertTrue(
                digest.hasPrefix(expected.sha256Prefix),
                "\(expected.audio) SHA-256 \(digest) does not start with \(expected.sha256Prefix)"
            )
        }
    }

    func testBundleContainsExactlySixtyOneMP3s() throws {
        let bundle = try appBundle()
        let root = try XCTUnwrap(bundle.resourceURL?.appendingPathComponent("SoundResource"))
        let enumerator = try XCTUnwrap(FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil))
        let mp3s = enumerator.compactMap { $0 as? URL }.filter { $0.pathExtension.lowercased() == "mp3" }
        XCTAssertEqual(mp3s.count, 61)
        let relative = Set(mp3s.map { "SoundResource/" + $0.path.replacingOccurrences(of: root.path + "/", with: "") })
        XCTAssertEqual(relative, Set(Self.expectedWords.map(\.audio)))
    }

    private func appBundle() throws -> Bundle {
        let candidates = [Bundle.main, Bundle(identifier: "com.KashmiriWords")].compactMap { $0 }
        for bundle in candidates where bundle.url(forResource: "lexicon", withExtension: "json", subdirectory: "Content") != nil {
            return bundle
        }
        XCTFail("Bundled lexicon.json not found in the host app")
        throw CocoaError(.fileNoSuchFile)
    }

    // MARK: - docs/CONTENT_INVENTORY.md

    private static let expectedLessons: [ExpectedLesson] = [
        .init(unit: "vegetables", unitTitle: "Vegetables", id: "vegetables-1", title: "In the garden", wordCount: 5, exerciseCount: 6),
        .init(unit: "vegetables", unitTitle: "Vegetables", id: "vegetables-2", title: "More vegetables", wordCount: 5, exerciseCount: 6),
        .init(unit: "relations", unitTitle: "Family", id: "relations-1", title: "My family", wordCount: 3, exerciseCount: 5),
        .init(unit: "relations", unitTitle: "Family", id: "relations-2", title: "More family", wordCount: 3, exerciseCount: 5),
        .init(unit: "numbers", unitTitle: "Numbers", id: "numbers-1", title: "Count to ten", wordCount: 10, exerciseCount: 8),
        .init(unit: "numbers", unitTitle: "Numbers", id: "numbers-2", title: "Eleven to twenty", wordCount: 10, exerciseCount: 8),
        .init(unit: "fruits", unitTitle: "Fruits", id: "fruits-1", title: "Fruit basket", wordCount: 5, exerciseCount: 6),
        .init(unit: "fruits", unitTitle: "Fruits", id: "fruits-2", title: "More fruit", wordCount: 5, exerciseCount: 6),
        .init(unit: "colors", unitTitle: "Colors", id: "colors-1", title: "Bright colors", wordCount: 3, exerciseCount: 4),
        .init(unit: "colors", unitTitle: "Colors", id: "colors-2", title: "More colors", wordCount: 2, exerciseCount: 4),
        .init(unit: "animals", unitTitle: "Animals", id: "animals-1", title: "Animal friends", wordCount: 5, exerciseCount: 6),
        .init(unit: "animals", unitTitle: "Animals", id: "animals-2", title: "More animals", wordCount: 5, exerciseCount: 6),
    ]

    private static let expectedWords: [ExpectedWord] = [
        .init(id: "vegetables.brinjal", english: "Brinjal", roman: "Vaangan", visual: "emoji:🍆", lesson: "vegetables-1", audio: "SoundResource/Vegetables/brinjal.mp3", bytes: 27376, sha256Prefix: "bad3d7e0cf8d"),
        .init(id: "vegetables.capsicum", english: "Capsicum", roman: "Shimla Marchivangun", visual: "emoji:🫑", lesson: "vegetables-1", audio: "SoundResource/Vegetables/capsicum.mp3", bytes: 45092, sha256Prefix: "b8d783bae148"),
        .init(id: "vegetables.carrot", english: "Carrot", roman: "Gaazri", visual: "emoji:🥕", lesson: "vegetables-1", audio: "SoundResource/Vegetables/carrot.mp3", bytes: 27819, sha256Prefix: "026f81563fc7"),
        .init(id: "vegetables.cucumber", english: "Cucumber", roman: "Laier", visual: "emoji:🥒", lesson: "vegetables-1", audio: "SoundResource/Vegetables/cucumber.mp3", bytes: 46263, sha256Prefix: "bddbf3eaddcf"),
        .init(id: "vegetables.onion", english: "Onion", roman: "Gandi", visual: "emoji:🧅", lesson: "vegetables-1", audio: "SoundResource/Vegetables/onion.mp3", bytes: 27812, sha256Prefix: "e3445715c0e0"),
        .init(id: "vegetables.peas", english: "Peas", roman: "Mattar", visual: "emoji:🟢", lesson: "vegetables-2", audio: "SoundResource/Vegetables/peas.mp3", bytes: 27812, sha256Prefix: "25399240b1ea"),
        .init(id: "vegetables.potato", english: "Potato", roman: "Aaelvi", visual: "emoji:🥔", lesson: "vegetables-2", audio: "SoundResource/Vegetables/potato.mp3", bytes: 28964, sha256Prefix: "93005e40d44d"),
        .init(id: "vegetables.spinach", english: "Spinach", roman: "Paalak", visual: "emoji:🥬", lesson: "vegetables-2", audio: "SoundResource/Vegetables/spinach.mp3", bytes: 27299, sha256Prefix: "1d3580a8ac85"),
        .init(id: "vegetables.tomato", english: "Tomato", roman: "Ruvaangan", visual: "emoji:🍅", lesson: "vegetables-2", audio: "SoundResource/Vegetables/tomato.mp3", bytes: 30923, sha256Prefix: "21bade902f47"),
        .init(id: "vegetables.turnip", english: "Turnip", roman: "Goagji", visual: "emoji:🟡", lesson: "vegetables-2", audio: "SoundResource/Vegetables/turnip.mp3", bytes: 27845, sha256Prefix: "a88ff6b0cfdc"),
        .init(id: "relations.brother", english: "Brother", roman: "Boi", visual: "emoji:👦", lesson: "relations-1", audio: "SoundResource/Relations/brother.mp3", bytes: 36488, sha256Prefix: "a800e06bf178"),
        .init(id: "relations.father", english: "Father", roman: "Moul", visual: "emoji:👨", lesson: "relations-1", audio: "SoundResource/Relations/father.mp3", bytes: 35901, sha256Prefix: "2cb1870accfc"),
        .init(id: "relations.grandfather", english: "Grandfather", roman: "Bidibab", visual: "emoji:👴", lesson: "relations-1", audio: "SoundResource/Relations/grandfather.mp3", bytes: 22121, sha256Prefix: "0711dee80482"),
        .init(id: "relations.grandmother", english: "Grandmother", roman: "Nain", visual: "emoji:👵", lesson: "relations-2", audio: "SoundResource/Relations/grandmother.mp3", bytes: 27845, sha256Prefix: "14923e1a7abd"),
        .init(id: "relations.mother", english: "Mother", roman: "Moaj", visual: "emoji:👩", lesson: "relations-2", audio: "SoundResource/Relations/mother.mp3", bytes: 32996, sha256Prefix: "3f4312c2b3d0"),
        .init(id: "relations.sister", english: "Sister", roman: "Beni", visual: "emoji:👧", lesson: "relations-2", audio: "SoundResource/Relations/sister.mp3", bytes: 33028, sha256Prefix: "4e0815a9faee"),
        .init(id: "colors.black", english: "Black", roman: "Kruhun", visual: "color:#1A1A1A", lesson: "colors-1", audio: "SoundResource/Colors/black.mp3", bytes: 33033, sha256Prefix: "97335504e506"),
        .init(id: "colors.blonde", english: "Blonde", roman: "Kaachur", visual: "color:#E2B657", lesson: "colors-1", audio: "SoundResource/Colors/blonde.mp3", bytes: 31874, sha256Prefix: "5152730d818e"),
        .init(id: "colors.green", english: "Green", roman: "Sabz", visual: "color:#2F7D4A", lesson: "colors-1", audio: "SoundResource/Colors/green.mp3", bytes: 34792, sha256Prefix: "c2bac7d2a4a3"),
        .init(id: "colors.red", english: "Red", roman: "Vozul", visual: "color:#C0392B", lesson: "colors-2", audio: "SoundResource/Colors/red.mp3", bytes: 33629, sha256Prefix: "b8a29087a6ff"),
        .init(id: "colors.white", english: "White", roman: "Safaied", visual: "color:#F4F6F8", lesson: "colors-2", audio: "SoundResource/Colors/white.mp3", bytes: 30176, sha256Prefix: "39c96fecaa8b"),
        .init(id: "numbers.one", english: "One", roman: "Akh", visual: "numeral:1", lesson: "numbers-1", audio: "SoundResource/Numbers/one.mp3", bytes: 27314, sha256Prefix: "eaef85756a6a"),
        .init(id: "numbers.two", english: "Two", roman: "Zi", visual: "numeral:2", lesson: "numbers-1", audio: "SoundResource/Numbers/two.mp3", bytes: 26157, sha256Prefix: "4db30d9f803b"),
        .init(id: "numbers.three", english: "Three", roman: "Trei", visual: "numeral:3", lesson: "numbers-1", audio: "SoundResource/Numbers/three.mp3", bytes: 30717, sha256Prefix: "2301e2ff8f25"),
        .init(id: "numbers.four", english: "Four", roman: "Chour", visual: "numeral:4", lesson: "numbers-1", audio: "SoundResource/Numbers/four.mp3", bytes: 28964, sha256Prefix: "cf45d83b03e4"),
        .init(id: "numbers.five", english: "Five", roman: "Paanch", visual: "numeral:5", lesson: "numbers-1", audio: "SoundResource/Numbers/five.mp3", bytes: 22073, sha256Prefix: "cdf08e34d221"),
        .init(id: "numbers.six", english: "Six", roman: "Shei", visual: "numeral:6", lesson: "numbers-1", audio: "SoundResource/Numbers/six.mp3", bytes: 24385, sha256Prefix: "c09dc94c80b8"),
        .init(id: "numbers.seven", english: "Seven", roman: "Sath", visual: "numeral:7", lesson: "numbers-1", audio: "SoundResource/Numbers/seven.mp3", bytes: 24356, sha256Prefix: "28cb6e33f441"),
        .init(id: "numbers.eight", english: "Eight", roman: "Aeeth", visual: "numeral:8", lesson: "numbers-1", audio: "SoundResource/Numbers/eight.mp3", bytes: 28964, sha256Prefix: "96d2caecf6b7"),
        .init(id: "numbers.nine", english: "Nine", roman: "Nav", visual: "numeral:9", lesson: "numbers-1", audio: "SoundResource/Numbers/nine.mp3", bytes: 27272, sha256Prefix: "402968b8338a"),
        .init(id: "numbers.ten", english: "Ten", roman: "Dah", visual: "numeral:10", lesson: "numbers-1", audio: "SoundResource/Numbers/ten.mp3", bytes: 23220, sha256Prefix: "7b0da86b32cd"),
        .init(id: "numbers.eleven", english: "Eleven", roman: "Kah", visual: "numeral:11", lesson: "numbers-2", audio: "SoundResource/Numbers/eleven.mp3", bytes: 27282, sha256Prefix: "ccd2b7108a59"),
        .init(id: "numbers.twelve", english: "Twelve", roman: "Bah", visual: "numeral:12", lesson: "numbers-2", audio: "SoundResource/Numbers/twelve.mp3", bytes: 35932, sha256Prefix: "71493606940e"),
        .init(id: "numbers.thirteen", english: "Thirteen", roman: "Truva", visual: "numeral:13", lesson: "numbers-2", audio: "SoundResource/Numbers/thirteen.mp3", bytes: 32996, sha256Prefix: "d132389642d1"),
        .init(id: "numbers.fourteen", english: "Fourteen", roman: "Choddah", visual: "numeral:14", lesson: "numbers-2", audio: "SoundResource/Numbers/fourteen.mp3", bytes: 35952, sha256Prefix: "7e049ba93237"),
        .init(id: "numbers.fifteen", english: "Fifteen", roman: "Pandah", visual: "numeral:15", lesson: "numbers-2", audio: "SoundResource/Numbers/fifteen.mp3", bytes: 35920, sha256Prefix: "0f9a4c1aa1fd"),
        .init(id: "numbers.sixteen", english: "Sixteen", roman: "Shurah", visual: "numeral:16", lesson: "numbers-2", audio: "SoundResource/Numbers/sixteen.mp3", bytes: 31906, sha256Prefix: "5fc974ba9e94"),
        .init(id: "numbers.seventeen", english: "Seventeen", roman: "Sadah", visual: "numeral:17", lesson: "numbers-2", audio: "SoundResource/Numbers/seventeen.mp3", bytes: 43412, sha256Prefix: "61dad81f422a"),
        .init(id: "numbers.eighteen", english: "Eighteen", roman: "Ardah", visual: "numeral:18", lesson: "numbers-2", audio: "SoundResource/Numbers/eighteen.mp3", bytes: 36505, sha256Prefix: "87f3cc0e8bc3"),
        .init(id: "numbers.nineteen", english: "Nineteen", roman: "Kunwuh", visual: "numeral:19", lesson: "numbers-2", audio: "SoundResource/Numbers/nineteen.mp3", bytes: 27261, sha256Prefix: "161ec9bf5bd9"),
        .init(id: "numbers.twenty", english: "Twenty", roman: "Wuh", visual: "numeral:20", lesson: "numbers-2", audio: "SoundResource/Numbers/twenty.mp3", bytes: 23240, sha256Prefix: "88f9229e7aa3"),
        .init(id: "fruits.apple", english: "Apple", roman: "Chount", visual: "emoji:🍎", lesson: "fruits-1", audio: "SoundResource/Fruits/apple.mp3", bytes: 33049, sha256Prefix: "dfcdf52f3de8"),
        .init(id: "fruits.banana", english: "Banana", roman: "Keal", visual: "emoji:🍌", lesson: "fruits-1", audio: "SoundResource/Fruits/banana.mp3", bytes: 29005, sha256Prefix: "3557f5eadb43"),
        .init(id: "fruits.grapes", english: "Grapes", roman: "Dachh", visual: "emoji:🍇", lesson: "fruits-1", audio: "SoundResource/Fruits/grapes.mp3", bytes: 27865, sha256Prefix: "7e77a226f966"),
        .init(id: "fruits.mango", english: "Mango", roman: "Ambb", visual: "emoji:🥭", lesson: "fruits-1", audio: "SoundResource/Fruits/mango.mp3", bytes: 29102, sha256Prefix: "7f737e4c9f05"),
        .init(id: "fruits.melon", english: "Melon", roman: "Kharbuz", visual: "emoji:🍈", lesson: "fruits-1", audio: "SoundResource/Fruits/melon.mp3", bytes: 27258, sha256Prefix: "424532e21a63"),
        .init(id: "fruits.orange", english: "Orange", roman: "Sangtar", visual: "emoji:🍊", lesson: "fruits-2", audio: "SoundResource/Fruits/orange.mp3", bytes: 33052, sha256Prefix: "8d69bfa1c101"),
        .init(id: "fruits.pear", english: "Pear", roman: "Tang", visual: "emoji:🍐", lesson: "fruits-2", audio: "SoundResource/Fruits/pear.mp3", bytes: 30692, sha256Prefix: "1e537efc8d6a"),
        .init(id: "fruits.plum", english: "Plum", roman: "Aeer", visual: "emoji:🟣", lesson: "fruits-2", audio: "SoundResource/Fruits/plum.mp3", bytes: 33605, sha256Prefix: "06923f8d8ecf"),
        .init(id: "fruits.pomegranade", english: "Pomegranade", roman: "Daen", visual: "emoji:🔴", lesson: "fruits-2", audio: "SoundResource/Fruits/pomegranade.mp3", bytes: 34775, sha256Prefix: "999a6545a5cd"),
        .init(id: "fruits.watermelon", english: "Watermelon", roman: "Hendwend", visual: "emoji:🍉", lesson: "fruits-2", audio: "SoundResource/Fruits/watermelon.mp3", bytes: 27870, sha256Prefix: "968f78f0f028"),
        .init(id: "animals.bear", english: "Bear", roman: "Haput", visual: "emoji:🐻", lesson: "animals-1", audio: "SoundResource/Animals/bear.mp3", bytes: 30116, sha256Prefix: "d3642690c10c"),
        .init(id: "animals.cat", english: "Cat", roman: "Beair", visual: "emoji:🐱", lesson: "animals-1", audio: "SoundResource/Animals/cat.mp3", bytes: 27286, sha256Prefix: "e3f535c06685"),
        .init(id: "animals.cow", english: "Cow", roman: "Gaw", visual: "emoji:🐄", lesson: "animals-1", audio: "SoundResource/Animals/cow.mp3", bytes: 30155, sha256Prefix: "af789d26a88f"),
        .init(id: "animals.dog", english: "Dog", roman: "Hoon", visual: "emoji:🐕", lesson: "animals-1", audio: "SoundResource/Animals/dog.mp3", bytes: 44532, sha256Prefix: "c1e8367e5f82"),
        .init(id: "animals.horse", english: "Horse", roman: "Gur", visual: "emoji:🐴", lesson: "animals-1", audio: "SoundResource/Animals/horse.mp3", bytes: 24932, sha256Prefix: "7e2db46be440"),
        .init(id: "animals.monkey", english: "Monkey", roman: "Ponz", visual: "emoji:🐵", lesson: "animals-2", audio: "SoundResource/Animals/monkey.mp3", bytes: 33600, sha256Prefix: "397dd1806838"),
        .init(id: "animals.rabbit", english: "Rabbit", roman: "Khargosh", visual: "emoji:🐰", lesson: "animals-2", audio: "SoundResource/Animals/rabbit.mp3", bytes: 39374, sha256Prefix: "5273cd8c3691"),
        .init(id: "animals.rat", english: "Rat", roman: "Gagur", visual: "emoji:🐭", lesson: "animals-2", audio: "SoundResource/Animals/rat.mp3", bytes: 36511, sha256Prefix: "d06d073a94b7"),
        .init(id: "animals.tiger", english: "Tiger", roman: "Sehh", visual: "emoji:🐯", lesson: "animals-2", audio: "SoundResource/Animals/tiger.mp3", bytes: 30744, sha256Prefix: "860e5ef3aded"),
        .init(id: "animals.wolf", english: "Wolf", roman: "Shaal", visual: "emoji:🐺", lesson: "animals-2", audio: "SoundResource/Animals/wolf.mp3", bytes: 31844, sha256Prefix: "64f9328a4039"),
    ]
}
