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
}
