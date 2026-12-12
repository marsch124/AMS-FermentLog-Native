import SwiftUI
import PhotosUI

/// 7.3 — logging while you make a jar: rules.
extension Logic {
    /// One-tap steps for the Step sheet, in the order you make a ferment.
    static let QUICK_STEPS = ["Weighed", "Cut", "Salted", "Massaged", "Rested", "Rinsed", "Made the paste", "Mixed",
                              "Packed the jar", "Weighed down", "Topped up brine", "Closed the lid"]

    /// His own last steps from every jar (newest first, no burps, none of the built-in ones, each once), at most `limit`.
    static func recentOwnSteps(_ batches: [Batch], limit: Int = 3) -> [String] {
        let all = batches.filter { !$0.isRemoved }.flatMap { b in b.steps.filter { $0.kind != "burp" } }
            .sorted { ($0.date, $0.time) > ($1.date, $1.time) }
        var out: [String] = []
        for s in all {
            let t = s.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !t.isEmpty, t.count <= 40, !t.contains("\n"), !allBuiltInSteps.contains(t), !out.contains(t) else { continue }
            out.append(t)
            if out.count == limit { break }
        }
        return out
    }

    /// A picture taken in the middle of a step: it joins the newest "What I did" line — a burp too (7.6) — when that
    /// was written within the last 10 minutes on the same day, else it becomes a picture-only line of its own.
    static func addingPicture(to b: Batch, photos: [String], at now: Date) -> Batch {
        guard !photos.isEmpty else { return b }
        var n = b
        let day = isoDay(now)
        if let i = n.steps.indices.last,
           n.steps[i].date == day, let when = date(fromDay: day, time: n.steps[i].time), !n.steps[i].time.isEmpty,
           now.timeIntervalSince(when) >= 0, now.timeIntervalSince(when) <= 600 {
            n.steps[i].photos += photos
        } else {
            n.steps.append(Step(date: day, time: clock(now), text: "", photos: photos))
        }
        n.modifiedAt = Date()
        return n
    }

    /// The screen stays on while this jar's page is open: on its first day (you are making it), when the switch is on.
    static func keepsScreenOn(_ b: Batch, switchOn: Bool, now: Date = Date()) -> Bool {
        switchOn && batchStatus(b) != .done && b.startDate == isoDay(now)
    }
}

/// The bar at the bottom of a jar's page: Picture · Step · Taste · Burped — big, one tap each, for wet hands.
struct JarLogBar: View {
    @EnvironmentObject var store: Store
    let batch: Batch
    @State private var sheet: TimelineKind?
    @State private var picked: [PhotosPickerItem] = []
    @State private var showLibrary = false
    @State private var showCamera = false
    /// 7.6: the pictures just added, waiting for "A few words?".
    @State private var wordsFor: PhotoWords?

    @State private var pressed = 0

