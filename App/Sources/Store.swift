import Foundation
import SwiftUI
#if os(iOS)
import UIKit
#endif

/// Everything the app knows, and the only thing allowed to touch disk.
/// One file in iCloud Drive (iPhone, iPad and Mac read the same one), merged per record before every
/// write, a safety copy each day (30 kept), and the pictures in a Photos folder next to it — the pattern
/// proven in AMS Subscriptions and AMS Shopping Companion, kept whole here.
@MainActor
final class Store: ObservableObject {
    @Published private(set) var data = AppData()
    @Published var syncPlace = "This device"
    /// When this device last read the shared file and merged it in.
    @Published private(set) var lastSynced: Date?
    @Published private(set) var safetyCopies: [URL] = []
    /// Copies iCloud had set aside (two devices wrote at the same moment) that this device merged in.
    @Published private(set) var conflictsMerged = 0
    /// The one short message at the bottom of the screen ("Jar removed · Undo"); gone by itself after four seconds.
    @Published var toast: Toast?
    private var toastWork: Task<Void, Never>?
    /// What iCloud says about the shared file right now: "Up to date", "Downloading…", "Uploading…", "Not in iCloud".
    @Published private(set) var cloudState = ""
    @Published private(set) var syncing = false
    /// Why the last save did not go through (iCloud not reachable, device full); nil once a save works again.
    @Published private(set) var saveProblem: String?
    /// This device's own settings (appearance, which alarms ring here). Never synced.
    @Published var device: DeviceSettings { didSet { if device != oldValue { device.save(to: defaults) } } }
    /// A newer version of the app saved the shared file. This older one does not write it — it would
    /// save it without the details it does not know — and says "Update this device first".
    var needsUpdate: Bool { data.format > AppData.currentFormat }

    let isTestRun: Bool
    // 7.8.4: known once iCloud has said where the folder is (at once in tests).
    private(set) var home: URL
    private(set) var photosURL: URL
    private var dataURL: URL
    private var copiesURL: URL
    /// 7.8.4: there is something to show. Before that the screen says what it waits for.
    @Published private(set) var isOpen = false
    /// 7.8.4: the newest file has been read. Until then nothing is written to it, and no reminder is planned.
    @Published private(set) var settled = false
    /// 7.8.4: the file is in iCloud, but its content is not on this device yet.
    @Published private(set) var notHereYet = false
    /// Called once, when `settled` turns true.
    var onSettled: (@MainActor () -> Void)?
    /// What was on this device at the start; changes made before the newest file is read are told apart with it.
    private var base = AppData()
    private var heldURL: URL
    private var takenIn: [NSFileVersion] = []
    /// Tests (their own folder) read and write at once; the app does both away from the screen.
    private let atOnce: Bool
    private var reading = false, readAgain = false
    private var writing = false, writeAgain = false
    /// Counts the writes, so a read that began before one is not taken in after it.
    private var writes = 0
    private var lastWriteOK = true
    var drainingWidget = false
    private let defaults: UserDefaults
    private var saveWork: Task<Void, Never>?
    private var watcher: FileWatcher?

    nonisolated static let containerID = "iCloud.com.schabbauer.AMSFermentLog"
    nonisolated static let fileName = "fermentlog.json"

