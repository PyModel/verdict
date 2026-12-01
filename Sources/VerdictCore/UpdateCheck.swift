public enum UpdateCheck: Equatable, Sendable {
    case upToDate(latest: String)
    case available(AppRelease)
    case noReleases
}
