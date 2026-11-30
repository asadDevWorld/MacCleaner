import AppKit
import SwiftUI

struct MenuBarView: View {
    @EnvironmentObject var state: AppState
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            diskRow("Mac", icon: "laptopcomputer", volume: state.internalDisk)
            diskRow(state.ssdDisplayName, icon: "externaldrive", volume: state.ssd)

            Divider()

            Button {
                Task { await state.quickClean() }
            } label: {
                HStack {
                    if state.isQuickCleaning {
                        ProgressView().controlSize(.small)
                    }
                    Text(state.isQuickCleaning ? "Cleaning…" : "Quick Clean \(state.isMeasuring ? "" : Bytes.format(state.quickCleanTotal))")
                        .frame(maxWidth: .infinity)
                }
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(state.isQuickCleaning)

            Label(
                DiskInfo.isOnInternalDisk(state.screenshotLocation) ? "Screenshots → Mac" : "Screenshots → SSD",
                systemImage: "camera.viewfinder"
            )
            .font(.caption)
            .foregroundStyle(.secondary)

            if let last = state.log.first {
                Text(last).font(.caption2).foregroundStyle(.secondary).lineLimit(2)
            }

            HStack {
                Button("Open MacCleaner") {
                    NSApp.activate(ignoringOtherApps: true)
                    openWindow(id: "main")
                }
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }
            }
        }
        .padding()
        .frame(width: 280)
        .onAppear { state.refreshDisks() }
    }

    private func diskRow(_ name: String, icon: String, volume: VolumeInfo?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Label(name, systemImage: icon).font(.headline)
                Spacer()
                Text(volume.map { "\(Bytes.format($0.available)) free" } ?? "Not connected")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            if let volume {
                ProgressView(value: volume.usedFraction)
                    .tint(volume.available < 15_000_000_000 ? .red : .accentColor)
            }
        }
    }
}
