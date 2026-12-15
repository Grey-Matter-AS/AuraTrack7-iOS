import Testing

@testable import AuraKit

@Suite("AuraBrand")
struct AuraBrandTests {
    @Test func displayNameIsAuraTrack7() {
        #expect(AuraBrand.displayName == "AuraTrack7")
    }
}
