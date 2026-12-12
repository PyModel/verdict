import Foundation
import Testing
import VerdictDomain
import VerdictInfrastructure

struct MacModelResourcesTests {
    @Test func inspectsTheDestinationVolumeWithoutCreatingTheFolder() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString).appending(path: "models")
        let capacities = await MacModelResources.capacities(for: [.clef2Q4: folder])
        let capacity = try #require(capacities.first)
        #expect(capacity.requiredDiskBytes == ModelRelease.clef2Q4.downloadSize + FileModelStorage.spareBytes)
        #expect(capacity.availableDiskBytes != nil)
        #expect(!FileManager.default.fileExists(atPath: folder.path))
    }

    @Test func anInvalidDestinationCannotBeSuggestedForDownload() async throws {
        let file = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try Data().write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        let options = await MacModelResources.capacities(for: [.deciderFlash: file])
        let blocked = try #require(options.first)
        #expect(blocked.availableDiskBytes == nil)
        #expect(blocked.hasSpace == nil)
    }

    @Test func excludesExistingProjectorAndSeparatesManualFilesFromDownloads() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let projector = ModelRelease.clef2Projector
        let url = folder.appending(path: projector.name)
        try Data().write(to: url)
        let handle = try FileHandle(forWritingTo: url)
        try handle.truncate(atOffset: UInt64(projector.size))
        try handle.close()
        let options = await MacModelResources.capacities(for: [.clef2Q4: folder, .clef2Q8: folder])
        let q4 = try #require(options.first { $0.release == .clef2Q4 })
        let q8 = try #require(options.first { $0.release == .clef2Q8 })
        #expect(q4.requiredDiskBytes == ModelRelease.clef2Q4.model.size + FileModelStorage.spareBytes)
        #expect(q8.requiredDiskBytes == ModelRelease.clef2Q8.model.size)
    }
}
