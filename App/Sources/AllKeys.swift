import SwiftUI
#if os(macOS)
import AMSKeys
#endif

/// 7.2: the key is ⇧⌘? (was ⌘?). 7.1: the keys of the Mac app for the shared All keys window (AMS-Keys). The keys are fixed. Mac only: the iPhone and
/// iPad have no menu keys.
enum AllKeysList {
    struct Line: Equatable { let id: String, symbol: String, title: String, key: String }
    struct Card: Equatable { let title: String, lines: [Line] }
    private static func l(_ id: String, _ symbol: String, _ title: String, _ key: String) -> Line {
        Line(id: id, symbol: symbol, title: title, key: key)
    }
    static let cards: [Card] = [
        Card(title: "Add", lines: [
            l("newJar", "plus.circle", "New jar", "⌘N"),
            l("newBake", "flame", "New bake", "⌥⌘N"),
            l("newRecipe", "book", "New recipe", "⇧⌘N"),
        ]),
        Card(title: "Find and go", lines: [
            l("search", "magnifyingglass", "Search", "⌘F"),
            l("settings", "gearshape", "Settings", "⌘,"),
            l("prevPhoto", "chevron.left", "Previous photo, in the viewer", "←"),
            l("nextPhoto", "chevron.right", "Next photo, in the viewer", "→"),
        ]),
        Card(title: "Help", lines: [
            l("keys", "keyboard", "Show all keys", "⇧⌘?"),
        ]),
    ]
}

#if os(macOS)
struct AllKeysView: View {
    @Environment(\.dismissWindow) private var dismissWindow
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        KeysWindow(groups: AllKeysList.cards.map { c in
                       KeysGroup(title: c.title, rows: c.lines.map { KeysRow(id: $0.id, symbol: $0.symbol, title: $0.title, key: $0.key) })
                   },
                   tint: .orange,
                   openHelp: {
                       dismissWindow(id: "keys")
                       // The guide opens inside the main window: bring that window back first if it was closed.
                       let mainIsOpen = NSApp.windows.contains { $0.isVisible && $0.title != "All keys" && $0.canBecomeMain }
                       if !mainIsOpen { openWindow(id: "main") }
                       DispatchQueue.main.asyncAfter(deadline: .now() + (mainIsOpen ? 0.1 : 0.6)) {
                           NotificationCenter.default.post(name: .openRoute, object: Route.guide)
                       }
                   },
                   done: { dismissWindow(id: "keys") })
    }
}
#endif

#if os(macOS)
import AppKit

/// 7.2: ⇧⌘? is macOS's own key for "open the Help menu"; the system takes it before a menu item with that key is
/// asked. Caught here, ahead of the menus (as in PARAGON 382). Layout-free: its shifted character must be "?".
struct AllKeysMacKey: ViewModifier {
    @Environment(\.openWindow) private var openWindow
    @State private var monitor: Any?
    func body(content: Content) -> some View {
        content
            .onAppear {
                guard monitor == nil else { return }
                monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
                    let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
                    let key = event.charactersIgnoringModifiers
                    let shifted = event.characters(byApplyingModifiers: .shift)
                    if flags == [.command, .shift], shifted == "?" || key == "?" || key == "/" {
                        openWindow(id: "keys")
                        return nil
                    }
                    return event
                }
            }
            .onDisappear { if let monitor { NSEvent.removeMonitor(monitor) }; monitor = nil }
    }
}
#endif
