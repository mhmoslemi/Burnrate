import Testing
@testable import BurnrateCore

@Suite("Antigravity hub parser")
struct AntigravityParserTests {
    // The checks live next to the parser (Antigravity.swift) so they stay in sync with agy's schema.
    @Test func quotaSummaryAndUserStatus() {
        antigravityChecks { name, ok in #expect(ok, "\(name)") }
    }
}
