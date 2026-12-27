import Foundation
import SwiftUI
import UserNotifications
#if os(iOS)
import UIKit
#endif

// The burp alarm (morning and evening, with a "Burped" button on the notification) and the taste-test
// reminder. The plan itself is AlarmPlan (pure, tested); this file talks to the system.
@MainActor
enum Alarms {
    enum Permission { case notAsked, allowed, refused }

    /// A jar route that arrived (notification tap) before any screen was listening; the app picks it up on becoming active.
    static var pendingRoute: Route?
    /// 7.6: "Burped + picture" — the jar whose page should open the camera once it is on the screen.
    static var cameraForJar: String?
    fileprivate static var store: Store?
    /// True once a screen listens for routes; before that a waiting route stays where it is.
    static var screenListens: Bool { MainWindow.count > 0 }

    /// 7.8.3: "Burped" presses not yet proven to be in the data file. Kept on this device first, so a press is never lost
    /// while iCloud is slow, the file cannot be written or the app is stopped.
    private static let pressKey = "waitingBurps"
    struct Press: Codable, Equatable { var jarID: String; var at: Date }
    private(set) static var presses: [Press] = UserDefaults.standard.data(forKey: pressKey).flatMap { try? JSONDecoder().decode([Press].self, from: $0) } ?? [] {
        didSet { UserDefaults.standard.set(try? JSONEncoder().encode(presses), forKey: pressKey) }
    }
    /// 7.8.4: burps that wait for the newest jars.
    static func keep(_ jars: [String], at: Date) { presses += jars.map { Press(jarID: $0, at: at) }; applyPresses() }
    /// Writes the waiting presses into their jars. A burp already there for that minute is not written twice.
    /// `onlyNew`: called at every data change — only acts when a jar that was missing has arrived.
    static func applyPresses(onlyNew: Bool = false) { Task { await takeIn(onlyNew: onlyNew) } }
    private static var takingIn = false
    private static func takeIn(onlyNew: Bool = false) async {
        guard let store, store.settled, !takingIn, !store.isTestRun, !store.needsUpdate, !presses.isEmpty else { return }
        let here = presses.filter { store.data.batch($0.jarID) != nil }
        let changed = Store.applyPendingBurps(here.map { PendingBurp(jarID: $0.jarID, at: $0.at) }, to: store.data)
        if onlyNew && changed.isEmpty { return }
        takingIn = true; defer { takingIn = false }
        for b in changed { store.save(b) }
        if !here.isEmpty, await store.saveAndWait() { presses.removeAll { here.contains($0) } }
        // A jar that never came back within two weeks is gone.
        let old = Date().addingTimeInterval(-14 * 86_400)
        if presses.contains(where: { $0.at < old }) { presses.removeAll { $0.at < old } }
    }
    /// 🚨 Never on the screen's thread: taking a planned reminder away WAITS for the system's notification service, and the app
    /// stands still for as long as that is slow (seen in AMS Stop Complaining, 26 Dec 2026). One at a time, in order.
    private static let line = DispatchQueue(label: "com.schabbauer.AMSFermentLog.reminders", qos: .utility)
    private static func offScreen(_ work: @escaping () -> Void) async {
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in line.async { work(); c.resume() } }
    }
    private static let delegate = AlarmDelegate()
    private static var didSetUp = false
    private static var work: Task<Void, Never>?

    private static var center: UNUserNotificationCenter { UNUserNotificationCenter.current() }
    private static var quiet: Bool { ProcessInfo.processInfo.arguments.contains("-uiTesting") }

    /// 7.8.3: called while the app STARTS (App.init), before iOS hands over a pressed button — later is too late for a closed app. Sets the notification delegate and the "Burped" action.
    static func setUp(store: Store) {
        self.store = store
        store.onSettled = {   // 7.8.4: only now is the data the newest; everything outside the app follows it
            store.drainWidgetBurps(); applyPresses(); store.publishWidgetSnapshot(); reschedule(store: store); store.syncNow()
        }
        guard !quiet, !didSetUp else { return }
        didSetUp = true
        let burped = UNNotificationAction(identifier: "BURPED", title: "Burped", options: [])
        let withPicture = UNNotificationAction(identifier: "BURPED_PICTURE", title: "Burped + picture", options: [.foreground])   // 7.6
        center.setNotificationCategories([
            UNNotificationCategory(identifier: "BURP", actions: [burped, withPicture], intentIdentifiers: [], options: []),
            UNNotificationCategory(identifier: "TASTE", actions: [], intentIdentifiers: [], options: []),
            UNNotificationCategory(identifier: AlarmPlan.burpedCategory, actions: [], intentIdentifiers: [], options: []),
        ])
        center.delegate = delegate
    }

    static func permission() async -> Permission {
        guard !quiet else { return .notAsked }
        let s = await center.notificationSettings().authorizationStatus
        switch s {
        case .notDetermined: return .notAsked
        case .denied: return .refused
        default: return .allowed
        }
    }

    /// Asks iOS/macOS for permission to notify (only when not asked yet). Returns true when allowed.
    @discardableResult static func askPermission() async -> Bool {
        guard !quiet else { return false }
        switch await permission() {
        case .allowed: return true
        case .refused: return false
        case .notAsked:
            let ok = (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
            if ok, let s = store { reschedule(store: s) }
            return ok
        }
    }

    /// Plans the coming notifications afresh from the data and this device's switches. Cheap; call after any change.
    static func reschedule(store: Store) {
        guard !quiet, !store.isTestRun, store.settled else { return }   // 7.8.4: never from data that may be old
        work?.cancel()
        work = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 500_000_000)
            guard !Task.isCancelled else { return }
            await apply(store: store)
        }
    }

    private static var last: Task<Void, Never>?
    /// One plan at a time, in order: two at once could each undo the other's.
    private static func apply(store: Store) async {
        let before = last
        let now = Task { @MainActor in await before?.value; await plan(store: store) }
        last = now
        await now.value
    }
    private static func plan(store: Store) async {
        guard store.settled else { return }
        let plan = AlarmPlan.plan(data: store.data, burpHere: store.device.burpAlarmHere, tasteHere: store.device.tasteAlarmHere, now: Date())
        // The first time something should ring on this device, the system asks once whether it may.
        // (An alarm that is "on" but may never ring would be a silent failure.)
        // Asked beside the plan, never inside it: an unanswered question must not hold up later plans. Allowed → planned again.
        if !plan.isEmpty, await permission() == .notAsked { Task { @MainActor in await askPermission() }; return }
        guard await permission() == .allowed else { return }
        let wanted = Set(plan.map(\.id))
        let pending = await center.pendingNotificationRequests()
        let have = Set(pending.map(\.identifier))
        let stale = pending.map(\.identifier).filter { ($0.hasPrefix(AlarmPlan.burpPrefix) || $0.hasPrefix(AlarmPlan.tastePrefix)) && !wanted.contains($0) }
        if !stale.isEmpty { await offScreen { UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: stale) } }
        for p in plan where !have.contains(p.id) {
            let content = UNMutableNotificationContent()
            content.title = p.title; content.body = p.body
            content.sound = .default
            content.categoryIdentifier = p.category
            content.userInfo = ["batchID": p.batchID]
            content.threadIdentifier = p.batchID
            let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: p.fireAt)
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
            try? await center.add(UNNotificationRequest(identifier: p.id, content: content, trigger: trigger))
        }
        // A burp already logged for a jar: its ringing burp notifications are no longer needed.
        let delivered = await center.deliveredNotifications()
        var clear: [String] = []
        for n in delivered where n.request.identifier.hasPrefix(AlarmPlan.burpPrefix) {
            guard let id = n.request.content.userInfo["batchID"] as? String, let b = store.data.batch(id), let last = Logic.lastBurp(b) else { continue }
            if last >= n.date { clear.append(n.request.identifier) }
        }
        // A "Burped" note (the one that carries the burp sound) left over from an earlier burp.
        let oldNotes = delivered.filter { $0.request.identifier.hasPrefix(AlarmPlan.burpedPrefix) && $0.date < Date().addingTimeInterval(-AlarmPlan.burpedNoteSeconds) }
        clear += oldNotes.map(\.request.identifier)
        if !clear.isEmpty {
            let gone = clear
            await offScreen { UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: gone) }
        }
    }

    /// 6.5: "Burped" on a reminder plays a burp (one of the ten that are on, at random). The sound rides on a short note, because a notification's own
    /// sound is the one thing that plays reliably while the app stays closed. The note goes away again by itself;
    /// while the app is open it is sound only (see the delegate).
    private static func playBurp(batchID: String, jarTitle: String) async {
        guard let sound = BurpSounds.next() else { return }      // all burps off: quiet, as before 6.5
        let note = AlarmPlan.burpedNote(batchID: batchID, jarTitle: jarTitle, at: Date(), sound: sound)
        let content = UNMutableNotificationContent()
        content.title = note.title; content.body = note.body
        content.sound = UNNotificationSound(named: UNNotificationSoundName(note.sound))
        content.categoryIdentifier = note.category
        content.threadIdentifier = batchID
        content.userInfo = ["batchID": batchID]
        holdOn()
        try? await center.add(UNNotificationRequest(identifier: note.id, content: content, trigger: nil))
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(AlarmPlan.burpedNoteSeconds * 1_000_000_000))
            await offScreen { UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [note.id]) }
            letGo()
        }
    }

    #if os(iOS)
    /// Keeps the app awake in the background for the few seconds until the note is taken away.
    private static var noteTask: UIBackgroundTaskIdentifier = .invalid
    private static func holdOn() {
        guard noteTask == .invalid else { return }
        noteTask = UIApplication.shared.beginBackgroundTask(withName: "burped-note") {
            MainActor.assumeIsolated { Alarms.letGo() }
        }
    }
    private static func letGo() {
        guard noteTask != .invalid else { return }
        UIApplication.shared.endBackgroundTask(noteTask)
        noteTask = .invalid
    }
    #else
    private static func holdOn() {}
    private static func letGo() {}
    #endif

    /// Hands a waiting route to whichever screen is listening, then forgets it.
    static func deliverPendingRoute() {
        guard screenListens, let r = pendingRoute else { return }
        pendingRoute = nil
        NotificationCenter.default.post(name: .openRoute, object: r)
    }

    private static func log(_ jar: String, _ store: Store) async {
        presses.append(Press(jarID: jar, at: Date()))
        await store.freshRead()      // the newest file first: another device may have changed this jar meanwhile
        for _ in 0..<200 where takingIn { try? await Task.sleep(nanoseconds: 50_000_000) }
        await takeIn()
    }
    /// Mac: the app runs on with its window closed; the page needs one.
    private static func openWindowIfNone() { if MainWindow.count == 0, store?.isOpen == true { MainWindow.open?() } }   // 7.8.4: while the app opens, its window is there already

    fileprivate static func handle(action: String, batchID: String) async {
        guard let store else { return }
        if action == "BURPED" {
            await log(batchID, store)      // on disk before the system suspends the app
            guard let b = store.data.batch(batchID) else { return }   // the press waits until its jar is here
            await apply(store: store)
            await playBurp(batchID: b.id, jarTitle: b.title)
        } else if action == "BURPED_PICTURE" {   // 7.6: log the burp, open the jar, then the camera
            await log(batchID, store)
            guard let b = store.data.batch(batchID) else { return }
            await apply(store: store)
            cameraForJar = b.id
            pendingRoute = .jar(b.id)
            openWindowIfNone()
            try? await Task.sleep(nanoseconds: 600_000_000)
            deliverPendingRoute()
            try? await Task.sleep(nanoseconds: 700_000_000)
            NotificationCenter.default.post(name: .openJarCamera, object: b.id)
        } else if action == UNNotificationDefaultActionIdentifier, !batchID.isEmpty {
            pendingRoute = .jar(batchID)
            openWindowIfNone()
            // Give a window that is still starting a moment to begin listening, then offer it.
            try? await Task.sleep(nanoseconds: 600_000_000)
            deliverPendingRoute()
        }
    }
}

