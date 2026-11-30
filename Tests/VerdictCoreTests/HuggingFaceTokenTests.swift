import Foundation
import Testing
@testable import VerdictCore

struct HuggingFaceTokenTests {
    @Test func aWellFormedTokenIsTrimmedAndAccepted() {
        #expect(HuggingFaceToken.validated("  hf_AbC123def456\n") == "hf_AbC123def456")
    }

    @Test(arguments: [
        "",
        "abc_123456789",
        "hf_",
        "hf_abc",
        "hf_abc def123",
        "hf_abc\"; rm -rf",
        "hf_é12345678",
        "hf_" + String(repeating: "a", count: 300),
    ])
    func malformedTokensAreRejected(raw: String) {
        #expect(HuggingFaceToken.validated(raw) == nil)
    }

    /// Uses the real login keychain under a throwaway service name. Off by default, because a keychain prompt
    /// would stall an unattended run.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["VERDICT_KEYCHAIN_TESTS"] == "1"))
    func aTokenRoundTripsThroughTheKeychain() throws {
        let service = "com.pymodel.verdict.tests.\(UUID().uuidString)"
        defer { try? HuggingFaceToken.delete(service: service) }

        #expect(try !HuggingFaceToken.exists(service: service))
        #expect(try HuggingFaceToken.load(service: service) == nil)

        try HuggingFaceToken.save("hf_first123456", service: service)
        #expect(try HuggingFaceToken.exists(service: service))
        #expect(try HuggingFaceToken.load(service: service) == "hf_first123456")

        try HuggingFaceToken.save("hf_second123456", service: service)
        #expect(try HuggingFaceToken.load(service: service) == "hf_second123456")

        try HuggingFaceToken.delete(service: service)
        #expect(try !HuggingFaceToken.exists(service: service))
        try HuggingFaceToken.delete(service: service)
    }
}
