import SwiftUI

struct SimulatorsView: View {
    @EnvironmentObject var state: AppState
    @State private var confirm: SimRuntime?

    var body: some View {
        List {
            Section {
                PageHeader(
                    title: "Simulator Runtimes",
                    subtitle: "Each iOS version is a multi-GB disk image on your internal disk. macOS doesn't allow these on an external drive, so the only way to free the space is to delete versions you don't use. Xcode can download one again any time (Settings → Components)."
                )
                .padding(.vertical, 8)
            }
            Section("Installed: \(Bytes.format(state.runtimes.map(\.sizeBytes).reduce(0, +)))") {
                if state.runtimes.isEmpty {
                    Text(state.isMeasuring ? "Loading…" : "No runtimes found.").foregroundStyle(.secondary)
                }
                ForEach(state.runtimes) { runtime in
                    HStack(spacing: 12) {
                        Image(systemName: runtime.platform == "watchOS" ? "applewatch" : "iphone")
                            .font(.title3).frame(width: 26)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(runtime.title).font(.headline)
                                if runtime.isNewest {
                                    Text("Newest: keep")
                                        .font(.caption.bold())
                                        .padding(.horizontal, 6).padding(.vertical, 2)
                                        .background(.green.opacity(0.2), in: Capsule())
                                }
                            }
                            Text("Build \(runtime.build) · \(runtime.deviceCount) simulator(s) use it")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 8)
                        Text(Bytes.format(runtime.sizeBytes)).monospacedDigit().font(.headline)
                        if state.busyPaths.contains(runtime.id) {
                            ProgressView().controlSize(.small)
                        } else {
                            Button("Delete…") { confirm = runtime }
                                .disabled(!runtime.deletable)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
            Section {
                ActivityLog()
            }
        }
        .toolbar {
            Button {
                Task { await state.measureAll() }
            } label: {
                Label("Refresh", systemImage: "arrow.clockwise")
            }
        }
        .confirmationDialog(
            "Delete \(confirm?.title ?? "")?",
            isPresented: Binding(get: { confirm != nil }, set: { if !$0 { confirm = nil } }),
            presenting: confirm
        ) { runtime in
            Button("Delete \(runtime.title)", role: .destructive) {
                Task { await state.deleteRuntime(runtime) }
            }
        } message: { runtime in
            Text("Frees \(Bytes.format(runtime.sizeBytes)). \(runtime.deviceCount) simulator(s) on this version and the apps installed in them will become unavailable. Your projects aren't affected, and you can download this version again from Xcode.")
        }
    }
}