    /// 7.7 "Burp shutter": Burped is a round button in the middle with a ring and today's count;
    /// Picture, Step and Taste beside it as a sign with its word, and More for the rest.
    var body: some View {
        HStack(alignment: .bottom, spacing: 0) {
            side("Picture", .camera, color: Theme.ink, id: "jar-log-picture") { openPicture() }
            side("Step", .stepTick, color: Area.jars.color, id: "jar-log-step") { sheet = .did }
            shutter
            side("Taste", .spoon, color: Theme.ok, id: "jar-log-taste") { sheet = .taste }
            more
        }
        .padding(.horizontal, 8).padding(.top, 6).padding(.bottom, 6)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).stroke(Area.jars.color.opacity(0.18), lineWidth: 0.5))
        .padding(.horizontal, Theme.gap).padding(.top, 18).padding(.bottom, 4)
        .photosPicker(isPresented: $showLibrary, selection: $picked, maxSelectionCount: 6, matching: .images)
        .sheet(item: $sheet) { k in JarLogSheet(batch: batch, kind: k) }
        .onChange(of: picked) { _, items in
            guard !items.isEmpty else { return }
            Task {
                var names: [String] = []
                for item in items { if let d = try? await item.loadTransferable(type: Data.self) { names.append(store.addPhoto(d)) } }
                picked = []
                addPictures(names.filter { !$0.isEmpty })
            }
        }
        #if os(iOS)
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker { data in addPictures([store.addPhoto(data)].filter { !$0.isEmpty }) }.ignoresSafeArea()
        }
        #endif
        .sheet(item: $wordsFor) { w in PhotoWordsSheet(batchID: batch.id, names: w.names) }
        .onReceive(NotificationCenter.default.publisher(for: .openJarCamera)) { n in openCameraIfMine(n.object as? String) }
        .onAppear { openCameraIfMine(Alarms.cameraForJar) }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("jar-log-bar")
    }

    /// 7.6: "Burped + picture" on the burp alarm opens this jar's page and then the camera.
    private func openCameraIfMine(_ id: String?) {
        guard let id, id == batch.id else { return }
        Alarms.cameraForJar = nil
        openPicture()
    }

    /// The camera where there is one, else the photo library sheet.
    private func openPicture() {
        #if os(iOS)
        if UIImagePickerController.isSourceTypeAvailable(.camera) { showCamera = true; return }
        #endif
        showLibrary = true
    }

    /// A side button: its sign over its word, in its own colour.
    private func side(_ title: String, _ mark: MarkKind, color: Color, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Mark(mark).frame(width: 25, height: 25)
                Text(title).font(.caption.weight(.semibold))
            }
            .foregroundStyle(color)
            .frame(maxWidth: .infinity, minHeight: 46)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }

    /// Burped: a full-colour round button inside a ring, raised above the bar, with "2 today".
    private var shutter: some View {
        let today = store.data.batch(batch.id).map { Logic.burpsToday($0, now: Date()) } ?? 0
        return Button { burped(); pressed += 1 } label: {
            ZStack {
                Circle().fill(Theme.bg).frame(width: 70, height: 70)
                Circle().stroke(Area.jars.color.opacity(0.4), lineWidth: 3).frame(width: 66, height: 66)
                Circle().fill(Area.jars.color).frame(width: 56, height: 56)
                VStack(spacing: 0) {
                    Mark(.bubbles).frame(width: 22, height: 22)
                    Text("Burped").font(.caption2.weight(.bold))
                }
                .foregroundStyle(.white)
            }
            .overlay(alignment: .topTrailing) {
                if today > 0 {
                    Text("\(today) today").font(.caption2.weight(.bold)).foregroundStyle(Theme.bg)
                        .padding(.horizontal, 6).padding(.vertical, 1)
                        .background(Theme.ink, in: Capsule())
                        .offset(x: 10, y: -2)
                        .accessibilityIdentifier("jar-log-burped-today")
                }
            }
            .contentShape(Circle())
        }
        .buttonStyle(ShutterStyle())
        .sensoryFeedback(.impact(weight: .medium), trigger: pressed)
        .offset(y: -14)
        .padding(.bottom, -14)
        .frame(width: 78)
        .accessibilityLabel(today > 0 ? "Burped, \(today) today" : "Burped")
        .accessibilityIdentifier("jar-log-burped")
    }

    /// More: a picture from Photos, and Move to the fridge while the jar ferments.
    private var more: some View {
        Menu {
            Button { showLibrary = true } label: { Label("Picture from Photos", systemImage: "photo.on.rectangle") }
                .accessibilityIdentifier("jar-log-more-photos")
            if let b = store.data.batch(batch.id), Logic.batchStatus(b) == .fermenting {
                Button { var n = b; n.movedToFridgeDate = Logic.isoDay(Date()); store.save(n); Alarms.reschedule(store: store) } label: {
                    Label("Move to the fridge", systemImage: "refrigerator")
                }
                .accessibilityIdentifier("jar-log-more-fridge")
            }
        } label: {
            VStack(spacing: 2) {
                Mark(.dots).frame(width: 25, height: 25)
                Text("More").font(.caption.weight(.semibold))
            }
            .foregroundStyle(Theme.muted)
            .frame(maxWidth: .infinity, minHeight: 46)
            .contentShape(Rectangle())
        }
        .menuStyle(.button).buttonStyle(.plain)
        .accessibilityIdentifier("jar-log-more")
    }

    private func addPictures(_ names: [String]) {
        guard !names.isEmpty, let b = store.data.batch(batch.id) else { return }
        let old = b
        let now = Date()
        store.save(Logic.addingPicture(to: b, photos: names, at: now))
        store.showToast("Picture added \(Logic.clock(now))", undo: { store.save(old) })
        wordsFor = PhotoWords(names: names)   // 7.6: "A few words?" at once
    }

    private func burped() {
        guard let b = store.data.batch(batch.id) else { return }
        let old = b
        var n = b
        let now = Date()
        Logic.burped(&n, at: now)
        store.save(n)
        if let sound = BurpSounds.next() { BurpPlayer.play(sound) }
        Alarms.reschedule(store: store)
        store.showToast("Burp logged \(Logic.clock(now))",
                        action: ToastAction(title: "Add picture", id: "toast-add-picture") { openPicture() },   // 7.6
                        undo: { store.save(old); Alarms.reschedule(store: store) })
    }
}

