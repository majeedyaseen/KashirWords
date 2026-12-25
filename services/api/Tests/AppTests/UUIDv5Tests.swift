@testable import App
import Foundation
import Testing

@Suite("UUIDv5 seed IDs (ADR-0003)")
struct UUIDv5Tests {
    @Test("Matches the RFC 9562 reference vector")
    func referenceVector() {
        // RFC 9562 Appendix A.4: UUIDv5 of "www.example.com" in the DNS namespace.
        let dns = UUID(uuidString: "6ba7b810-9dad-11d1-80b4-00c04fd430c8")!
        #expect(UUIDv5.make(namespace: dns, name: "www.example.com").uuidString.lowercased() == "2ed6657d-e927-568b-95e1-2665a8aea6a2")
    }

    @Test("Matches the seed ID computed independently (Python uuid.uuid5)")
    func seedVector() {
        #expect(UUIDv5.seedID(.word, "vegetables.brinjal").uuidString.lowercased() == "910c9ba8-1945-5240-b5a2-c05472e4e571")
    }
}
