import SwiftUI
import VerdictCore

/// The menu line for a running download. A leaf view, so progress updates redraw only this line.
struct DownloadProgressItem: View {
    let downloader: ModelDownloader

    var body: some View {
        if case .downloading(let received, let total) = downloader.phase, total > 0 {
            Text("Downloading model: \(received * 100 / total)%")
        }
    }
}