/// Receives the taps and the "Burped" button; kept alive by `Alarms`.
final class AlarmDelegate: NSObject, UNUserNotificationCenterDelegate, @unchecked Sendable {
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        // The burp after "Burped" needs no banner while the app is on the screen: just the sound.
        let options: UNNotificationPresentationOptions = notification.request.content.categoryIdentifier == AlarmPlan.burpedCategory ? [.sound] : [.banner, .list, .sound]
        DispatchQueue.main.async { completionHandler(options) }
    }

    /// 🚨 Keep the form WITH a completion handler: the `async` form tells iOS "handled" from a background thread, and
    /// UIKit stops the app for that (crash on a tap on a reminder, AMS Stop Complaining, 26 Dec 2026). Here: main thread.
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        Task { @MainActor in
            await self.take(response)
            completionHandler()
        }
    }
    private func take(_ response: UNNotificationResponse) async {
        let action = response.actionIdentifier
        let id = response.notification.request.content.userInfo["batchID"] as? String ?? ""
        await Alarms.handle(action: action, batchID: id)
    }
}

/// Counts the open main windows, and can open one: on the Mac the app keeps running with its window closed.
@MainActor enum MainWindow {
    static var count = 0
    static var open: (() -> Void)?
}
struct MainWindowWatch: ViewModifier {
    var changed: @MainActor () -> Void = {}
    #if os(macOS)
    @Environment(\.openWindow) private var openWindow
    #endif
    func body(content: Content) -> some View {
        content
            .onAppear {
                MainWindow.count += 1
                #if os(macOS)
                let open = openWindow
                MainWindow.open = { open(id: "main") }
                #endif
                changed()
            }
            .onDisappear { MainWindow.count = max(0, MainWindow.count - 1); changed() }
    }
}