/// The Step or Taste sheet of the Log bar. A step button logs at once and closes; own words + pictures need Save.
struct JarLogSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    let batch: Batch
    let kind: TimelineKind
    @State private var text = ""
    @State private var photos: [String] = []
    @State private var ph: Double?
    @State private var tasteWords: Set<String> = []
    @State private var stepKind: Logic.FermentKind?
    @FocusState private var typing: Bool

    private var canSave: Bool { !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !photos.isEmpty || !tasteWords.isEmpty || (kind == .taste && ph != nil) }

    /// 7.4: the kind chosen in this sheet, remembered per jar on this device; else guessed from the jar.
    private var kindNow: Logic.FermentKind {
        stepKind ?? UserDefaults.standard.string(forKey: "stepKind-\(batch.id)").flatMap(Logic.FermentKind.init(rawValue:)) ?? Logic.guessKind(batch)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.gap) {
                    if kind == .did {
                        FlowLayout(spacing: 6) {   // 7.4: the steps that fit this jar — pick the kind, the steps follow
                            ForEach(Logic.FermentKind.allCases) { k in
                                ChoiceChip(title: k.title, on: k == kindNow, area: .jars) {
                                    stepKind = k
                                    UserDefaults.standard.set(k.rawValue, forKey: "stepKind-\(batch.id)")
                                }
                                .accessibilityIdentifier("jar-log-kind-\(k.rawValue)")
                            }
                        }
                        Text("Tap what you just did — it is logged at once.").font(.subheadline).foregroundStyle(Theme.muted)
                        FlowLayout(spacing: Theme.tight) {
                            ForEach(Logic.steps(for: kindNow) + Logic.recentOwnSteps(store.data.batches), id: \.self) { s in
                                Button(s) { log(s, photos: []) }
                                    .buttonStyle(QuietButtonStyle(area: .jars))
                                    .accessibilityIdentifier("jar-log-quick-\(s)")
                            }
                        }
                        Text("Or in your own words").font(.subheadline.weight(.semibold)).foregroundStyle(Area.jars.color).padding(.top, Theme.tight)
                    } else {
                        Text("Tap how it is — then Save.").font(.subheadline).foregroundStyle(Theme.muted)
                        FlowLayout(spacing: Theme.tight) {   // 7.4: one-tap taste words
                            ForEach(Logic.TASTE_WORDS, id: \.self) { w in
                                ChoiceChip(title: w, on: tasteWords.contains(w), area: .jars) {
                                    if tasteWords.contains(w) { tasteWords.remove(w) } else { tasteWords.insert(w) }
                                }
                                .accessibilityIdentifier("jar-log-taste-\(w)")
                            }
                        }
                    }
                    TextField(kind == .did ? "What did you do? The keyboard's microphone works too." : "Your own words (optional)",
                              text: $text, axis: .vertical)
                        .lineLimit(2...6).fieldBox().focused($typing)
                        .accessibilityIdentifier("jar-log-text")
                    if kind == .taste {
                        HStack(spacing: 6) {
                            JarNumberField(title: "pH", value: $ph, id: "jar-log-ph")
                            Text("optional").font(.caption).foregroundStyle(Theme.muted)
                        }
                    }
                    PhotoStrip(names: $photos, editable: true, area: .jars)
                }
                .padding()
            }
            .background(Theme.bg)
            .navigationTitle(kind == .did ? "Step" : "Taste test")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction).accessibilityIdentifier("jar-log-cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { log(kind == .taste ? Logic.tasteLine(words: tasteWords, own: text) : text, photos: photos) }
                        .buttonStyle(.borderedProminent).tint(Area.jars.color)
                        .disabled(!canSave).accessibilityIdentifier("jar-log-save")
                }
            }
        }
        .presentationDetents([.medium, .large])
        #if os(macOS)
        .frame(minWidth: 520, minHeight: 420)
        #endif
    }

    private func log(_ words: String, photos: [String]) {
        guard let b = store.data.batch(batch.id) else { dismiss(); return }
        let now = Date()
        guard let n = Logic.addingLine(to: b, kind: kind, text: words, photos: photos, date: Logic.isoDay(now), time: Logic.clock(now), ph: kind == .taste ? ph : nil) else { return }
        store.save(n)
        Alarms.reschedule(store: store)
        store.showToast("\(kind == .did ? "Step" : "Taste test") logged \(Logic.clock(now))", undo: { store.save(b); Alarms.reschedule(store: store) })
        dismiss()
    }
}

