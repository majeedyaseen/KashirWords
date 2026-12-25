import Fluent
import SQLKit
import Vapor

/// `App seed --from ../../contracts/seed --recordings ../../KashirWords --publish`
///
/// Imports the canonical seed package (ADR-0003) into the draft, uploads the released app's
/// recordings and publishes version 1. Safe to run again: items that already exist are left exactly
/// as they are, so edits made in Studio are never overwritten, and it only ever publishes when
/// nothing has been published yet.
struct SeedCommand: AsyncCommand {
    struct Signature: CommandSignature {
        @Option(name: "from", help: "Directory with content-package.json and recordings.json (default: ../../contracts/seed)")
        var directory: String?
        @Option(name: "recordings", help: "The app's source folder, which contains SoundResource/. Several, separated by commas: the first that exists is used")
        var recordings: String?
        @Flag(name: "publish", help: "Publish version 1 if nothing has been published yet")
        var publish: Bool
        init() {}
    }

    let help = "Imports the 61 legacy words, categories, lessons and recordings"

    func run(using context: CommandContext, signature: Signature) async throws {
        let directory = signature.directory ?? "../../contracts/seed"
        let seed = try SeedPackage.load(directory: URL(fileURLWithPath: directory, isDirectory: true))
        let result = try await SeedImporter(database: context.application.db).run(seed)
        for (name, count) in result.counts {
            context.console.info("\(name): \(count.created) created, \(count.existing) already present")
        }
        if let recordings = signature.recordings {
            let candidates = recordings.split(separator: ",").map { URL(fileURLWithPath: String($0), isDirectory: true) }
            guard let folder = candidates.first(where: { FileManager.default.fileExists(atPath: $0.appendingPathComponent("SoundResource").path) }) else {
                throw CommandFailure("No SoundResource folder in \(recordings). Pass the app's source folder with --recordings.")
            }
            let uploaded = try await SeedRecordings(database: context.application.db, storage: context.application.assetStorage).upload(from: folder)
            context.console.info("recordings: \(uploaded.created) uploaded, \(uploaded.existing) already in storage")
        } else if result.pendingAssets > 0 {
            context.console.warning("\(result.pendingAssets) recordings are not in object storage. Pass --recordings to upload them.")
        }
        if signature.publish { try await publishFirstVersion(context) }
    }

    private func publishFirstVersion(_ context: CommandContext) async throws {
        let database = context.application.db
        guard try await PublishingService.history(database.sql, limit: 1).isEmpty else {
            context.console.info("publication: already published, nothing to do")
            return
        }
        let service = PublishingService(database: database, storage: try context.application.assetStorage, context: ChangeContext(actor: .command))
        switch try await service.publish(PublishRequest(notes: "Content of the released app")) {
        case .published(let publication):
            context.console.info("publication: version \(publication.version) is live")
        case .invalid(let report):
            // Someone's edits are in the way. That is theirs to fix in Studio; the import itself is fine.
            let errors = report.issues.filter { $0.severity == .error }
            context.console.warning("publication: not published, the draft has \(errors.count) problems. Fix them in Studio and publish there.")
            for issue in errors.prefix(10) { context.console.warning("  \(issue.entityType ?? "") \(issue.entityId?.description ?? ""): \(issue.message)") }
        }
    }
}

/// The parts of a `ContentPackage` the import needs.
struct SeedPackage: Decodable, Sendable {
    struct Asset: Decodable, Sendable {
        var id: EntityID
        /// The legacy audio path (from `recordings.json`).
        var legacyKey: String?
        var kind: String
        var mimeType: String
        var byteSize: Int
        var sha256: String
        var originalFilename: String?
    }
    struct StarThreshold: Codable, Sendable { var minimumAccuracy: Double; var stars: Int }
    struct Reward: Codable, Sendable {
        var id: EntityID
        var key: String
        var xpPerCorrect: Int
        var perfectLessonBonus: Int
        var reviewBonus: Int
        var replayXpScale: Double
        var starThresholds: [StarThreshold]
        var dailyGoalOptions: [Int]
        var quickChallengeSeconds: Int?
        var explorerWordCount: Int?
        var lessonMilestone: Int?
    }
    struct Entitlements: Decodable, Sendable {
        struct Product: Decodable, Sendable { var productId: String; var displayName: String }
        struct Entry: Decodable, Sendable { var key: String; var products: [Product] }
        var entitlements: [Entry]
    }

