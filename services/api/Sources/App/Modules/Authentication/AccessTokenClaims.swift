import JWT
import Vapor

/// Claims of docs/API_CONTRACT.md §3. `roles` is informational for clients: the server reads the
/// current roles from the database on every request.
struct AccessTokenClaims: JWTPayload {
    enum TokenType: String, Codable, Sendable { case admin, installation }

    static let issuer = "kashir-words-api"
    static let audience = "kashir-words"

    var sub: SubjectClaim
    var typ: TokenType
    var sid: String
    var roles: [Role]?
    var scope: String
    var iat: IssuedAtClaim
    var exp: ExpirationClaim
    var iss: IssuerClaim
    var aud: AudienceClaim

    func verify(using algorithm: some JWTAlgorithm) async throws {
        try exp.verifyNotExpired()
        try aud.verifyIntendedAudience(includes: Self.audience)
        guard iss.value == Self.issuer else {
            throw JWTError.claimVerificationFailure(failedClaim: iss, reason: "unexpected issuer")
        }
    }
}

/// Contract `TokenPair`.
struct TokenPair: Codable, Sendable {
    var accessToken: String
    var accessTokenExpiresAt: Date
    var refreshToken: String
    var refreshTokenExpiresAt: Date
}
