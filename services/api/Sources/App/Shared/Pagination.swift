import Vapor

/// Contract page envelope: `items` plus an explicit `nextCursor` (null on the last page).
struct Page<Item: Codable & Sendable>: Codable, Sendable {
    var items: [Item]
    @ExplicitNull var nextCursor: String?
}

/// Position after the last row of a page: a timestamp in microseconds plus the row's ID.
/// Encoded opaquely; clients must not interpret it.
struct PageCursor: Codable, Equatable, Sendable {
    var t: Int64
    var id: EntityID

    var encoded: String {
        let data = (try? CanonicalJSON.encoder.encode(self)) ?? Data()
        return data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    init(t: Int64, id: EntityID) {
        self.t = t
        self.id = id
    }

    init(decoding raw: String) throws {
        var base64 = raw.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        base64 += String(repeating: "=", count: (4 - base64.count % 4) % 4)
        guard raw.count <= 512, let data = Data(base64Encoded: base64),
              let cursor = try? CanonicalJSON.decoder.decode(PageCursor.self, from: data),
              // Within PostgreSQL's timestamp range (and exact as a double).
              (0...4_000_000_000_000_000).contains(cursor.t)
        else { throw APIError.badRequest("The cursor is invalid") }
        self = cursor
    }
}

struct PageRequest: Sendable {
    var limit = 50
    var cursor: PageCursor?

    init(limit: Int = 50, cursor: PageCursor? = nil) {
        self.limit = limit
        self.cursor = cursor
    }

    init(_ request: Request) throws {
        if let raw = try request.queryValue("limit") {
            guard let limit = Int(raw), (1...200).contains(limit) else {
                throw APIError.badRequest("limit must be between 1 and 200")
            }
            self.limit = limit
        }
        cursor = try request.queryValue("cursor").map(PageCursor.init(decoding:))
    }
}