    /// `recordings.json`: where each recording lives in the released app.
    private struct Recordings: Decodable {
        struct Recording: Decodable { var assetId: EntityID; var legacyPath: String }
        var recordings: [Recording]
    }

    static func load(directory: URL) throws -> SeedPackage {
        func decode<T: Decodable>(_ type: T.Type, _ name: String) throws -> T {
            let path = directory.appendingPathComponent(name).path
            guard let data = FileManager.default.contents(atPath: path) else {
                throw CommandFailure("Cannot read \(path). Pass the seed directory with --from.")
            }
            return try CanonicalJSON.decoder.decode(type, from: data)
        }
        var package = try decode(SeedPackage.self, "content-package.json")
        let paths = Dictionary(uniqueKeysWithValues: try decode(Recordings.self, "recordings.json").recordings.map { ($0.assetId, $0.legacyPath) })
        for index in package.assets.indices { package.assets[index].legacyKey = paths[package.assets[index].id] }
        return package
    }

    var words: [Word]
    var categories: [Category]
    var learningPaths: [LearningPath]
    var lessons: [Lesson]
    var rewardConfigurations: [Reward]
    var assets: [Asset]
    var features: [String: Bool]
    var entitlements: Entitlements
}

struct SeedImporter {
    let database: any Database

    struct Count: Equatable, Sendable { var created = 0; var existing = 0 }
    struct Result: Sendable {
        var counts: [(String, Count)] = []
        var pendingAssets = 0
    }

