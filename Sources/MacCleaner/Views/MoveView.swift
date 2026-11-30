import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct MoveView: View {
    @EnvironmentObject var state: AppState
    @State private var folder: URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads")
    @State private var entries: [FileEntry] = []
    @State private var selection: Set<String> = []
    @State private var isLoading = false
    @State private var isDropTargeted = false

    private var folders: [(String, URL)] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        var list: [(String, URL)] = [
            ("Downloads", home.appendingPathComponent("Downloads")),
            ("Desktop", home.appendingPathComponent("Desktop")),
            ("Documents", home.appendingPathComponent("Documents")),
            ("Movies", home.appendingPathComponent("Movies")),
            ("Pictures", home.appendingPathComponent("Pictures")),
            ("Music", home.appendingPathComponent("Music")),
        ]
        if !list.contains(where: { $0.1 == state.internalScreenshotFolder }) {
            list.insert(("Screenshots", state.internalScreenshotFolder), at: 0)
        }
        return list
    }

    private var selectedSize: Int64 {
        entries.filter { selection.contains($0.id) }.map(\.size).reduce(0, +)
    }

    var body: some View {
        // The table is the page; header and footer are pinned so the Move button always stays visible.
        table
            .overlay {
                if isDropTargeted {
                    RoundedRectangle(cornerRadius: 8).stroke(.tint, lineWidth: 3)
                }
            }
            .onDrop(of: [.fileURL], isTargeted: $isDropTargeted, perform: handleDrop)
            .safeAreaInset(edge: .top, spacing: 0) { header }
            .safeAreaInset(edge: .bottom, spacing: 0) { footer }
            .task(id: folder) { await reload() }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            PageHeader(
                title: "Move to SSD",
                subtitle: "Same folder layout on the SSD: \(folder.tildePath) → \(destinationText). Each file is copied and checked first; the original is removed only after the copy matches."
            )
            .lineLimit(3)
            HStack {
                Picker("Folder", selection: $folder) {
                    ForEach(folders, id: \.1) { name, url in
                        Text(name).tag(url)
                    }
                }
                .frame(maxWidth: 260)
                Button("Choose files…", action: chooseFiles)
                Spacer()
            }
        }
        .padding([.horizontal, .top], 20)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.bar)
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(selection.isEmpty ? "Select files (⌘-click for several) or drop them here from Finder." : "\(selection.count) selected · \(Bytes.format(selectedSize))")
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Move to \(state.ssdDisplayName)") {
                    let urls = entries.filter { selection.contains($0.id) }.map(\.url)
                    Task {
                        await state.move(urls)
                        selection = []
                        await reload()
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(selection.isEmpty || state.ssd == nil)
            }
            if state.ssd == nil {
                Label("Connect \(state.ssdDisplayName) to move files.", systemImage: "externaldrive.badge.exclamationmark")
                    .foregroundStyle(.orange)
            } else if let last = state.log.first {
                Text(last)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(.bar)
    }

    private var destinationText: String {
        guard let ssd = state.ssdURL else { return "\(state.ssdDisplayName)/\(FileMover.offloadFolderName)/…" }
        return FileMover.mirroredURL(for: folder, ssd: ssd).path
    }

    private var table: some View {
        Table(entries, selection: $selection) {
            TableColumn("Name") { entry in
                HStack {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: entry.url.path))
                        .resizable().frame(width: 18, height: 18)
                    Text(entry.url.lastPathComponent).lineLimit(1).truncationMode(.middle)
                    if state.busyPaths.contains(entry.id) {
                        ProgressView().controlSize(.mini)
                    }
                }
                .contextMenu {
                    Button("Show in Finder") { Finder.reveal(entry.url) }
                }
            }
            TableColumn("Size") { entry in
                Text(Bytes.format(entry.size)).monospacedDigit()
            }
            .width(min: 70, ideal: 90, max: 120)
            TableColumn("Modified") { entry in
                Text(entry.modified.formatted(date: .abbreviated, time: .omitted))
            }
            .width(min: 80, ideal: 110, max: 140)
        }
        .overlay {
            if isLoading {
                ProgressView()
            } else if entries.isEmpty {
                Text("Nothing here.").foregroundStyle(.secondary)
            }
        }
    }

    private func reload() async {
        isLoading = true
        entries = await state.listFolder(folder)
        selection = selection.filter { id in entries.contains { $0.id == id } }
        isLoading = false
    }

    private func chooseFiles() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = true
        panel.directoryURL = folder
        panel.prompt = "Move to SSD"
        guard panel.runModal() == .OK else { return }
        let urls = panel.urls
        Task {
            await state.move(urls)
            await reload()
        }
    }

    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        Task {
            var urls: [URL] = []
            for provider in providers {
                if let url = try? await provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier) as? Data,
                   let fileURL = URL(dataRepresentation: url, relativeTo: nil) {
                    urls.append(fileURL)
                }
            }
            await state.move(urls)
            await reload()
        }
        return true
    }
}
