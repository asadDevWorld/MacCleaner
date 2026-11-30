import AppKit
import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        Form {
            Section {
                PageHeader(title: "Settings", subtitle: "Choose your SSD, where moved files go, and what MacCleaner must never touch.")
                    .padding(.vertical, 8)
            }

            Section {
                Picker("Use this drive", selection: $state.ssdName) {
                    if state.ssdName.isEmpty {
                        Text("Choose a drive…").tag("")
                    }
                    ForEach(state.externalVolumes) { volume in
                        Text("\(volume.name) (\(Bytes.format(volume.available)) free)").tag(volume.name)
                    }
                    if !state.ssdName.isEmpty && !state.externalVolumes.contains(where: { $0.name == state.ssdName }) {
                        Text("\(state.ssdName) (not connected)").tag(state.ssdName)
                    }
                }
                if state.externalVolumes.isEmpty {
                    Text("No external drive found. Plug one in and it appears here.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                TextField("Folder on the SSD", text: $state.offloadFolderName, prompt: Text(Preferences.defaultOffloadFolderName))
                LabeledContent("Moved files go to") {
                    Text("/Volumes/\(state.ssdDisplayName)/\(Preferences.offloadFolderName)/")
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
            } header: {
                Text("External SSD")
            } footer: {
                Text("Moved files keep their place relative to your home folder, so ~/Downloads/a.zip lands in …/\(Preferences.offloadFolderName)/Downloads/a.zip. Renaming the folder only affects future moves.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                ForEach(state.extraProtectedPaths, id: \.self) { path in
                    HStack {
                        Image(systemName: "lock.fill").foregroundStyle(.secondary)
                        Text(path)
                        Spacer()
                        Button("Remove") { state.removeProtectedPath(path) }
                            .buttonStyle(.link)
                    }
                }
                Button {
                    chooseProtectedFolder()
                } label: {
                    Label("Add folder…", systemImage: "plus")
                }
            } header: {
                Text("Your protected folders")
            } footer: {
                Text("These, and everything inside them, are never moved, linked or used as a cleanup folder. Built-in protection already covers your home folders, Library essentials, Keychains, iCloud, app containers, Simulator folders, ~/.ssh, ~/.claude and system folders.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Startup") {
                Toggle("Open at login", isOn: Binding(
                    get: { state.launchAtLogin },
                    set: { state.setLaunchAtLogin($0) }
                ))
                Text("Needed for automatic screenshot switching. Works when the app is in /Applications.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("What MacCleaner never does") {
                Text("""
                • It never deletes your projects, documents, photos or app settings.
                • It never overwrites a file on the SSD. Name clashes get “ 2”, “ 3”…
                • It removes an original only after the SSD copy matches in size and file count.
                • It never moves or links Simulator folders, Keychains, iCloud, Claude's memory (~/.claude) or system folders.
                • It never touches anything already on the SSD.
                """)
                .font(.callout)
                .foregroundStyle(.secondary)
            }

            Section {
                Button("Quit MacCleaner") { NSApp.terminate(nil) }
            }
        }
        .formStyle(.grouped)
        .onAppear { state.refreshDisks() }
    }

    private func chooseProtectedFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.showsHiddenFiles = true
        panel.directoryURL = FileManager.default.homeDirectoryForCurrentUser
        panel.prompt = "Protect"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        state.addProtectedPath(url)
    }
}