    init(root: URL? = nil, opening: Opening? = nil) {
        let args = ProcessInfo.processInfo.arguments
        isTestRun = args.contains("-uiTesting")
        let d = isTestRun ? (UserDefaults(suiteName: "AMSFermentLog-UITest") ?? .standard) : .standard
        if isTestRun { d.removePersistentDomain(forName: "AMSFermentLog-UITest") }
        defaults = d
        device = DeviceSettings.load(from: d)
        atOnce = isTestRun || root != nil
        // 7.8.4: only tests know their folder at once; the app asks iCloud for it away from the screen (open below).
        home = root ?? (isTestRun ? FileManager.default.temporaryDirectory.appendingPathComponent("AMSFermentLog-UITest-\(UUID().uuidString)") : Store.localRoot)
        heldURL = (atOnce ? home : Store.localRoot).appendingPathComponent("Waiting changes.json")
        dataURL = Opening.file(in: home)
        copiesURL = home.appendingPathComponent("Safety copies")
        photosURL = home.appendingPathComponent("Photos")
        if let opening = opening ?? (atOnce ? nil : Store.iCloudOpening) {
            cloudState = "Reading the newest version\u{2026}"
            Task { await open(opening) }
            return
        }
        Store.makeFolders(in: home)
        isOpen = true; settled = true
        load()
        if isTestRun && args.contains("-sample") { data = AppData.sample }
        // Pictures: "-samplePhoto" gives the sample Cabbage jar a made-up picture (drawn here, no real photo).
        if isTestRun && args.contains("-samplePhoto"), let jpeg = SamplePhoto.jpeg(),
           let i = data.batches.firstIndex(where: { $0.id == "b_sample_cabbage" }) {
            let name = addPhoto(jpeg)
            if !name.isEmpty { data.batches[i].photos.insert(name, at: 0) }
        }
        // Pictures on Timeline lines (6.7): "-lineSamplePhotos" gives the sample Cabbage jar's lines made-up pictures —
        // two on "Packed it into the jar", one on the taste test, and one line that is only a picture.
        if isTestRun && args.contains("-lineSamplePhotos"), let i = data.batches.firstIndex(where: { $0.id == "b_sample_cabbage" }) {
            func pic(_ shade: Double) -> String { SamplePhoto.jpeg(shade: shade).map { addPhoto($0) } ?? "" }
            var b = data.batches[i]
            if let j = b.steps.firstIndex(where: { $0.text.hasPrefix("Packed") }) {
                b.steps[j].photos = [pic(0), pic(0.3)]
                b.steps[j].photoNotes = [b.steps[j].photos[0]: "Pressed down hard, brine over the top"]   // 7.5: the second stays without words
            }
            if let d = b.checkIns.last?.date { b.steps.append(Step(date: d, time: "08:20", text: "", photos: [pic(0.9)])) }
            if !b.checkIns.isEmpty {
                let p = pic(0.6)
                b.checkIns[b.checkIns.count - 1].photos = [p]
                b.checkIns[b.checkIns.count - 1].photoNotes = [p: "Lots of small bubbles, smells sour"]
            }
            data.batches[i] = b
        }
        // 7.3 pictures: "-friendRecipe" adds "r_sample_friend", the recipe Make a recipe builds from the sample Cabbage jar.
        if isTestRun && args.contains("-friendRecipe"), let b = data.batches.first(where: { $0.id == "b_sample_cabbage" }) {
            var r = Logic.friendRecipe(from: b)
            r.id = "r_sample_friend"
            data.recipes.append(r)
        }
        // Tests and pictures: as if a newer version had saved the file / as if a save had failed.
        if isTestRun && args.contains("-needsUpdate") { data.format = AppData.currentFormat + 1 }
        if isTestRun && args.contains("-saveProblem") { saveProblem = "The file could not be written." }
    }

    private static let iCloudOpening = Opening(find: {
        var root = localRoot
        if let cloud = FileManager.default.url(forUbiquityContainerIdentifier: containerID) { root = cloud.appendingPathComponent("Documents") }
        makeFolders(in: root)
        return root
    }, here: { Opening.readHere($0) }, newest: { Opening.readNewest($0) })

