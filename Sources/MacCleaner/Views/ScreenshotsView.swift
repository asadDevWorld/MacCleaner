import AppKit
import SwiftUI

struct ScreenshotsView: View {
    @EnvironmentObject var state: AppState
    @State private var isSweeping = false

    var body: some View {
        Form {
            Section {
                PageHeader(
                    title: "Screenshots",
                    subtitle: "Save screenshots and screen recordings to the SSD while it's plugged in, and to the Mac when it isn't."
                )
                .padding(.vertical, 8)
            }

            Section("Right now") {
                LabeledContent("Saving to") {
                    HStack {
                        Text(state.screenshotLocation.tildePath).textSelection(.enabled)
                        Image(systemName: DiskInfo.isOnInternalDisk(state.screenshotLocation) ? "laptopcomputer" : "externaldrive.fill")
                            .foregroundStyle(DiskInfo.isOnInternalDisk(state.screenshotLocation) ? .orange : .green)
                    }
                }
            }

            Section("Automatic") {
                Toggle("Save to SSD whenever it's connected", isOn: $state.screenshotAutoSwitch)
                Toggle("When the SSD connects, move screenshots taken while it was unplugged", isOn: $state.sweepScreenshotsOnConnect)
                    .disabled(!state.screenshotAutoSwitch)
                LabeledContent("When connected") {
                    Text(state.ssdScreenshotFolder?.path ?? "\(state.ssdDisplayName) not connected")
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
                LabeledContent("When unplugged") {
                    HStack {
                        Text(state.internalScreenshotFolder.tildePath).foregroundStyle(.secondary)
                        Button("Change…", action: chooseInternalFolder)
                    }
                }
                Text("MacCleaner has to be running for the switch to happen, so turn on “Open at login” in Settings.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Existing screenshots") {
                HStack {
                    Text("Move screenshots and recordings in \(state.internalScreenshotFolder.tildePath) to the SSD. Other files stay.")
                    Spacer()
                    if isSweeping {
                        ProgressView().controlSize(.small)
                    }
                    Button("Move now") {
                        isSweeping = true
                        Task {
                            await state.sweepScreenshots()
                            isSweeping = false
                        }
                    }
                    .disabled(state.ssd == nil || isSweeping)
                }
                if let folder = state.ssdScreenshotFolder {
                    Button("Open SSD screenshots folder") {
                        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                        NSWorkspace.shared.open(folder)
                    }
                }
            }

            Section {
                ActivityLog()
            }
        }
        .formStyle(.grouped)
        .onAppear { state.refreshDisks() }
    }

    private func chooseInternalFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.directoryURL = state.internalScreenshotFolder
        guard panel.runModal() == .OK, let url = panel.url, DiskInfo.isOnInternalDisk(url) else { return }
        state.internalScreenshotFolder = url
        state.applyScreenshotLocation()
    }
}