    /// All or nothing: one transaction, with one audit entry per created item.
    func run(_ package: SeedPackage) async throws -> Result {
        try await database.draftTransaction { sql in
            let context = ChangeContext(actor: .command)
            let audit = AuditLog(sql: sql)
            var result = Result()

            /// Runs `create` for every item whose ID is not in `table` yet.
            func importing<Item>(_ name: String, _ items: [Item], table: String, id: (Item) -> EntityID, create: (Item) async throws -> Void) async throws {
                let missing = try await sql.missingIDs(items.map(id), in: table)
                for item in items where missing.contains(id(item)) { try await create(item) }
                result.counts.append((name, Count(created: missing.count, existing: items.count - missing.count)))
            }

            try await importing("assets", package.assets, table: "assets", id: \.id) { asset in
                // `pendingUpload` is the truth until `SeedRecordings` has put the bytes in storage.
                try await sql.raw("""
                    INSERT INTO assets (id, legacy_key, kind, mime_type, byte_size, sha256, object_key, original_filename)
                    VALUES (\(bind: asset.id.uuid), \(bind: asset.legacyKey), \(bind: asset.kind), \(bind: asset.mimeType), \(bind: asset.byteSize), \(bind: asset.sha256),
                            \(bind: "assets/\(asset.id)/v1.mp3"), \(bind: asset.originalFilename))
                    """).run()
                try await audit.record("asset.imported", .asset, id: asset.id, after: ["sha256": asset.sha256, "originalFilename": asset.originalFilename ?? ""], context: context)
            }

            try await importing("reward configurations", package.rewardConfigurations, table: "reward_configurations", id: \.id) { reward in
                try await sql.raw("""
                    INSERT INTO reward_configurations (id, key, xp_per_correct, perfect_lesson_bonus, review_bonus, replay_xp_scale, star_thresholds,
                        daily_goal_options, quick_challenge_seconds, explorer_word_count, lesson_milestone, is_default)
                    VALUES (\(bind: reward.id.uuid), \(bind: reward.key), \(bind: reward.xpPerCorrect), \(bind: reward.perfectLessonBonus), \(bind: reward.reviewBonus),
                        \(bind: reward.replayXpScale)::float8::numeric, \(bind: try CanonicalJSON.string(reward.starThresholds))::jsonb,
                        ARRAY(SELECT jsonb_array_elements_text(\(bind: try CanonicalJSON.string(reward.dailyGoalOptions))::jsonb)::integer),
                        \(bind: reward.quickChallengeSeconds), \(bind: reward.explorerWordCount), \(bind: reward.lessonMilestone), \(bind: reward.key == "default"))
                    """).run()
                try await audit.record("rewardConfiguration.imported", .rewardConfiguration, id: reward.id, after: reward, context: context)
            }

            let categories = CategoryRepository(sql: sql)
            try await importing("categories", package.categories, table: "categories", id: \.id) { category in
                // If an editor already uses this position, the seed category goes to the end.
                let taken = try await sql.exists("FROM categories WHERE sort_order = \(bind: category.sortOrder)")
                let position = taken ? try await sql.integer("SELECT max(sort_order) + 1 AS value FROM categories") : category.sortOrder
                let input = CategoryInput(title: category.title, description: category.description, themeKey: category.themeKey, sortOrder: position)
                try await categories.insert(category.id, input, status: .draft, legacyKey: category.legacyKey, userID: nil)
                try await audit.record("category.imported", .category, id: category.id, after: try await categories.find(category.id), context: context)
            }

            let words = WordRepository(sql: sql)
            try await importing("words", package.words, table: "words", id: \.id) { word in
                let input = WordInput(
                    writtenForms: word.writtenForms, translations: word.translations, notes: word.notes, categoryIds: word.categoryIds,
                    audioAssetId: word.audioAssetId, imageAssetIds: word.imageAssetIds, primaryImageAssetId: word.primaryImageAssetId, visual: word.visual
                )
                try await words.save(word.id, input, status: .draft, isNew: true, legacyKey: word.legacyKey, userID: nil)
                try await audit.record("word.imported", .word, id: word.id, after: try await words.find(word.id), context: context)
            }

            let lessons = LessonRepository(sql: sql)
            try await importing("lessons", package.lessons, table: "lessons", id: \.id) { lesson in
                let input = LessonInput(
                    title: lesson.title, categoryId: lesson.categoryId, wordIds: lesson.wordIds, exerciseSequence: lesson.exerciseSequence,
                    rewardConfigurationId: lesson.rewardConfigurationId, entitlement: lesson.entitlement
                )
                try await lessons.save(lesson.id, input, status: .draft, isNew: true, legacyKey: lesson.legacyKey, userID: nil)
                try await audit.record("lesson.imported", .lesson, id: lesson.id, after: try await lessons.find(lesson.id), context: context)
            }

            let paths = LearningPathRepository(sql: sql)
            try await importing("learning paths", package.learningPaths, table: "learning_paths", id: \.id) { path in
                let input = LearningPathInput(title: path.title, units: path.units.map {
                    .init(id: $0.id, title: $0.title, categoryId: $0.categoryId, locationKey: $0.locationKey, lessonIds: $0.lessonIds)
                })
                let keys = Dictionary(uniqueKeysWithValues: path.units.compactMap { unit in unit.legacyKey.map { (unit.id, $0) } })
                try await paths.save(path.id, input, status: .draft, isNew: true, legacyKey: path.legacyKey, unitLegacyKeys: keys, userID: nil)
                try await audit.record("learningPath.imported", .learningPath, id: path.id, after: try await paths.find(path.id), context: context)
            }

            result.counts.append(("feature flags", try await importFeatures(package.features, sql, audit, context)))
            result.counts.append(("entitlement products", try await importProducts(package.entitlements.entitlements, sql, audit, context)))
            result.pendingAssets = try await sql.integer("SELECT count(*) AS value FROM assets WHERE status = 'pendingUpload'")
            return result
        }
    }

