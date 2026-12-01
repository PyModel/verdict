import Foundation
import Testing
@testable import VerdictCore

struct ServerAPIKeyTests {
    @Test func aNewKeyIsPrivateAndKeptAcrossCalls() throws {
        let folder = URL.temporaryDirectory.appending(path: "VerdictTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "api-key")

        let key = try ServerAPIKey.ensure(at: url)
        let permissions = try FileManager.default.attributesOfItem(atPath: url.path(percentEncoded: false))[.posixPermissions] as? Int

        #expect(key.hasPrefix("vk_") && key.count == 67)
        #expect(permissions == 0o600)
        #expect(try ServerAPIKey.ensure(at: url) == key)
        #expect(try ServerAPIKey.read(at: url) == key)
    }

    @Test func anEmptyKeyFileIsReplaced() throws {
        let folder = URL.temporaryDirectory.appending(path: "VerdictTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "api-key")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("\n".utf8).write(to: url)

        #expect(throws: ServerAPIKey.KeyError.self) { try ServerAPIKey.read(at: url) }
        #expect(try ServerAPIKey.ensure(at: url).hasPrefix("vk_"))
    }

    @Test func aPasswordMustBeLongPlainAndNotAComment() throws {
        let folder = URL.temporaryDirectory.appending(path: "VerdictTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "network-password")

        for weak in ["short", "has space1", "#comment1", ""] {
            #expect(throws: ServerAPIKey.KeyError.self) { try ServerAPIKey.savePassword(weak, to: url) }
        }
        try ServerAPIKey.savePassword("correct-horse", to: url)
        let permissions = try FileManager.default.attributesOfItem(atPath: url.path(percentEncoded: false))[.posixPermissions] as? Int
        #expect(try ServerAPIKey.read(at: url) == "correct-horse")
        #expect(permissions == 0o600)
    }
}
