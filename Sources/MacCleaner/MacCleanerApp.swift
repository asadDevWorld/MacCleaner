import AppKit
import SwiftUI

/// Brings the window back when the app is opened again from Applications, Spotlight or the Dock.
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Set by the main window once SwiftUI hands it an `openWindow` action.
    static var openMainWindow: (() -> Void)?

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            AppDelegate.openMainWindow?()
        }
        NSApp.activate(ignoringOtherApps: true)
        return true
    }
}

@main
struct MacCleanerApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var state = AppState()

    var body: some Scene {
        Window("MacCleaner", id: "main") {
            MainView()
                .environmentObject(state)
                .frame(minWidth: 560, minHeight: 480)
        }
        .defaultSize(width: 920, height: 640)

        MenuBarExtra {
            MenuBarView()
                .environmentObject(state)
        } label: {
            Image(systemName: "internaldrive")
        }
        .menuBarExtraStyle(.window)
    }
}

enum AppSection: String, CaseIterable, Identifiable {
    case overview = "Overview"
    case clean = "Clean"
    case simulators = "Simulators"
    case move = "Move to SSD"
    case space = "Space Usage"
    case screenshots = "Screenshots"
    case settings = "Settings"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .overview: return "gauge.with.dots.needle.50percent"
        case .clean: return "sparkles"
        case .simulators: return "iphone"
        case .move: return "externaldrive.badge.plus"
        case .space: return "chart.bar.xaxis"
        case .screenshots: return "camera.viewfinder"
        case .settings: return "gearshape"
        }
    }
}

struct MainView: View {
    @EnvironmentObject var state: AppState
    @Environment(\.openWindow) private var openWindow
    // Optional launch argument for testing: open --args -startSection "Move to SSD"
    @State private var section: AppSection? = AppSection(rawValue: UserDefaults.standard.string(forKey: "startSection") ?? "") ?? .overview

    var body: some View {
        NavigationSplitView {
            List(AppSection.allCases, selection: $section) { item in
                Label(item.rawValue, systemImage: item.icon).tag(item)
            }
            .navigationSplitViewColumnWidth(min: 160, ideal: 190)
        } detail: {
            Group {
                switch section ?? .overview {
                case .overview: OverviewView(section: $section)
                case .clean: CleanView()
                case .simulators: SimulatorsView()
                case .move: MoveView()
                case .space: SpaceView()
                case .screenshots: ScreenshotsView()
                case .settings: SettingsView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        // Show in the Dock while the window is open; live only in the menu bar once it's closed.
        .onAppear {
            AppDelegate.openMainWindow = { openWindow(id: "main") }
            NSApp.setActivationPolicy(.regular)
        }
        .onDisappear {
            NSApp.setActivationPolicy(.accessory)
        }
    }
}
