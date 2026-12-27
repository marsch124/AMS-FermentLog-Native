import Foundation
#if canImport(WidgetKit)
import WidgetKit
#endif

/// 7.7: the app's side of the "Jars" Home Screen widget (the shared part is Shared/WidgetBridge.swift).
extension WidgetSnapshot {
    /// The fermenting jars as the widget shows them, the one most due first (at most `WidgetBridge.maxJars`).
    static func build(from data: AppData, now: Date) -> WidgetSnapshot {
        let jars = data.liveBatches.filter { Logic.batchStatus($0) == .fermenting }.map { b in
            WidgetJar(id: b.id, name: b.title, kind: Logic.guessKind(b).rawValue, startDate: b.startDate,
                      slots: Array(Logic.burpSlots(for: b, settings: data.settings, from: now, days: 3).prefix(WidgetBridge.maxSlots)),
                      lastBurp: Logic.lastBurp(b))
        }
        return WidgetSnapshot(jars: Array(WidgetSnapshot.ordered(jars, now: now).prefix(WidgetBridge.maxJars)), updated: now)
    }
}

extension Store {
    /// Writes the widget's snapshot and asks the widget to look again. Called after every save and when the app starts.
    func publishWidgetSnapshot() {
        #if os(iOS)
        guard !isTestRun, settled else { return }
        let jarKind: (Batch) -> String = { UserDefaults.standard.string(forKey: "stepKind-\($0.id)") ?? Logic.guessKind($0).rawValue }
        var s = WidgetSnapshot.build(from: data, now: Date())
        // The kind chosen in the Step sheet on this device wins over the guess (same as the jar's own colour in the app).
        s.jars = s.jars.map { j in var j = j; if let b = data.batch(j.id) { j.kind = jarKind(b) }; return j }
        if WidgetBridge.readSnapshot() != s { WidgetBridge.writeSnapshot(s) }
        WidgetCenter.shared.reloadTimelines(ofKind: WidgetBridge.widgetKind)
        WalkGlance.write(data)   // 7.8: the Walk Through Board figure
        #endif
    }

    /// Writes the burps tapped on the widget into the jars' Timelines. Safe to call often; each burp is written once.
    func drainWidgetBurps() {
        #if os(iOS)
        guard !isTestRun, settled, !drainingWidget, !needsUpdate else { return }
        let pending = WidgetBridge.pendingBurps()
        guard !pending.isEmpty else { return }
        for b in Store.applyPendingBurps(pending, to: data) { save(b) }
        drainingWidget = true   // 7.8.4: the taps go only once they are written
        Task { if await saveAndWait() { WidgetBridge.removePending(first: pending.count) }; drainingWidget = false }
        Alarms.reschedule(store: self)
        publishWidgetSnapshot()
        #endif
    }

    /// Pure core of the draining: the jars that change, each pending burp becoming a "Burped the jar" line on its jar
    /// (a jar that is gone is skipped; a burp already written for the same minute is not written twice).
    nonisolated static func applyPendingBurps(_ pending: [PendingBurp], to data: AppData) -> [Batch] {
        var changed: [String: Batch] = [:]
        var order: [String] = []
        for p in pending {
            guard var b = changed[p.jarID] ?? data.batch(p.jarID) else { continue }
            let day = Logic.isoDay(p.at), time = Logic.clock(p.at)
            if b.steps.contains(where: { $0.kind == "burp" && $0.date == day && $0.time == time }) { continue }
            Logic.burped(&b, at: p.at)
            if changed[b.id] == nil { order.append(b.id) }
            changed[b.id] = b
        }
        return order.compactMap { changed[$0] }
    }
}