    nonisolated private static var localRoot: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("AMSFermentLog")
    }
    nonisolated private static func makeFolders(in home: URL) {
        for f in ["Safety copies", "Photos"] {
            try? FileManager.default.createDirectory(at: home.appendingPathComponent(f), withIntermediateDirectories: true)
        }
    }

    // MARK: Opening (7.8.4) — the screen never waits for iCloud

    /// The version on this device shows at once; the newest one is taken in when iCloud has it.
    private func open(_ o: Opening) async {
        let (root, here) = await Task.detached(priority: .userInitiated) { let root = o.find(); return (root, o.here(Opening.file(in: root))) }.value
        home = root
        dataURL = Opening.file(in: root)
        copiesURL = root.appendingPathComponent("Safety copies")
        photosURL = root.appendingPathComponent("Photos")
        // iCloud off at one start: its waiting changes stay for iCloud and never go into the file on this device.
        if !root.path.contains("Mobile Documents"), !atOnce { heldURL = heldURL.deletingLastPathComponent().appendingPathComponent("Waiting changes here.json") }
        let url = dataURL
        if case .data(let d) = here { base = d; data = heldChanges().map { AppData.merged(d, $0) } ?? d; isOpen = true }
        if case .notYet = here { notHereYet = true }
        while true {
            switch await Task.detached(priority: .userInitiated, operation: { o.newest(url) }).value {
            case .data(let d): settle(d); return
            case .noFile, .unknown: settle(nil); return
            case .notYet:
                // iCloud cannot hand over a newer one now (no internet): the version on this device is the one to go on with.
                if isOpen { settle(base); return }
                notHereYet = true
                try? await Task.sleep(nanoseconds: 2_000_000_000)
            }
        }
    }

    /// The newest file is read: changes made meanwhile go on top of it, then everything that waited for it.
    private func settle(_ newest: AppData?) {
        let held = heldChanges()
        let mine = isOpen && data != base ? data.changes(since: base) : nil
        // Another device may have changed the same thing meanwhile: its version is kept as a safety copy.
        if let newest, held != nil || mine != nil {
            let to = copiesURL.appendingPathComponent("Before waiting changes " + Store.stamp() + ".json")
            Task.detached(priority: .utility) { try? JSONEncoder.app.encode(newest).write(to: to, options: .atomic) }
        }
        var now = newest ?? data
        for d in [held, mine].compactMap({ $0 }) { now = AppData.merged(now, d) }
        if data != now { data = now }
        settled = true
        apply(FileRead(data: newest))
        base = newest ?? AppData()
        isOpen = true; notHereYet = false
        if held != nil || mine != nil { scheduleSave() }
        if let held {   // a restore cut off before its pictures were back
            let names = Store.photoFiles(in: held), from = photoMirrorURL, to = photosURL
            Task.detached(priority: .utility) { Store.bringBack(names, from: from, to: to) }
        }
        // Live updates: another device's save shows up here by itself. (Not for tests and not for a given root.)
        if !atOnce { watcher = FileWatcher(url: dataURL) { [weak self] in Task { @MainActor in self?.load() } } }
        onSettled?()
    }

    private func heldChanges() -> AppData? {
        (try? Data(contentsOf: heldURL)).flatMap { try? JSONDecoder.app.decode(AppData.self, from: $0) }
    }
    /// A change not in the shared file yet: kept on this device until it can go into the file.
    private func hold() {
        guard isOpen, data != base else { return }
        let mine = data.changes(since: base)
        let all = heldChanges().map { AppData.merged($0, mine) } ?? mine
        try? FileManager.default.createDirectory(at: heldURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder.app.encode(all).write(to: heldURL, options: .atomic)
    }

    /// Only after the shared file was really written, and nothing newer waits.
    private func dropHeld() {
        if data == base, FileManager.default.fileExists(atPath: heldURL.path) { try? FileManager.default.removeItem(at: heldURL) }
        // The copies iCloud had set aside are in the file now.
        let done = takenIn; takenIn = []
        if !done.isEmpty { Task.detached(priority: .utility) { for v in done { v.isResolved = true; try? v.remove() } } }
    }

    /// Waits until the newest file is read, `seconds` at most. True when it is.
    @discardableResult
    func waitUntilSettled(seconds: Double) async -> Bool {
        let end = Date().addingTimeInterval(seconds)
        while !settled, Date() < end, !Task.isCancelled { try? await Task.sleep(nanoseconds: 50_000_000) }
        return settled
    }

    // MARK: Load & save

    /// Reads the shared file and merges it in. In the app away from the screen (7.8.4), so a slow iCloud never holds it up.
    func load() {
        guard settled else { return }   // the start is still reading it
        if atOnce { apply(Store.readAll(dataURL)); return }
        if reading || writing { readAgain = true; return }
        reading = true
        let url = dataURL, before = writes
        Task {
            let read = await Task.detached(priority: .userInitiated) { Store.readAll(url) }.value
            reading = false
            // Something was written meanwhile: this read may be older than that. It is done again.
            if writing || writes != before { readAgain = true } else { apply(read) }
            if readAgain, !writing { readAgain = false; load() }
        }
    }
    /// The newest file, before something is changed from outside (a reminder button): 10 seconds at most.
    func freshRead() async {
        guard await waitUntilSettled(seconds: 10) else { return }
        load()
        for _ in 0..<200 where reading || readAgain { try? await Task.sleep(nanoseconds: 50_000_000) }
    }

    struct FileRead: @unchecked Sendable {
        var data: AppData?
        /// Copies iCloud had set aside, read and understood.
        var setAside: [AppData] = []
        var versions: [NSFileVersion] = []
    }
    nonisolated static func readAll(_ url: URL) -> FileRead {
        // iCloud keeps a new version of the file on its servers until someone asks for it — ask every time.
        let cloud = url.path.contains("Mobile Documents")
        if cloud { try? FileManager.default.startDownloadingUbiquitousItem(at: url) }
        var out = FileRead(data: readBytes(url).flatMap { try? JSONDecoder.app.decode(AppData.self, from: $0) })
        guard cloud else { return out }
        for v in NSFileVersion.unresolvedConflictVersionsOfItem(at: url) ?? [] {
            guard let raw = try? Data(contentsOf: v.url), let d = try? JSONDecoder.app.decode(AppData.self, from: raw) else { continue }
            out.setAside.append(d); out.versions.append(v)
        }
        return out
    }
    nonisolated static func readBytes(_ url: URL) -> Data? {
        var raw: Data?
        var err: NSError?
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &err) { u in raw = try? Data(contentsOf: u) }
        return raw
    }

    private func apply(_ read: FileRead) {
        // Merge, never a blind replace: anything this device changed that is not saved yet stays
        // (newest change per record wins).
        if let loaded = read.data {
            base = loaded   // what the shared file holds
            let both = AppData.merged(data, loaded)
            if both != data { data = both }
            lastSynced = Date()
        }
        mergeConflictCopies(read)
        syncPlace = inCloud ? "iCloud Drive" : "This device"
        purgeRemoved()
        refreshCopies()
        refreshCloudState()
    }

    var inCloud: Bool { dataURL.path.contains("Mobile Documents") }

    /// Reads iCloud's own flags on the file. "Up to date" means this device has the newest version and its own
    /// writes have gone up; anything else explains what is still moving.
    func refreshCloudState() {
        guard inCloud else { cloudState = "Not in iCloud — turn on iCloud Drive for this app on every device"; return }
        let keys: Set<URLResourceKey> = [.ubiquitousItemDownloadingStatusKey, .ubiquitousItemIsDownloadingKey, .ubiquitousItemIsUploadingKey,
                                         .ubiquitousItemIsUploadedKey, .ubiquitousItemDownloadingErrorKey, .ubiquitousItemUploadingErrorKey]
        guard let v = try? dataURL.resourceValues(forKeys: keys) else { cloudState = "No shared file yet"; return }
        if let e = v.ubiquitousItemUploadingError { cloudState = "Upload failed: \(e.localizedDescription)"; return }
        if let e = v.ubiquitousItemDownloadingError { cloudState = "Download failed: \(e.localizedDescription)"; return }
        if v.ubiquitousItemIsDownloading == true { cloudState = "Downloading…"; return }
        if v.ubiquitousItemIsUploading == true { cloudState = "Uploading…"; return }
        if let s = v.ubiquitousItemDownloadingStatus, s != .current { cloudState = "A newer version is waiting in iCloud"; return }
        if v.ubiquitousItemIsUploaded == false { cloudState = "Waiting to upload"; return }
        cloudState = "Up to date"
    }

    /// True once iCloud says this device has the newest version of the file (or we are not in iCloud at all).
    private var hasNewestVersion: Bool {
        guard inCloud, let v = try? dataURL.resourceValues(forKeys: [.ubiquitousItemDownloadingStatusKey, .ubiquitousItemIsDownloadingKey]) else { return true }
        return v.ubiquitousItemIsDownloading != true && (v.ubiquitousItemDownloadingStatus ?? .current) == .current
    }

    /// When two devices write at the same moment, iCloud keeps one write as the file and sets the other
    /// aside as a "conflict copy" nobody sees — that is how a morning of edits vanished once in AMS
    /// Subscriptions. Every copy set aside is merged in here (newest change per record wins), then cleared.
    /// 7.8.4: only the copies that were read and taken in are cleared.
    private func mergeConflictCopies(_ read: FileRead) {
        guard !read.setAside.isEmpty else { return }
        for other in read.setAside { data = AppData.merged(data, other) }
        conflictsMerged += read.setAside.count
        scheduleSave()
        takenIn += read.versions   // cleared once the file with them in it is written
    }

    /// Settings › Sync now (and every return to the app): ask iCloud for the newest version, wait for it
    /// (up to ten seconds), merge it in, and write the result back so the other devices get this one's changes.
    func syncNow() {
        guard settled, !syncing else { return }
        syncing = true
        Task { [weak self] in
            guard let self else { return }
            if inCloud {
                try? FileManager.default.startDownloadingUbiquitousItem(at: dataURL)
                for _ in 0..<20 where !hasNewestVersion {
                    refreshCloudState()
                    try? await Task.sleep(nanoseconds: 500_000_000)
                }
            }
            saveWork?.cancel()
            await freshRead()
            await saveAndWait()
            lastSynced = Date()
            refreshCloudState()
            syncing = false
        }
    }

    /// Debounced, so typing a name does not write the file on every letter.
    func scheduleSave() {
        saveWork?.cancel()
        saveWork = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 400_000_000)
            guard !Task.isCancelled else { return }
            self?.saveWork = nil   // nil = no save waiting
            self?.saveNow()
        }
    }

    /// 7.8.4: the file is written away from the screen. A change made while a write runs is kept and written next.
    func saveNow() {
        guard settled else { hold(); return }
        if writing { writeAgain = true; return }
        data.savedAt = Date()
        if atOnce { finishWrite(Store.write(data, to: dataURL, copies: copiesURL), of: data); return }
        writing = true
        let snapshot = data, url = dataURL, copies = copiesURL
        Task {
            let out = await Task.detached(priority: .userInitiated) { Store.write(snapshot, to: url, copies: copies) }.value
            writing = false
            finishWrite(out, of: snapshot)
            if writeAgain { writeAgain = false; saveNow() }
            else if readAgain, !reading { readAgain = false; load() }
        }
    }

    struct Written: Sendable { var data: AppData; var problem: String?; var held = false }

    /// The coordinated write of the shared file, merged with what is there first. Safe on any thread.
    nonisolated static func write(_ data: AppData, to dataURL: URL, copies copiesURL: URL) -> Written {
        var out = Written(data: data)
        var err: NSError?
        NSFileCoordinator().coordinate(writingItemAt: dataURL, options: .forMerging, error: &err) { url in
            if let raw = try? Data(contentsOf: url) {
                if let onDisk = try? JSONDecoder.app.decode(AppData.self, from: raw) {
                    out.data = AppData.merged(onDisk, data)
                    // 7.8.4: removed things past their 30 days stay gone. The merge used to bring them back from the file,
                    // so the app took them out, saved, read its own save, and began again, without end.
                    if out.data.format <= AppData.currentFormat { out.data.dropRemoved(before: Store.purgeCutoff) }
                } else if !raw.isEmpty {
                    // A file this app cannot read is never written over blind — its bytes are parked in
                    // Safety copies first ("Could not read …"), so nothing another device wrote is lost.
                    try? raw.write(to: copiesURL.appendingPathComponent("Could not read " + Store.stamp() + ".json"), options: .atomic)
                }
            }
            // A file a newer version saved is never written by this older one.
            guard out.data.format <= AppData.currentFormat else { out.held = true; return }
            do { try JSONEncoder.app.encode(out.data).write(to: url, options: .atomic) } catch { out.problem = error.localizedDescription }
        }
        if let err { out.problem = err.localizedDescription }
        return out
    }

    private func finishWrite(_ out: Written, of snapshot: AppData) {
        writes += 1
        // Nothing changed meanwhile: take the merged result. Otherwise the newer state stays, and is written next.
        if data == snapshot { if data != out.data { data = out.data } } else { writeAgain = true }
        lastWriteOK = out.problem == nil && !out.held
        if lastWriteOK { base = out.data; dropHeld() }
        publishWidgetSnapshot()   // 7.7: the Jars widget
        if out.held { if data.format <= AppData.currentFormat { data = AppData.merged(data, out.data) }; refreshCloudState(); return }
        noteSave(out.problem)
        dailySafetyCopy()
        refreshCloudState()
    }

    /// Saves and waits for it, 20 seconds at most. True when the file was really written.
    @discardableResult
    func saveAndWait() async -> Bool {
        guard settled else { hold(); return false }
        saveWork?.cancel(); saveWork = nil
        saveNow()
        for _ in 0..<400 where writing { try? await Task.sleep(nanoseconds: 50_000_000) }
        return !writing && lastWriteOK
    }

    /// The app leaves the screen: what is not in the file yet is kept on this device at once, then written, with time asked
    /// from iOS to finish. If iCloud takes longer than iOS allows, it goes into the file at the next start.
    func saveBeforeLeaving() {
        guard !isTestRun, saveWork != nil || writing || !lastWriteOK else { return }
        hold()
        guard settled else { return }
        #if os(iOS)
        var task = UIBackgroundTaskIdentifier.invalid
        let end = { if task != .invalid { UIApplication.shared.endBackgroundTask(task); task = .invalid } }
        task = UIApplication.shared.beginBackgroundTask(withName: "save") { end() }
        Task { _ = await saveAndWait(); end() }
        #else
        Task { _ = await saveAndWait() }
        #endif
    }
    /// Mac, quitting: never waits for iCloud. What is not in the file yet is kept here and goes in at the next start.
    func keepBeforeQuitting() {
        guard !isTestRun, saveWork != nil || writing || !lastWriteOK else { return }
        hold()
    }

    /// A failed save is said once (toast) and stays as a red line in Settings until a save works again.
    private func noteSave(_ problem: String?) {
        if isTestRun && ProcessInfo.processInfo.arguments.contains("-saveProblem") { return }
        if problem != nil, saveProblem == nil { showToast("Could not save. Your changes are not stored yet.") }
        if saveProblem != problem { saveProblem = problem }
    }

    // MARK: Safety copies — each one is read back before it counts

    private static let dayKey: DateFormatter = {
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; f.locale = Locale(identifier: "en_US_POSIX"); return f
    }()

    private func dailySafetyCopy() {
        let url = copiesURL.appendingPathComponent("Daily " + Store.dayKey.string(from: Date()) + ".json")
        guard !FileManager.default.fileExists(atPath: url.path) else { return }
        writeCopy(to: url)
    }

    @discardableResult
    func writeCopy(named: String? = nil, to target: URL? = nil) -> Bool {
        let url = target ?? copiesURL.appendingPathComponent((named ?? "Copy") + " " + Store.stamp() + ".json")
        // An older version makes no copies of a newer file — they would lack what it does not know.
        guard !needsUpdate else { return false }
        guard let payload = try? JSONEncoder.app.encode(data) else { return false }
        try? payload.write(to: url, options: .atomic)
        // Proved: read back, decoded, and the same number of jars, recipes, bakes and lessons.
        guard let back = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder.app.decode(AppData.self, from: back),
              decoded.batches.count == data.batches.count,
              decoded.recipes.count == data.recipes.count,
              decoded.bakes.count == data.bakes.count,
              decoded.lessons.count == data.lessons.count else {
            try? FileManager.default.removeItem(at: url)
            return false
        }
        pruneCopies()
        refreshCopies()
        mirrorPhotos()
        return true
    }

    /// The pictures belong to the copies too: every picture file is copied once into "Safety copies/Photos"
    /// and never pruned there, so any copy can be restored with its pictures. Runs in the background.
    private var photoMirrorURL: URL { copiesURL.appendingPathComponent("Photos") }
    func mirrorPhotos() {
        let from = photosURL, to = photoMirrorURL
        Task.detached(priority: .utility) {
            let fm = FileManager.default
            try? fm.createDirectory(at: to, withIntermediateDirectories: true)
            let have = Set((try? fm.contentsOfDirectory(atPath: to.path)) ?? [])
            for name in (try? fm.contentsOfDirectory(atPath: from.path)) ?? [] where !have.contains(name) && !name.hasPrefix(".") {
                try? fm.copyItem(at: from.appendingPathComponent(name), to: to.appendingPathComponent(name))
            }
        }
    }

    /// One line per copy ("4 jars · 2 bakes · 2 recipes"), read once in the background — a page that reads every
    /// copy on every redraw freezes the app (Shopping 0.5).
    @Published private(set) var copySummaries: [URL: String] = [:]
    func loadCopySummaries() async {
        let todo = safetyCopies.filter { copySummaries[$0] == nil }
        guard !todo.isEmpty else { return }
        let found: [URL: String] = await Task.detached(priority: .userInitiated) {
            var out: [URL: String] = [:]
            for u in todo {
                guard let raw = try? Data(contentsOf: u), let d = try? JSONDecoder.app.decode(AppData.self, from: raw) else {
                    out[u] = "Not readable on this device yet"; continue
                }
                out[u] = "\(d.liveBatches.count) jars · \(d.liveBakes.count) bakes · \(d.liveRecipes.count) recipes"
            }
            return out
        }.value
        copySummaries.merge(found) { _, new in new }
    }

    /// "2026-11-09T13.07.08" — a moment that is safe in a file name.
    nonisolated static func stamp() -> String {
        Date().formatted(.iso8601.year().month().day().time(includingFractionalSeconds: false)).replacingOccurrences(of: ":", with: ".")
    }

    /// Daily copies: keep 30. Named copies ("Before restore"): keep all.
    private func pruneCopies() {
        let all = (try? FileManager.default.contentsOfDirectory(at: copiesURL, includingPropertiesForKeys: nil)) ?? []
        let old = all.filter { $0.lastPathComponent.hasPrefix("Daily ") }.sorted { $0.lastPathComponent > $1.lastPathComponent }.dropFirst(30)
        for u in old { try? FileManager.default.removeItem(at: u) }
    }

    func refreshCopies() {
        safetyCopies = ((try? FileManager.default.contentsOfDirectory(at: copiesURL, includingPropertiesForKeys: [.contentModificationDateKey])) ?? [])
            .filter { $0.pathExtension == "json" }
            .sorted { (mod($0) ?? .distantPast) > (mod($1) ?? .distantPast) }
    }
    func mod(_ u: URL) -> Date? { (try? u.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate }

    func peek(_ url: URL) -> AppData? {
        (try? Data(contentsOf: url)).flatMap { try? JSONDecoder.app.decode(AppData.self, from: $0) }
    }

    /// Puts everything back as it was in the copy — after keeping a copy of now.
    func restore(from url: URL) -> Bool {
        guard settled, !needsUpdate, let incoming = peek(url), incoming.format <= AppData.currentFormat else { return false }
        guard writeCopy(named: "Before restore") else { return false }   // without a copy of now nothing is restored
        data = incoming.restored(over: data)   // 7.8.5: counts as changed now
        hold()   // on this device before iCloud is asked: closing the app now does not undo the restore
        saveNow()   // merged with the file like every save: what another device added meanwhile stays
        // Pictures the copy needs but the Photos folder lost come back from the copies' picture folder.
        Store.bringBack(Store.photoFiles(in: incoming), from: photoMirrorURL, to: photosURL)
        return true
    }
    nonisolated private static func bringBack(_ names: Set<String>, from: URL, to: URL) {
        let fm = FileManager.default
        for name in names where !fm.fileExists(atPath: to.appendingPathComponent(name).path) {
            try? fm.copyItem(at: from.appendingPathComponent(name), to: to.appendingPathComponent(name))
        }
    }

    nonisolated static var purgeCutoff: Date { Calendar.current.date(byAdding: .day, value: -30, to: Date()) ?? .distantPast }
    /// Removed things leave for good after 30 days; picture files nobody refers to any more go with them.
    private func purgeRemoved() {
        guard !needsUpdate else { return }   // a newer version's file is not written, so nothing is taken out of it either
        let before = data
        var now = data
        now.dropRemoved(before: Store.purgeCutoff)
        guard now != before else { return }
        data = now
        let still = Store.photoFiles(in: data)
        for name in Store.photoFiles(in: before).subtracting(still) {
            try? FileManager.default.removeItem(at: photosURL.appendingPathComponent(name))
        }
        saveNow()
    }

    /// Every picture file the data still points at.
    static func photoFiles(in d: AppData) -> Set<String> {
        var names = Set<String>()
        for b in d.batches {
            names.formUnion(b.photos)
            for s in b.steps { names.formUnion(s.photos) }      // 6.7: pictures on Timeline lines
            for c in b.checkIns { names.formUnion(c.photos) }
        }
        for r in d.recipes {
            names.formUnion(r.photos)
            for s in r.steps { names.formUnion(s.photos) }      // 7.3: pictures on recipe steps
        }
        for k in d.bakes { names.formUnion(k.photos) }
        names.remove("")
        return names
    }

    // MARK: Records — one way in for every kind

    /// For changes that span several records. The caller sets modifiedAt on what it touches.
    func update(_ change: (inout AppData) -> Void) {
        change(&data)
        data.savedAt = Date()
        scheduleSave()
    }

    /// Saves a record: modifiedAt = now, replaced by id or appended.
    private func upsert<T: Record>(_ record: T, in path: WritableKeyPath<AppData, [T]>) {
        var r = record
        r.modifiedAt = .change(after: data[keyPath: path].first { $0.id == r.id }?.modifiedAt)
        if let i = data[keyPath: path].firstIndex(where: { $0.id == r.id }) {
            data[keyPath: path][i] = r
        } else {
            data[keyPath: path].append(r)
        }
        data.savedAt = Date()
        scheduleSave()
    }

    /// Removes a record with a tombstone, so the removal reaches the other devices too.
    private func tombstone<T: Record>(_ id: T.ID, in path: WritableKeyPath<AppData, [T]>) {
        guard let i = data[keyPath: path].firstIndex(where: { $0.id == id }) else { return }
        let now = Date()
        data[keyPath: path][i].deletedAt = now
        data[keyPath: path][i].modifiedAt = .change(after: data[keyPath: path][i].modifiedAt)
        data.savedAt = now
        scheduleSave()
    }

    private func untombstone<T: Record>(_ id: T.ID, in path: WritableKeyPath<AppData, [T]>) {
        guard let i = data[keyPath: path].firstIndex(where: { $0.id == id }) else { return }
        data[keyPath: path][i].deletedAt = nil
        data[keyPath: path][i].modifiedAt = .change(after: data[keyPath: path][i].modifiedAt)
        scheduleSave()
    }

    func save(_ b: Batch) { upsert(b, in: \.batches) }
    func save(_ r: Recipe) { upsert(r, in: \.recipes) }
    func save(_ k: Bake) { upsert(k, in: \.bakes) }
    func save(_ l: Lesson) { upsert(l, in: \.lessons) }
    func save(_ p: Preset) { upsert(p, in: \.presets) }
    func save(_ s: Serving) { upsert(s, in: \.servings) }
    func remove(serving id: String) { tombstone(id, in: \.servings) }
    func restore(serving id: String) { untombstone(id, in: \.servings) }

    func remove(batch id: String) { tombstone(id, in: \.batches) }
    func remove(recipe id: String) { tombstone(id, in: \.recipes) }
    func remove(bake id: String) { tombstone(id, in: \.bakes) }
    func remove(lesson id: String) { tombstone(id, in: \.lessons) }
    func remove(preset id: String) { tombstone(id, in: \.presets) }
    /// Takes a removal back (the Undo of a toast), while the tombstone is still there.
    func restore(batch id: String) { untombstone(id, in: \.batches) }
    func restore(recipe id: String) { untombstone(id, in: \.recipes) }
    func restore(bake id: String) { untombstone(id, in: \.bakes) }
    func restore(lesson id: String) { untombstone(id, in: \.lessons) }
    func restore(preset id: String) { untombstone(id, in: \.presets) }

    func updateSettings(_ change: (inout AppSettings) -> Void) {
        change(&data.settings)
        data.settings.modifiedAt = .change(after: data.settings.modifiedAt)
        data.savedAt = Date()
        scheduleSave()
    }

    // MARK: Photos — files in the Photos folder next to the data, so they sync with it

    /// Writes the picture as "<uuid>.jpg" in the Photos folder (shrunk to 1600 px on the long side when it can be read as
    /// a picture) and returns the file name to store in a record's `photos`. Empty = it could not be written.
    @discardableResult
    func addPhoto(_ jpeg: Data) -> String {
        let name = UUID().uuidString.lowercased() + ".jpg"
        let bytes = PhotoFile.shrink(jpeg) ?? jpeg
        guard (try? bytes.write(to: photosURL.appendingPathComponent(name), options: .atomic)) != nil else { return "" }
        return name
    }

    /// Where a picture lives. In iCloud a picture another device added may still be on the server: asking for it
    /// here starts its download, so it is there a moment later (the picture views look again by themselves).
    func photoURL(_ name: String) -> URL {
        let url = photosURL.appendingPathComponent(name)
        if inCloud, !FileManager.default.fileExists(atPath: url.path) {
            try? FileManager.default.startDownloadingUbiquitousItem(at: url)
        }
        return url
    }

    func removePhoto(_ name: String) {
        let url = photosURL.appendingPathComponent(name)
        try? FileManager.default.removeItem(at: url)
        Task { await PhotoCache.shared.forget(url) }
    }

    // MARK: The toast — one line at the bottom, with Undo

    func showToast(_ text: String, action: ToastAction? = nil, undo: (() -> Void)? = nil) {
        toastWork?.cancel()
        withAnimation { toast = Toast(text: text, action: action, undo: undo) }
        toastWork = Task { [weak self] in
            try? await Task.sleep(nanoseconds: action == nil ? 4_000_000_000 : 7_000_000_000)   // 7.6: longer with a button
            guard !Task.isCancelled else { return }
            self?.hideToast()
        }
    }
    func hideToast() { toastWork?.cancel(); withAnimation { toast = nil } }
}

