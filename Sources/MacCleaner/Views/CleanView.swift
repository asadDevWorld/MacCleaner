import AppKit
import SwiftUI

struct CleanView: View {
    @EnvironmentObject var state: AppState
    @State private var confirmItem: CleanupItem?
    @State private var pendingFolder: URL?
    @State private var addError: String?

    private var builtIn: [CleanupItem] { state.cleanupItems.filter { !$0.isCustom } }
    private var custom: [CleanupItem] { state.cleanupItems.filter(\.isCustom) }

    var body: some View {
        List {
            Section {
                PageHeader(title: "Clean", subtitle: "Everything here is rebuilt automatically. Tick the items you want one-tap Quick Clean to include.")
                    .padding(.vertical, 8)
            }
            Section("Built in") {
                ForEach(builtIn) { item in
                    row(item)
                }
            }
            Section {
                ForEach(custom) { item in
                    row(item)
                }
                Button {
                    chooseFolder()
                } label: {
                    Label("Add folder…", systemImage: "plus")
                }
            } header: {
                Text("Your folders")
            } footer: {
                Text("Add cache folders of your own tools. Everything inside them gets deleted when cleaned. Your own files (Desktop, Documents, Downloads…) and protected folders can't be added.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .toolbar {
            Button {
                Task { await state.measureAll() }
            } label: {
                Label("Rescan", systemImage: "arrow.clockwise")
            }
            .disabled(state.isMeasuring)
        }
        .confirmationDialog(
            confirmItem?.title ?? "",
            isPresented: Binding(get: { confirmItem != nil }, set: { if !$0 { confirmItem = nil } }),
            presenting: confirmItem
        ) { item in
            Button("Clean", role: .destructive) {
                Task { await state.clean(item.id) }
            }
        } message: { item in
            Text(item.warning ?? "Deletes everything inside \(item.detail).")
        }
        .confirmationDialog(
            "When should \(pendingFolder?.lastPathComponent ?? "") be cleaned?",
            isPresented: Binding(get: { pendingFolder != nil }, set: { if !$0 { pendingFolder = nil } }),
            presenting: pendingFolder
        ) { url in
            Button("Any time") { add(url, onlyWhenSSDConnected: false) }
            Button("Only while the SSD is connected") { add(url, onlyWhenSSDConnected: true) }
        } message: { _ in
            Text("Pick “Only while the SSD is connected” for fallback caches your tools use when the SSD is unplugged.")
        }
        .alert("Can't add this folder", isPresented: Binding(get: { addError != nil }, set: { if !$0 { addError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(addError ?? "")
        }
    }

    private func row(_ item: CleanupItem) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: item.icon)
                .font(.title3)
                .foregroundStyle(.tint)
                .frame(width: 26)
            VStack(alignment: .leading, spacing: 4) {
                Text(item.title).font(.headline)
                Text(item.detail)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let note = item.note {
                    Label(note, systemImage: "checkmark.circle").font(.caption).foregroundStyle(.green)
                }
                if let warning = item.warning {
                    Label(warning, systemImage: "exclamationmark.triangle").font(.caption).foregroundStyle(.orange)
                }
                HStack(spacing: 14) {
                    if item.allowsQuickClean {
                        Toggle("Quick Clean", isOn: Binding(
                            get: { item.quickClean },
                            set: { state.setQuickClean(item.id, $0) }
                        ))
                        .toggleStyle(.checkbox)
                    }
                    if item.isCustom, let folder = state.customFolders.first(where: { "custom:" + $0.path == item.id }) {
                        Toggle("Only while SSD is connected", isOn: Binding(
                            get: { folder.onlyWhenSSDConnected },
                            set: { state.setCustomFolderOnlyWhenSSD(path: folder.path, $0) }
                        ))
                        .toggleStyle(.checkbox)
                        Button("Remove", role: .destructive) { state.removeCustomFolder(path: folder.path) }
                            .buttonStyle(.link)
                    }
                }
                .font(.caption)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 6) {
                if let size = item.size {
                    Text(Bytes.format(size)).monospacedDigit().font(.headline)
                } else if state.isMeasuring {
                    ProgressView().controlSize(.small)
                }
                if item.isWorking {
                    ProgressView().controlSize(.small)
                } else {
                    Button("Clean") {
                        if item.warning != nil || item.isCustom {
                            confirmItem = item
                        } else {
                            Task { await state.clean(item.id) }
                        }
                    }
                    .disabled(item.size == 0)
                }
            }
        }
        .padding(.vertical, 6)
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.showsHiddenFiles = true
        panel.directoryURL = FileManager.default.homeDirectoryForCurrentUser
        panel.prompt = "Add"
        panel.message = "Choose a cache folder. Everything inside it will be deleted when you clean it."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        if let problem = CleanupCatalog.problem(withCustomFolder: url) {
            addError = problem
        } else {
            pendingFolder = url
        }
    }

    private func add(_ url: URL, onlyWhenSSDConnected: Bool) {
        addError = state.addCustomFolder(url, onlyWhenSSDConnected: onlyWhenSSDConnected)
    }
}
