import SwiftUI

/// 7.0: "Live ferments this week" on the Jars list — seven day dots, Monday first, and "I had some".
/// Indigo means live ferments eaten, and nothing else.
struct LiveFermentsCard: View {
    @EnvironmentObject var store: Store
    @State private var adding = PictureArgs.has("sheetServing")

    var body: some View {
        let w = Logic.week(store.data.liveServings)
        VStack(alignment: .leading, spacing: Theme.gap) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("Live ferments this week").font(.headline).foregroundStyle(Theme.live).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
            }
            HStack(alignment: .center, spacing: 12) {
                WeekDots(days: w.days)
                VStack(alignment: .leading, spacing: 1) {
                    Text("\(w.daysWith) of 7 days").font(.subheadline.weight(.bold)).foregroundStyle(Theme.live)
                        .accessibilityIdentifier("live-days")
                    Text("\(w.kinds.count) \(w.kinds.count == 1 ? "kind" : "kinds")").font(.caption).foregroundStyle(Theme.muted)
                        .accessibilityIdentifier("live-kinds")
                }
                Spacer(minLength: 0)
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Theme.gap) { motto; Spacer(minLength: 0); button }
                VStack(alignment: .leading, spacing: Theme.gap) { motto; button }
            }
        }
        .card()
        .sheet(isPresented: $adding) { ServingSheet() }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("live-card")
    }

    private var motto: some View {
        Text("A little, every day, of many kinds.").font(.caption).foregroundStyle(Theme.muted)
    }

    private var button: some View {
        Button("I had some") { adding = true }
            .buttonStyle(QuietButtonStyle(color: Theme.live))
            .accessibilityIdentifier("live-add")
    }
}

/// Seven small dots, Monday to Sunday, with the first letter of each day under it.
/// Filled = something live eaten that day; an empty ring = not; today has a thicker ring.
struct WeekDots: View {
    let days: [Bool]
    var now = Date()
    private static let letters = ["M", "T", "W", "T", "F", "S", "S"]
    var body: some View {
        let today = (Calendar.current.component(.weekday, from: now) + 5) % 7
        HStack(spacing: 5) {
            ForEach(0..<7, id: \.self) { i in
                VStack(spacing: 2) {
                    ZStack {
                        if days.indices.contains(i), days[i] {
                            Circle().fill(Theme.live)
                        } else {
                            Circle().stroke(Theme.live.opacity(i == today ? 0.9 : 0.35), lineWidth: i == today ? 2.2 : 1.4)
                        }
                    }
                    .frame(width: 14, height: 14)
                    Text(Self.letters[i]).font(.caption2.weight(i == today ? .bold : .regular))
                        .foregroundStyle(i == today ? Theme.live : Theme.muted)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("This week: \(days.filter { $0 }.count) of 7 days with a live ferment")
        .accessibilityIdentifier("live-dots")
    }
}

/// "I had some": pick what you ate (one of your jars or a common live food, or type it), when, and Save.
/// Under it, this week's servings with Remove.
struct ServingSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var pick: [String] = PictureArgs.has("sheetServing") ? ["Kefir"] : []
    @State private var other = ""
    @State private var finding = false
    @State private var when = Date()

    private var food: String {
        let o = other.trimmingCharacters(in: .whitespacesAndNewlines)
        return o.isEmpty ? (pick.last ?? "") : o
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ChipPicker(options: Logic.servingChoices(store.data.liveBatches), selection: Binding(
                        get: { pick }, set: { new in pick = Array(new.suffix(1)); if !pick.isEmpty { other = "" } }),
                               area: .jars, id: "serving-food", color: Theme.live)
                    let choices = Logic.servingChoices(store.data.liveBatches)
                    if choices.count > AppPicks.many {
                        SearchPickButton(items: AppPicks.words(choices), chosen: Set(pick), label: "Find a food",
                                         tint: Theme.live, key: "serving-find", isOpen: $finding,
                                         add: { other = $0; pick = [] }) { pick = [$0]; other = "" }
                    }
                    NamedField(nil, text: $other, example: Text("Something else, e.g. Kvass")).accessibilityIdentifier("serving-other")
                    DatePicker("When", selection: $when).accessibilityIdentifier("serving-when")
                } header: { SectionHeading("What did you have?", area: .jars) }
                footer: { Text("Your jars that are fermenting or in the fridge come first. Pick one.").font(.caption) }
                let week = Logic.servingsThisWeek(store.data.liveServings)
                if !week.isEmpty {
                    Section {
                        ForEach(week) { s in
                            HStack(spacing: Theme.gap) {
                                Circle().fill(Theme.live).frame(width: 8, height: 8).accessibilityHidden(true)
                                Text(s.food).font(.subheadline.weight(.semibold))
                                Text("\(Human.day(s.date)) \(s.time)").font(.caption).foregroundStyle(Theme.muted)
                                Spacer(minLength: 0)
                                Button("Remove") { remove(s) }
                                    .font(.subheadline).foregroundStyle(Theme.problem).buttonStyle(.plain)
                                    .accessibilityIdentifier("serving-remove-\(s.id)")
                            }
                        }
                    } header: { SectionHeading("This week", area: .jars) }
                }
            }
            .formStyle(.grouped)
            .tint(Theme.live)
            .navigationTitle("I had some")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .cancelSave(area: .jars, canSave: !food.isEmpty, onCancel: { if !finding { dismiss() } }, onSave: { if !finding { save() } })
        }
        #if os(macOS)
        .frame(minWidth: 460, minHeight: 480)
        #endif
        .accessibilityIdentifier("serving-sheet")
    }

    private func save() {
        let f = food
        guard !f.isEmpty else { return }
        let jar = store.data.liveBatches.first { $0.title.caseInsensitiveCompare(f) == .orderedSame && Logic.batchStatus($0) != .done }
        store.save(Logic.serving(food: f, batchID: jar?.id ?? "", at: when, loggedBy: store.data.settings.activePerson))
        dismiss()
    }

    private func remove(_ s: Serving) {
        let id = s.id
        store.remove(serving: id)
        store.showToast("“\(s.food)” removed", undo: { store.restore(serving: id) })
    }
}

/// On a jar's page (fermenting or in the fridge): log a serving of this jar in one tap.
struct JarServingButton: View {
    @EnvironmentObject var store: Store
    let batch: Batch
    var body: some View {
        Button("I had some of this jar") {
            let s = Logic.serving(food: batch.title, batchID: batch.id, at: Date(), loggedBy: store.data.settings.activePerson)
            store.save(s)
            store.showToast("Logged: \(batch.title) at \(s.time)", undo: { store.remove(serving: s.id) })
        }
        .buttonStyle(QuietButtonStyle(color: Theme.live))
        .accessibilityIdentifier("jar-had-some")
    }
}
