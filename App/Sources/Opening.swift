import SwiftUI

/// 7.8.4: how the app gets at its file when it starts. Every step here can wait for iCloud, so none runs on the screen's thread.
struct Opening: Sendable {
    /// What the file on this device says.
    enum Read: Sendable {
        /// Read, and understood.
        case data(AppData)
        /// There is no file (a first start).
        case noFile
        /// There is a file, but its content cannot be understood. It is never written over blind (Store.write parks it).
        case unknown
        /// There is a file, but its content is not on this device yet, or cannot be read just now.
        case notYet
    }
    /// Finds the app's folder (iCloud Drive, or this device when iCloud is off) and makes the folders in it.
    var find: @Sendable () -> URL
    /// The version already on this device, without asking iCloud for a newer one. Never waits for a download.
    var here: @Sendable (URL) -> Read
    /// The newest version. Waits for iCloud as long as it takes.
    var newest: @Sendable (URL) -> Read

    static func file(in home: URL) -> URL { home.appendingPathComponent(Store.fileName) }

    static func readHere(_ url: URL) -> Read {
        guard isThere(url) else { return .noFile }
        // A file that is only a name on this device: opening it would wait for the download.
        if let s = (try? url.resourceValues(forKeys: [.ubiquitousItemDownloadingStatusKey]))?.ubiquitousItemDownloadingStatus, s == .notDownloaded { return .notYet }
        return understood(try? Data(contentsOf: url))
    }
    static func readNewest(_ url: URL) -> Read {
        guard isThere(url) else { return .noFile }
        try? FileManager.default.startDownloadingUbiquitousItem(at: url)
        return understood(Store.readBytes(url))
    }
    private static func understood(_ raw: Data?) -> Read {
        guard let raw else { return .notYet }
        return (try? JSONDecoder.app.decode(AppData.self, from: raw)).map(Read.data) ?? .unknown
    }
    /// Downloaded or not (an older system shows a file not downloaded yet as ".name.icloud").
    private static func isThere(_ u: URL) -> Bool {
        let fm = FileManager.default
        return fm.fileExists(atPath: u.path)
            || fm.fileExists(atPath: u.deletingLastPathComponent().appendingPathComponent("." + u.lastPathComponent + ".icloud").path)
    }
}

extension AppData {
    /// 7.8.4: only what was changed here since `base`: the rest is left to the newest file, so something removed
    /// for good on another device does not come back from an older version.
    func changes(since base: AppData) -> AppData {
        var out = self
        out.batches.removeAll { base.batches.contains($0) }
        out.presets.removeAll { base.presets.contains($0) }
        out.recipes.removeAll { base.recipes.contains($0) }
        out.bakes.removeAll { base.bakes.contains($0) }
        out.lessons.removeAll { base.lessons.contains($0) }
        out.servings.removeAll { base.servings.contains($0) }
        return out
    }
}

/// 7.8.4: the app's screen as soon as there is something to show; until then one line that says what it waits for.
struct StartGate<Content: View>: View {
    @EnvironmentObject var store: Store
    @ViewBuilder var content: () -> Content
    var body: some View {
        ZStack { if store.isOpen { content() } else { StartWaiting(notHere: store.notHereYet) } }
    }
}

struct StartWaiting: View {
    /// The file is in iCloud, but its content is not on this device yet.
    var notHere: Bool
    @State private var seconds = 0
    var body: some View {
        VStack(spacing: 10) {
            ProgressView()
            Text(line).font(.body).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .opacity(seconds > 0 ? 1 : 0)   // an ordinary start is quicker than this, and nothing flashes by
        .accessibilityIdentifier("start-waiting")
        .task { while !Task.isCancelled { try? await Task.sleep(nanoseconds: 1_000_000_000); seconds += 1 } }
    }
    private var line: String {
        if notHere { return "Your jars are in iCloud, not on this device yet. They show here as soon as they have arrived; that needs the internet." }
        return seconds < 5 ? "Opening your jars\u{2026}" : "iCloud is slow to answer. Your jars show here as soon as it does."
    }
}

extension AppData {
    /// Takes out what was removed before `cutoff`, for good.
    mutating func dropRemoved(before cutoff: Date) {
        func keep<T: Record>(_ list: inout [T]) { list.removeAll { ($0.deletedAt ?? .distantFuture) < cutoff } }
        keep(&batches); keep(&presets); keep(&recipes); keep(&bakes); keep(&lessons); keep(&servings)
    }
}

extension AppData {
    /// This safety copy put back over `now`, as changes made now: what it puts back and what it takes away are then the newest
    /// change of each item. So a restore holds when its save is cut off, and against a device that still has the older state.
    func restored(over now: AppData) -> AppData {
        let soon = Date().addingTimeInterval(1)
        // Past the version it replaces too: dates are kept in whole seconds, and another device's clock can run ahead.
        func after(_ d: Date?) -> Date { max(soon, (d ?? .distantPast).addingTimeInterval(1)) }
        func put<T: Record>(_ copy: [T], _ here: [T]) -> [T] {
            var out = copy
            for i in out.indices {
                let old = here.first { $0.id == out[i].id }
                guard old != out[i] else { continue }
                out[i].modifiedAt = after(old?.modifiedAt)
                if out[i].isRemoved, old?.isRemoved == false { out[i].deletedAt = soon }
            }
            let ids = Set(copy.map(\.id))
            return out + here.filter { !ids.contains($0.id) }.map { r in   // not in the copy: removed, like by hand
                var r = r
                if !r.isRemoved { r.deletedAt = soon; r.modifiedAt = after(r.modifiedAt) }
                return r
            }
        }
        var out = self
        out.format = max(format, now.format)   // a device on an older version still sees that it must be updated
        out.batches = put(batches, now.batches); out.presets = put(presets, now.presets); out.recipes = put(recipes, now.recipes)
        out.bakes = put(bakes, now.bakes); out.lessons = put(lessons, now.lessons); out.servings = put(servings, now.servings)
        if settings != now.settings { out.settings.modifiedAt = after(now.settings.modifiedAt) }
        return out
    }
}

extension Date {
    /// The date of a change made now to something last changed at `old`: never older than that, also when another device's clock runs ahead.
    static func change(after old: Date?) -> Date {
        let now = Date()
        guard let old, old > now else { return now }
        return old.addingTimeInterval(1)
    }
}