/// 7.6: a second button on the message, e.g. "Add picture" after a burp.
struct ToastAction {
    let title: String
    let id: String
    let run: () -> Void
}

struct Toast: Equatable, Identifiable {
    let id = UUID()
    let text: String
    var action: ToastAction? = nil
    let undo: (() -> Void)?
    static func == (a: Toast, b: Toast) -> Bool { a.id == b.id }
}

/// Tells the store when the shared file changes — written by another device through iCloud Drive, or by
/// the Mac/iPhone next to it. Also asks iCloud to fetch new versions.
final class FileWatcher: NSObject, NSFilePresenter {
    let presentedItemURL: URL?
    let presentedItemOperationQueue = OperationQueue()
    private let changed: () -> Void
    private let query = NSMetadataQuery()

    init(url: URL, changed: @escaping () -> Void) {
        presentedItemURL = url
        self.changed = changed
        super.init()
        presentedItemOperationQueue.maxConcurrentOperationCount = 1
        NSFileCoordinator.addFilePresenter(self)
        if url.path.contains("Mobile Documents") {
            query.searchScopes = [NSMetadataQueryUbiquitousDocumentsScope]
            query.predicate = NSPredicate(format: "%K == %@", NSMetadataItemFSNameKey, url.lastPathComponent)
            NotificationCenter.default.addObserver(self, selector: #selector(queryUpdated), name: .NSMetadataQueryDidUpdate, object: query)
            NotificationCenter.default.addObserver(self, selector: #selector(queryUpdated), name: .NSMetadataQueryDidFinishGathering, object: query)
            DispatchQueue.main.async { self.query.start() }
        }
    }

    deinit {
        NSFileCoordinator.removeFilePresenter(self)
        query.stop()
    }

    func presentedItemDidChange() { changed() }

    /// iCloud's list changed (another device wrote, or a download finished): fetch the new version, then reload.
    /// The reload runs again a moment later, when the download has had time to land.
    @objc private func queryUpdated() {
        if let url = presentedItemURL { try? FileManager.default.startDownloadingUbiquitousItem(at: url) }
        changed()
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in self?.changed() }
    }
}

// MARK: - Settings of this device only (never synced)

enum AppearanceChoice: String, Codable, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var title: String { switch self { case .system: "Same as the device"; case .light: "Day"; case .dark: "Night" } }
    var scheme: ColorScheme? { switch self { case .system: nil; case .light: .light; case .dark: .dark } }
}

