import SwiftUI

struct OverviewView: View {
    @EnvironmentObject var state: AppState
    @Binding var section: AppSection?

    private var oldRuntimesSize: Int64 {
        state.runtimes.filter { !$0.isNewest && $0.deletable }.map(\.sizeBytes).reduce(0, +)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                PageHeader(title: "Overview", subtitle: "Your internal disk and your SSD at a glance.")

                AdaptiveStack {
                    DiskCard(title: "Internal (Mac)", icon: "laptopcomputer", volume: state.internalDisk)
                    DiskCard(title: state.ssdDisplayName, icon: "externaldrive", volume: state.ssd, missingText: "Not connected")
                }

                if state.ssdName.isEmpty {
                    suggestion(
                        icon: "externaldrive.badge.questionmark",
                        title: "Choose your SSD",
                        text: "Plug in your external drive, then pick it in Settings. MacCleaner never writes to a drive you haven't chosen.",
                        button: "Open Settings"
                    ) { section = .settings }
                }

                quickCleanCard

                if oldRuntimesSize > 0 {
                    suggestion(
                        icon: "iphone",
                        title: "Older Simulator runtimes: \(Bytes.format(oldRuntimesSize))",
                        text: "These are the biggest thing on your internal disk. Delete the iOS versions you don't test on.",
                        button: "Review"
                    ) { section = .simulators }
                }

                if !state.screenshotAutoSwitch && DiskInfo.isOnInternalDisk(state.screenshotLocation) {
                    suggestion(
                        icon: "camera.viewfinder",
                        title: "Screenshots are saving to the internal disk",
                        text: "Turn on automatic switching so screenshots go to the SSD whenever it's plugged in.",
                        button: "Set up"
                    ) { section = .screenshots }
                }

                ActivityLog()
            }
            .padding(24)
        }
        .toolbar {
            Button {
                state.refreshDisks()
                Task { await state.measureAll() }
            } label: {
                Label("Refresh", systemImage: "arrow.clockwise")
            }
        }
    }

    private var quickCleanCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Quick Clean", systemImage: "sparkles").font(.headline)
            Text("Removes caches, logs and leftovers that apps rebuild by themselves. It doesn't touch your projects, documents, settings, simulators or anything on the SSD.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Button {
                    Task { await state.quickClean() }
                } label: {
                    if state.isQuickCleaning {
                        ProgressView().controlSize(.small)
                    } else {
                        Text(state.isMeasuring ? "Clean" : "Clean \(Bytes.format(state.quickCleanTotal))")
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(state.isQuickCleaning)

                Button("See what's included") { section = .clean }
                    .buttonStyle(.link)
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 12))
    }

    private func suggestion(icon: String, title: String, text: String, button: String, action: @escaping () -> Void) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon).font(.title2).foregroundStyle(.tint).frame(width: 28)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                Text(text).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Button(button, action: action)
        }
        .padding()
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 12))
    }
}
