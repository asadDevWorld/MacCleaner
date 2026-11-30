import SwiftUI

struct SpaceView: View {
    @EnvironmentObject var state: AppState
    @State private var confirmLink: SpaceEntry?

    var body: some View {
        List {
            Section {
                PageHeader(
                    title: "Space Usage",
                    subtitle: "What's taking room on your internal disk. Folders already linked to the SSD are listed at the end of each group."
                )
                .padding(.vertical, 8)
                if state.spaceSections.isEmpty && !state.isScanningSpace {
                    Button("Scan now") { Task { await state.scanSpace() } }
                        .buttonStyle(.borderedProminent)
                }
            }
            ForEach(state.spaceSections) { section in
                Section(section.title) {
                    ForEach(section.entries) { entry in
                        row(entry)
                    }
                }
            }
            if state.isScanningSpace {
                HStack {
                    ProgressView().controlSize(.small)
                    Text("Measuring folders…").foregroundStyle(.secondary)
                }
            }
        }
        .toolbar {
            Button {
                Task { await state.scanSpace() }
            } label: {
                Label("Rescan", systemImage: "arrow.clockwise")
            }
            .disabled(state.isScanningSpace)
        }
        .task {
            if state.spaceSections.isEmpty {
                await state.scanSpace()
            }
        }
        .confirmationDialog(
            "Move \(confirmLink?.url.tildePath ?? "") to the SSD?",
            isPresented: Binding(get: { confirmLink != nil }, set: { if !$0 { confirmLink = nil } }),
            presenting: confirmLink
        ) { entry in
            Button("Move and link") { Task { await state.moveAndLink(entry.url) } }
        } message: { entry in
            Text("Quit any app that uses this folder first. It will be copied to the SSD, checked, then replaced by a link, the same way ~/.gradle is set up now. While the SSD is unplugged, that tool won't find its data.")
        }
    }

    private func row(_ entry: SpaceEntry) -> some View {
        HStack(spacing: 10) {
            Image(systemName: entry.linkTarget != nil ? "link" : "folder")
                .foregroundStyle(entry.linkTarget != nil ? .green : .secondary)
                .frame(width: 20)
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.url.lastPathComponent).lineLimit(1)
                if let target = entry.linkTarget {
                    Text("On SSD → \(target)").font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                }
            }
            Spacer(minLength: 8)
            if entry.linkTarget == nil {
                Text(Bytes.format(entry.size)).monospacedDigit()
                if state.busyPaths.contains(entry.id) {
                    ProgressView().controlSize(.small)
                } else if entry.canMoveAndLink {
                    Button("Move & link") { confirmLink = entry }
                        .disabled(state.ssd == nil)
                }
            }
            Button {
                Finder.reveal(entry.url)
            } label: {
                Image(systemName: "magnifyingglass")
            }
            .buttonStyle(.borderless)
            .help("Show in Finder")
        }
    }
}