    private func importFeatures(_ features: [String: Bool], _ sql: any SQLDatabase, _ audit: AuditLog, _ context: ChangeContext) async throws -> Count {
        var count = Count()
        for (key, enabled) in features.sorted(by: { $0.key < $1.key }) {
            guard let row = try await sql.raw("""
                INSERT INTO feature_configurations (key, enabled) VALUES (\(bind: key), \(bind: enabled)) ON CONFLICT (key) DO NOTHING RETURNING id
                """).first() else { count.existing += 1; continue }
            count.created += 1
            try await audit.record("featureConfiguration.imported", .featureConfiguration, id: EntityID(try row.decode(column: "id", as: UUID.self)), after: [key: enabled], context: context)
        }
        return count
    }

    private func importProducts(_ entries: [SeedPackage.Entitlements.Entry], _ sql: any SQLDatabase, _ audit: AuditLog, _ context: ChangeContext) async throws -> Count {
        var count = Count()
        for entry in entries {
            try await sql.raw("INSERT INTO entitlement_configurations (key) VALUES (\(bind: entry.key)) ON CONFLICT (key) DO NOTHING").run()
            for (index, product) in entry.products.enumerated() {
                guard let row = try await sql.raw("""
                    INSERT INTO entitlement_products (entitlement_id, product_id, display_name, sort_order)
                    SELECT id, \(bind: product.productId), \(bind: product.displayName), \(bind: index) FROM entitlement_configurations WHERE key = \(bind: entry.key)
                    ON CONFLICT (product_id) DO NOTHING RETURNING entitlement_id
                    """).first() else { count.existing += 1; continue }
                count.created += 1
                try await audit.record("entitlementConfiguration.imported", .entitlementConfiguration, id: EntityID(try row.decode(column: "entitlement_id", as: UUID.self)), after: ["productId": product.productId], context: context)
            }
        }
        return count
    }
}

/// Puts the released app's recordings into object storage, from the original files.
struct SeedRecordings {
    let database: any Database
    let storage: AssetStorage

    /// Uploads what is missing, also when only the storage was emptied. Every file is verified like
    /// an editor's upload; a file that does not match its registered SHA-256 stops the import.
    func upload(from folder: URL) async throws -> SeedImporter.Count {
        struct Row: Decodable { var id: EntityID; var path: String }
        let rows = try await database.sql.documents(Row.self, """
            SELECT jsonb_build_object('id', id, 'path', legacy_key)::text AS doc FROM assets WHERE legacy_key IS NOT NULL ORDER BY legacy_key
            """)
        var count = SeedImporter.Count()
        for row in rows {
            guard let asset = try await AssetRepository(sql: database.sql).find(row.id) else { continue }
            if asset.status == .ready, try await storage.objects.byteSize(of: asset.objectKey) == asset.byteSize {
                count.existing += 1
                continue
            }
            guard let data = FileManager.default.contents(atPath: folder.appendingPathComponent(row.path).path) else {
                throw CommandFailure("Cannot read \(row.path) in \(folder.path)")
            }
            guard case .verified(let info) = AssetVerification.verify(data, byteSize: asset.byteSize, sha256: asset.sha256, type: asset.mimeType) else {
                throw CommandFailure("\(row.path) is not the recording that contracts/seed describes")
            }
            try await storage.objects.write(data, to: asset.objectKey, contentType: asset.mimeType.rawValue)
            if asset.status != .ready {
                try await database.transaction { database in
                    try await AssetRepository(sql: database.sql).markReady(asset.id, info)
                    try await AuditLog(sql: database.sql).record("asset.verified", .asset, id: asset.id, before: ["status": asset.status.rawValue], after: ["status": "ready"], context: ChangeContext(actor: .command))
                }
            }
            count.created += 1
        }
        return count
    }
}
