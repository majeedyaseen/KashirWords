import SQLKit
import Vapor

/// Contract `Dashboard`: counts read from the database, nothing estimated.
struct Dashboard: Codable, Sendable {
    var wordCount: Int
    var categoryCount: Int
    var lessonCount: Int
    var draftChangeCount: Int
    @ExplicitNull var activeVersion: Int?
    var assetsPendingCount: Int
    var recentPublications: [Publication]
}

struct DashboardController: RouteCollection {
    func boot(routes: any RoutesBuilder) throws {
        routes.requiring(.readContent).get("dashboard") { request async throws in
            let rows = try await request.db.sql.documents(Dashboard.self, """
                SELECT jsonb_build_object(
                    'wordCount', (SELECT count(*) FROM words WHERE status <> 'archived'),
                    'categoryCount', (SELECT count(*) FROM categories WHERE status <> 'archived'),
                    'lessonCount', (SELECT count(*) FROM lessons WHERE status <> 'archived'),
                    'draftChangeCount', (SELECT count(*) FROM words WHERE status = 'draft') + (SELECT count(*) FROM categories WHERE status = 'draft')
                        + (SELECT count(*) FROM lessons WHERE status = 'draft') + (SELECT count(*) FROM learning_paths WHERE status = 'draft'),
                    'activeVersion', (SELECT version FROM content_publications WHERE is_active),
                    'assetsPendingCount', (SELECT count(*) FROM assets WHERE status IN ('pendingUpload', 'processing')),
                    'recentPublications', (SELECT coalesce(jsonb_agg(doc ORDER BY version DESC), '[]') FROM (
                        SELECT p.version, \(Publication.document) AS doc
                        FROM content_publications p JOIN content_versions v ON v.version = p.version
                        ORDER BY p.version DESC LIMIT 10) recent)
                )::text AS doc
                """)
            guard let dashboard = rows.first else { throw Abort(.internalServerError) }
            return try Response.json(dashboard)
        }
    }
}
