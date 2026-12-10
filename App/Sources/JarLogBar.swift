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

    /// A picture taken in the middle of a step: it joins the newest "What I did" line when that was written
    /// within the last 10 minutes on the same day, else it becomes a picture-only line of its own.
    static func addingPicture(to b: Batch, photos: [String], at now: Date) -> Batch {
        guard !photos.isEmpty else { return b }
        var n = b
        let day = isoDay(now)
        if let i = n.steps.indices.last(where: { n.steps[$0].kind != "burp" }),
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
    @State private var showCamera = false

    var body: some View {
        HStack(spacing: Theme.tight) {
            picture
            button("Step", id: "jar-log-step") { sheet = .did }
            button("Taste", id: "jar-log-taste") { sheet = .taste }
            button("Burped", id: "jar-log-burped") { burped() }
        }
        .padding(.horizontal, Theme.gap).padding(.vertical, Theme.tight)
        .background(.bar)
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
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("jar-log-bar")
    }

    @ViewBuilder private var picture: some View {
        #if os(iOS)
        if UIImagePickerController.isSourceTypeAvailable(.camera) {
            button("Picture", id: "jar-log-picture") { showCamera = true }
        } else { pickerButton }
        #else
        pickerButton
        #endif
    }

    private var pickerButton: some View {
        PhotosPicker(selection: $picked, maxSelectionCount: 6, matching: .images) { label("Picture") }
            .buttonStyle(.plain)
            .accessibilityIdentifier("jar-log-picture")
    }

    private func button(_ title: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { label(title) }.buttonStyle(.plain).accessibilityIdentifier(id)
    }

    private func label(_ title: String) -> some View {
        Text(title).font(.headline).foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 46)
            .background(Area.jars.color, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .contentShape(Rectangle())
    }

    private func addPictures(_ names: [String]) {
        guard !names.isEmpty, let b = store.data.batch(batch.id) else { return }
        let old = b
        let now = Date()
        store.save(Logic.addingPicture(to: b, photos: names, at: now))
        store.showToast("Picture added \(Logic.clock(now))", undo: { store.save(old) })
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
        store.showToast("Burp logged \(Logic.clock(now))", undo: { store.save(old); Alarms.reschedule(store: store) })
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
