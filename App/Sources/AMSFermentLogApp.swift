import SwiftUI

@main
struct AMSFermentLogApp: App {
    @StateObject private var store: Store
    #if os(iOS)
    @UIApplicationDelegateAdaptor(QuickActionAppDelegate.self) private var quickActions
    #endif
    @Environment(\.scenePhase) private var phase

    /// 7.8.3: the alarm buttons are ready before any window is: "Burped" on a reminder starts a closed app without one.
    init() {
        let s = Store()
        _store = StateObject(wrappedValue: s)
        Alarms.setUp(store: s)
        #if os(macOS)
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { s.keepBeforeQuitting() }   // 7.8.4: the last change is not lost
        }
        #endif
    }

    var body: some Scene {
        // 🚨 Mac: NO modifiers on the view inside the WindowGroup that change its type between launches,
        // and a fixed id — otherwise the Mac app can start with no window.
        WindowGroup(id: "main") {
            StartGate { RootView() }   // 7.8.4
                .environmentObject(store)
                #if os(iOS)
                .onOpenURL { url in   // 7.7: a tap on a jar in the Jars widget
                    guard let id = WidgetBridge.jarID(from: url) else { return }
                    Alarms.pendingRoute = .jar(id)
                    Task { try? await Task.sleep(nanoseconds: 600_000_000); Alarms.deliverPendingRoute() }
                }
                #endif
                #if os(macOS)
                .modifier(AllKeysMacKey())   // 7.2: ⇧⌘? (the menu key is taken by macOS); a fixed modifier, never conditional at run time
                #endif
        }
        // Alarm hooks sit on the scene, never on the window's view (a Mac trap). `initial: true` = once at launch.
        .onChange(of: phase, initial: true) { _, now in
            if now == .background { store.saveBeforeLeaving() }   // 7.8.4
            if now == .active { store.drainWidgetBurps(); Alarms.applyPresses(); store.publishWidgetSnapshot(); Alarms.reschedule(store: store); Task { try? await Task.sleep(nanoseconds: 500_000_000); Alarms.deliverPendingRoute(); QuickAction.deliver() } }
        }
        .onChange(of: store.data) { _, _ in Alarms.applyPresses(onlyNew: true); Alarms.reschedule(store: store) }
        .onChange(of: store.device) { _, _ in Alarms.reschedule(store: store) }
        #if os(macOS)
        .defaultSize(width: 1040, height: 720)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New jar") { post(.jarNew) }.keyboardShortcut("n")
                Button("New bake") { post(.bakeNew) }.keyboardShortcut("n", modifiers: [.command, .option])
                Button("New recipe") { post(.recipeNew) }.keyboardShortcut("n", modifiers: [.command, .shift])
            }
            CommandGroup(after: .textEditing) {
                Button("Search") { post(.search) }.keyboardShortcut("f")
            }
            CommandGroup(replacing: .help) {
                Button("How it works") { post(.guide) }
                Button("What's new") { post(.whatsNew) }
                // 7.1: the shared All keys window.
                AllKeysCommand()
            }
        }
        #endif
        #if os(macOS)
        Window("All keys", id: "keys") { AllKeysView() }
            .windowResizability(.contentMinSize)
        // ⌘, opens Settings in its own window, as Mac apps do.
        Settings {
            StartGate { NavigationStack { SettingsScreen().routes() }.textFieldStyle(.seen) }
                .environmentObject(store)
                .frame(minWidth: 520, minHeight: 560)
                // Settings › Appearance counts for this window too (it used to follow the Mac only).
                .preferredColorScheme(ProcessInfo.processInfo.arguments.contains("-dark") ? .dark : store.device.appearance.scheme)
        }
        #endif
    }

    #if os(macOS)
    private struct AllKeysCommand: View {
        @Environment(\.openWindow) private var openWindow
        var body: some View { Button("All keys\u{2009}\u{2009}\u{21E7}\u{2318}?") { openWindow(id: "keys") } }   // 7.2: the key itself is caught by AllKeysMacKey
    }
    private func post(_ r: Route) { NotificationCenter.default.post(name: .openRoute, object: r) }
    #endif
}
