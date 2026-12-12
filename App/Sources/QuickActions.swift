import SwiftUI
#if os(iOS)
import UIKit
#endif

// 6.9: the four actions under a long press on the app icon (iPhone and iPad Home Screen).
// The list itself is in project.yml (UIApplicationShortcutItems); this file receives a press and hands it to RootView.

enum QuickAction: String, CaseIterable {
    case burp, taste, newJar, newBake

    static let prefix = "com.schabbauer.AMSFermentLog."
    var type: String { Self.prefix + rawValue }
    init?(type: String) {
        guard type.hasPrefix(Self.prefix) else { return nil }
        self.init(rawValue: String(type.dropFirst(Self.prefix.count)))
    }

    /// A press waiting for a screen that listens (a cold start).
    @MainActor static var pending: QuickAction?

    /// Hands a waiting press to RootView, then forgets it.
    @MainActor static func deliver() {
        guard let a = pending else { return }
        NotificationCenter.default.post(name: .quickAction, object: a)
    }

    @MainActor static func received(_ type: String) {
        guard let a = QuickAction(type: type) else { return }
        pending = a
        deliver()
    }
}

extension Notification.Name {
    static let quickAction = Notification.Name("quickAction")
    /// Asks an open jar page to show its Timeline (Taste test action).
    static let showTimeline = Notification.Name("showTimeline")
    /// 7.6: open the camera on this jar's page (object: the jar's id).
    static let openJarCamera = Notification.Name("openJarCamera")
}

extension Logic {
    /// Burp action: the jars the burp reminder rings for (fermenting, burp alarm on), newest start first.
    static func jarsToBurp(_ data: AppData) -> [Batch] {
        data.batches.filter { !$0.isRemoved && burpAlarmOn($0) }.sorted { $0.startDate > $1.startDate }
    }

    /// Taste test action: the fermenting jar whose next taste test is due soonest; none planned → the newest fermenting jar.
    static func jarForTasteTest(_ data: AppData) -> Batch? {
        let fermenting = data.batches.filter { !$0.isRemoved && batchStatus($0) == .fermenting }
        let planned = fermenting.compactMap { b in nextCheckDue(b).map { (b, $0) } }
        if let first = planned.min(by: { $0.1 != $1.1 ? $0.1 < $1.1 : $0.0.startDate < $1.0.startDate }) { return first.0 }
        return fermenting.max { $0.startDate < $1.startDate }
    }

    /// The line after the Burp action.
    static func burpActionText(_ jars: [Batch], at: Date) -> String {
        switch jars.count {
        case 0: "No jar has its burp alarm on, so nothing was burped."
        case 1: "Burped \(jars[0].title) at \(clock(at))"
        default: "Burped \(jars.count) jars at \(clock(at))"
        }
    }
}

#if os(iOS)
/// Catches the press: on a cold start it comes with the new window, otherwise through the scene.
final class QuickActionAppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        if let item = options.shortcutItem { MainActor.assumeIsolated { QuickAction.received(item.type) } }
        let config = UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
        config.delegateClass = QuickActionSceneDelegate.self
        return config
    }
}

final class QuickActionSceneDelegate: NSObject, UIWindowSceneDelegate {
    func windowScene(_ windowScene: UIWindowScene, performActionFor shortcutItem: UIApplicationShortcutItem,
                     completionHandler: @escaping (Bool) -> Void) {
        MainActor.assumeIsolated { QuickAction.received(shortcutItem.type) }
        completionHandler(QuickAction(type: shortcutItem.type) != nil)
    }
}
#endif
