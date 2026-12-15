import Foundation

/// Based on the Radio detail pane, not screen width or device orientation.
struct KyroRadioDetailLayout: Equatable, Sendable {
    var recentStationColumns = 2
    var showsArtworkGrid = false
    var historySideInset = 0

    init() {}

    init(width: Double, isPad: Bool, accessibilityText: Bool) {
        guard isPad, width.isFinite, width >= 0 else { return }
        if accessibilityText || width < 420 {
            recentStationColumns = 1
        } else if width >= 640 {
            recentStationColumns = width >= 900 ? 4 : 3
            showsArtworkGrid = true
        }
        // Only publish geometry changes that affect layout. Keep centered rows
        // readable without losing the List's own swipe/confirmation behavior.
        historySideInset = Int(min(512, max(0, (width - 720) / 2)) / 8) * 8
    }
}

#if os(iOS)
import SwiftUI

extension EnvironmentValues {
    @Entry var kyroRadioDetailLayout = KyroRadioDetailLayout()
}

struct KyroRadioArtworkGrid<Content: View>: View {
    let tileSize: CGFloat
    @ViewBuilder let content: () -> Content

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: tileSize, maximum: tileSize), spacing: 14)],
                  alignment: .leading, spacing: 14, content: content)
            .padding(.horizontal, 20)
    }
}
#endif