/// What a jar's Timeline shows: the things you did, or the taste checks.
enum TimelineKind: String, Codable, CaseIterable, Identifiable {
    case did, taste
    var id: String { rawValue }
}

struct DeviceSettings: Codable, Equatable {
    var appearance: AppearanceChoice
    /// The burp alarm rings on this device. On by default on the iPhone (it is in the pocket), off on iPad and Mac.
    var burpAlarmHere: Bool
    /// The taste-test reminder rings on this device. Same defaults.
    var tasteAlarmHere: Bool
    var timelineKind: TimelineKind
    /// 7.3: keep the screen on while a jar page is open on the jar's first day. nil = on (older saved settings lack it).
    var keepScreenOn: Bool?

    static var onPhone: Bool {
        #if os(iOS)
        UIDevice.current.userInterfaceIdiom == .phone
        #else
        false
        #endif
    }
    static var standard: DeviceSettings {
        DeviceSettings(appearance: .system, burpAlarmHere: onPhone, tasteAlarmHere: onPhone, timelineKind: .did)
    }
    private static let key = "deviceSettings"
    static func load(from defaults: UserDefaults = .standard) -> DeviceSettings {
        guard let raw = defaults.data(forKey: key), let s = try? JSONDecoder().decode(DeviceSettings.self, from: raw) else { return .standard }
        return s
    }
    func save(to defaults: UserDefaults = .standard) {
        if let raw = try? JSONEncoder().encode(self) { defaults.set(raw, forKey: DeviceSettings.key) }
    }
}
