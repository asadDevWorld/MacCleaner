import AppKit
import SwiftUI

struct DiskCard: View {
    let title: String
    let icon: String
    let volume: VolumeInfo?
    var missingText = "Not connected"

    private var tint: Color {
        guard let volume else { return .secondary }
        if volume.available < 15_000_000_000 { return .red }
        if volume.available < 40_000_000_000 { return .orange }
        return .green
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: icon)
                .font(.headline)
            if let volume {
                Text("\(Bytes.format(volume.available)) free")
                    .font(.system(size: 28, weight: .semibold, design: .rounded))
                    .foregroundStyle(tint)
                ProgressView(value: volume.usedFraction)
                    .tint(tint)
                Text("\(Bytes.format(volume.used)) used of \(Bytes.format(volume.total))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Text(missingText)
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 12))
    }
}

struct PageHeader: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.largeTitle.bold())
            Text(subtitle).foregroundStyle(.secondary)
        }
    }
}

struct ActivityLog: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        if !state.log.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text("Recent activity").font(.headline)
                ForEach(state.log.prefix(8), id: \.self) { line in
                    Text(line)
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
            }
        }
    }
}

enum Finder {
    static func reveal(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }
}

/// Lays out children side by side on wide windows and stacked on narrow ones.
struct AdaptiveStack<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 16) { content }
            VStack(alignment: .leading, spacing: 16) { content }
        }
    }
}
