import Testing
import VerdictDomain

struct ModelCapacityTests {
    private func suggest(_ options: [ModelCapacity], gb: UInt64, pressure: MemoryPressure = .normal) -> ModelRelease? {
        ModelCapacity.suggestion(from: options, physicalMemory: gb * ModelRelease.gibibyte, pressure: pressure)
    }

    private func installed(_ release: ModelRelease) -> ModelCapacity {
        ModelCapacity(release: release, requiredDiskBytes: 0, availableDiskBytes: nil)
    }

    @Test func prefersRecommendedMemoryAndInstalledModels() {
        let flash = ModelCapacity(release: .deciderFlash, requiredDiskBytes: 6, availableDiskBytes: 6)
        let clef = ModelCapacity(release: .clef2Q4, requiredDiskBytes: 35, availableDiskBytes: 36)
        #expect(suggest([flash, clef], gb: 7) == nil)
        #expect(suggest([flash, clef], gb: 8) == .deciderFlash)
        #expect(suggest([flash, clef], gb: 36) == .deciderFlash)
        #expect(suggest([flash, clef], gb: 48) == .clef2Q4)
        #expect(suggest([flash, clef, installed(.decider27BQ4)], gb: 48) == .decider27BQ4)
        #expect(suggest([flash, installed(.clef2Q8)], gb: 64) == .clef2Q8)
    }

    @Test func excludesUnavailableModelsAndUnconfirmedDownloads() {
        let full = ModelCapacity(release: .clef2Q4, requiredDiskBytes: 35, availableDiskBytes: 34)
        let unknown = ModelCapacity(release: .deciderFlash, requiredDiskBytes: 6, availableDiskBytes: nil)
        let localOnly = ModelCapacity(release: .clef2Q8, requiredDiskBytes: 50, availableDiskBytes: 64)
        #expect(suggest([full, unknown, localOnly], gb: 128) == nil)
        #expect(full.hasSpace == false)
        #expect(unknown.hasSpace == nil)
    }

    @Test func elevatedPressureFavorsLowerMemoryAndCriticalPressurePausesSuggestions() {
        let choices = [installed(.clef2Q8), installed(.deciderFlash)]
        #expect(suggest(choices, gb: 64, pressure: .elevated) == .deciderFlash)
        #expect(suggest(choices, gb: 64, pressure: .critical) == nil)
    }
}