/// 7.7: the shutter gives a little when pressed.
struct ShutterStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.scaleEffect(configuration.isPressed ? 0.92 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

/// 7.6: the pictures just added from the Log bar, for "A few words?".
struct PhotoWords: Identifiable { let id = UUID(); let names: [String] }

extension Logic {
    /// 7.6: writes the words for pictures just added, on whichever line now holds them; empty words change nothing.
    static func settingPhotoWords(_ b: Batch, words: [String: String]) -> Batch {
        var n = b
        for (name, w) in words {
            let t = w.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !t.isEmpty else { continue }
            if let i = n.steps.firstIndex(where: { $0.photos.contains(name) }) { n.steps[i].photoNotes[name] = t }
            else if let i = n.checkIns.firstIndex(where: { $0.photos.contains(name) }) { n.checkIns[i].photoNotes[name] = t }
        }
        if n != b { n.modifiedAt = Date() }
        return n
    }
}

/// 7.6: right after a picture from the Log bar — the picture and a field for its words. Skip leaves it without words.
struct PhotoWordsSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    let batchID: String
    let names: [String]
    @State private var words: [String: String] = [:]
    @FocusState private var focus: Int?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.gap) {
                    Text("What do you see? The words show beside the picture on the Timeline.")
                        .font(.subheadline).foregroundStyle(Theme.muted)
                    ForEach(Array(names.enumerated()), id: \.element) { i, name in
                        HStack(alignment: .top, spacing: 10) {
                            PhotoImage(url: store.photoURL(name))
                                .frame(width: 76, height: 76)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            TextField("Bubbles, colour, smell…", text: Binding(get: { words[name] ?? "" }, set: { words[name] = $0 }), axis: .vertical)
                                .lineLimit(2...5).fieldBox()
                                .focused($focus, equals: i)
                                .accessibilityIdentifier("photo-words-\(i)")
                        }
                    }
                }
                .padding()
            }
            .background(Theme.bg)
            .navigationTitle("A few words?")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Skip") { dismiss() }.keyboardShortcut(.cancelAction).accessibilityIdentifier("photo-words-skip")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .buttonStyle(.borderedProminent).tint(Area.jars.color)
                        .accessibilityIdentifier("photo-words-save")
                }
            }
            .onAppear { focus = 0 }
        }
        .presentationDetents([.medium, .large])
        #if os(macOS)
        .frame(minWidth: 460, minHeight: 320)
        #endif
    }

    private func save() {
        if let b = store.data.batch(batchID) {
            let n = Logic.settingPhotoWords(b, words: words)
            if n != b { store.save(n) }
        }
        dismiss()
    }
}
