import SwiftUI
import VerdictApplication

struct DownloadProgressItem: View {
    let downloader: ModelDownloader

    var body: some View {
        if case .downloading(_, let received, let total) = downloader.phase, total > 0 {
            Text("Downloading model: \(received * 100 / total)%")
        }
    }
}
