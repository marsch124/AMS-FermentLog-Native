import Foundation
import Security

// 7.7: the Home Screen widget "Jars". Compiled into BOTH the app and the widget extension.
// No App Group can be registered, so the two share through two Keychain items in the app's own access group:
//   "snapshot"  - what the widget shows (written by the app after every save, and by the widget after "Burped")
//   "pending"   - burps tapped on the widget, waiting for the app to write them into the jar's Timeline

/// One jar as the widget shows it.
struct WidgetJar: Codable, Equatable, Identifiable {
    var id: String
    var name: String
    /// `Logic.FermentKind` raw value: kimchi, sauerkraut, pickles, other (the widget picks the colour from it).
    var kind: String
    /// "2026-11-25": the widget works out "Day N" itself, so it stays right over midnight.
    var startDate: String
    /// The coming burp-alarm times (earliest first); empty when this jar has no burp alarm.
    var slots: [Date]
    var lastBurp: Date?

    /// The next burp time still to come.
    func nextBurp(now: Date) -> Date? { slots.first { $0 > now } }

    /// "Day N": the start day is Day 1. nil when the start day is unreadable.
    func dayNumber(now: Date, calendar: Calendar = .current) -> Int? {
        let p = startDate.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3, let s = calendar.date(from: DateComponents(year: p[0], month: p[1], day: p[2])) else { return nil }
        let n = calendar.dateComponents([.day], from: calendar.startOfDay(for: s), to: calendar.startOfDay(for: now)).day ?? 0
        return max(0, n) + 1
    }

    /// What the widget shows straight after "Burped": a slot within 3 hours after the burp is skipped (the same rule as the alarm).
    func afterBurp(at: Date) -> WidgetJar {
        var j = self
        j.lastBurp = at
        j.slots = slots.filter { !($0 > at && $0.timeIntervalSince(at) <= 3 * 3600) }
        return j
    }
}

struct WidgetSnapshot: Codable, Equatable {
    var jars: [WidgetJar] = []
    var updated = Date.distantPast

    /// The jars in the order the widget shows them: the one most due first; jars without an alarm after those, by name.
    static func ordered(_ jars: [WidgetJar], now: Date) -> [WidgetJar] {
        jars.sorted { a, b in
            switch (a.nextBurp(now: now), b.nextBurp(now: now)) {
            case let (x?, y?): return x == y ? a.name < b.name : x < y
            case (_?, nil): return true
            case (nil, _?): return false
            default: return a.name == b.name ? a.id < b.id : a.name < b.name
            }
        }
    }
}

/// A burp tapped on the widget.
struct PendingBurp: Codable, Equatable {
    var jarID: String
    var at: Date
}

enum WidgetBridge {
    static let service = "com.schabbauer.AMSFermentLog.widget"
    static let accessGroup = "D24ENP83QQ.com.schabbauer.AMSFermentLog"
    static let scheme = "amsfermentlog"
    static let widgetKind = "AMSFermentLogJars"
    /// Most jars kept in the snapshot (the medium widget shows up to 3).
    static let maxJars = 3
    static let maxSlots = 6

    static func jarURL(_ id: String) -> URL { URL(string: "\(scheme)://jar/\(id)") ?? URL(string: "\(scheme)://")! }
    /// The jar id of an `amsfermentlog://jar/<id>` link.
    static func jarID(from url: URL) -> String? {
        guard url.scheme == scheme, url.host == "jar" else { return nil }
        let id = url.path.split(separator: "/").first.map(String.init)
        return (id?.isEmpty == false) ? id : nil
    }

    // MARK: Snapshot

    static func readSnapshot() -> WidgetSnapshot {
        guard let d = read("snapshot"), let s = try? decoder.decode(WidgetSnapshot.self, from: d) else { return WidgetSnapshot() }
        return s
    }
    static func writeSnapshot(_ s: WidgetSnapshot) {
        if let d = try? encoder.encode(s) { write(d, "snapshot") }
    }

    // MARK: Pending burps

    static func pendingBurps() -> [PendingBurp] {
        guard let d = read("pending"), let p = try? decoder.decode([PendingBurp].self, from: d) else { return [] }
        return p
    }
    static func addPending(_ p: PendingBurp) {
        let all = Array((pendingBurps() + [p]).suffix(100))
        if let d = try? encoder.encode(all) { write(d, "pending") }
    }
    /// Removes the first `count` pending burps (the ones the app has written into the jars); newer ones stay.
    static func removePending(first count: Int) {
        let rest = Array(pendingBurps().dropFirst(count))
        if rest.isEmpty { delete("pending") } else if let d = try? encoder.encode(rest) { write(d, "pending") }
    }

    /// The widget's "Burped": remembers the burp for the app and shows it at once.
    @discardableResult
    static func burpFromWidget(jarID: String, at: Date = Date()) -> WidgetSnapshot {
        addPending(PendingBurp(jarID: jarID, at: at))
        var s = readSnapshot()
        if let i = s.jars.firstIndex(where: { $0.id == jarID }) { s.jars[i] = s.jars[i].afterBurp(at: at) }
        s.updated = at
        writeSnapshot(s)
        return s
    }

    // MARK: Keychain

    private static var encoder: JSONEncoder { let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601; return e }
    private static var decoder: JSONDecoder { let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601; return d }

    private static func query(_ account: String) -> [String: Any] {
        var q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account,
                                kSecAttrSynchronizable as String: false]
        #if os(iOS)
        q[kSecAttrAccessGroup as String] = accessGroup
        #else
        q[kSecUseDataProtectionKeychain as String] = true
        #endif
        return q
    }
    private static func read(_ account: String) -> Data? {
        var q = query(account)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess else { return nil }
        return out as? Data
    }
    private static func write(_ data: Data, _ account: String) {
        let q = query(account)
        let update = SecItemUpdate(q as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if update == errSecItemNotFound {
            var add = q
            add[kSecValueData as String] = data
            add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
            SecItemAdd(add as CFDictionary, nil)
        }
    }
    private static func delete(_ account: String) { SecItemDelete(query(account) as CFDictionary) }
}

extension WidgetBridge {
    /// Today as "2026-12-12" (used for the widget's sample jar).
    static var todayKey: String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        return String(format: "%04d-%02d-%02d", c.year ?? 2026, c.month ?? 1, c.day ?? 1)
    }
}
