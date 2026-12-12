import Foundation
import Testing
@testable import VerdictDomain

struct DecisionToolTests {
    @Test func supportsThirtyTwoImagesAndRejectsOneMore() {
        #expect(DecisionImage.limit == 32)
        let image = DecisionImage(name: "sample.jpg", jpeg: Data([1]))
        var draft = VerificationDraft()
        draft.images = Array(repeating: image, count: 32)
        #expect(VerificationMode.screen.request(from: draft)?.images.count == 32)
        draft.images.append(image)
        #expect(VerificationMode.screen.request(from: draft) == nil)
    }
}

extension DecisionToolTests {
    @Test func templatePersistsOnlyActiveQuestionsAndLabels() throws {
        var set = DraftQuestionSet()
        #expect(QuestionTemplate(name: "Empty", set: set) == nil)
        set.select(.multiple)
        set.questions[0].kind = .score
        set.questions[0].prompt = "Severity?"
        set.questions[0].choices[0].text = "Hidden"
        set.questions[1].prompt = "Inactive"
        set.select(.single)
        let template = try #require(QuestionTemplate(name: "  Priority ", set: set))
        let data = try JSONEncoder().encode([template])
        let encoded = String(decoding: data, as: UTF8.self)
        #expect(!encoded.contains("Hidden"))
        #expect(!encoded.contains("Inactive"))
        let decoded = try #require(QuestionTemplate.decodeLibrary(data).first)
        #expect(decoded.name == "Priority")
        #expect(decoded.questionSet.resolve(defaults: []) == set.resolve(defaults: []))
        let duplicate = try JSONEncoder().encode([template, template])
        #expect(throws: CocoaError.self) { try QuestionTemplate.decodeLibrary(duplicate) }
        #expect(throws: DecodingError.self) { try QuestionTemplate.decodeLibrary(Data("[".utf8)) }
    }

    @Test func exportedRequestsPreserveQuotedTextAndUseEnvironmentForAuthentication() async throws {
        var draft = VerificationDraft()
        draft.content = "' \u{60} $HOME\nVERDICT_JSON\n\"café\""
        let request = try #require(VerificationMode.decide.request(from: draft))
        var config = ServerConfig(modelPath: "", mmprojPath: nil)
        config.shareOnNetwork = true
        config.networkAuth = .apiKey
        for format in DecisionCode.allCases {
            let code = try await format.render(request, config: config)
            #expect(code.contains(config.decisionsURL.absoluteString))
            #expect(code.contains("VERDICT_TOKEN"))
            let body: Data
            if format == .curl {
                let lines = code.split(separator: "\n")
                try #require(lines.count == 3)
                #expect(lines[0].hasSuffix("<<'VERDICT_JSON'"))
                body = Data(lines[1].utf8)
            } else {
                let prefix = format == .python ? "body = " : "body: "
                let suffix = format == .python ? ".encode(\"utf-8\")" : ","
                let line = try #require(code.components(separatedBy: prefix).last?.components(separatedBy: "\n").first)
                let literal = Data(line.dropLast(suffix.count).utf8)
                body = try Data(JSONDecoder().decode(String.self, from: literal).utf8)
            }
            let object = try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
            #expect((object["state"] as? [String: String])?["content"] == draft.content)
        }
    }
}

extension DecisionToolTests {
    @Test func attachmentMemoryLimitIncludesPreviouslyAddedImages() {
        let image = DecisionImage(name: "page.jpg", jpeg: Data(repeating: 0, count: 2 * 1024 * 1024))
        var draft = VerificationDraft()
        draft.images = Array(repeating: image, count: 16)
        #expect(VerificationMode.decide.request(from: draft) != nil)
        draft.images.append(DecisionImage(name: "extra.jpg", jpeg: Data([1])))
        #expect(VerificationMode.decide.request(from: draft) == nil)
    }
}
