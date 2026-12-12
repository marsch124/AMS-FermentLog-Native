import SwiftUI

/// The jar's diary: lines, and a form to add a "Did" step or a taste test.
struct JarTimelineBlock: View {
    @EnvironmentObject var store: Store
    let batch: Batch
    @State private var when = Date()
    /// 7.3: true once he picks a time himself; otherwise a line gets the moment Add is pressed.
    @State private var whenPicked = false
    @State private var text = ""
    @State private var editing: TimelineEntry?
    @State private var voiceText = ""
    @State private var voiceStatus = ""
    @State private var voiceBusy = false
    /// Pictures picked or taken for the line being written (already in the Photos folder), until Add (6.7).
    @State private var pending: [String] = []
    /// The photo story opened large at this picture (6.7).
    @State private var viewing: Int?
    /// 7.0: the acid reading for a taste test (optional).
    @State private var ph: Double?

    private var kind: TimelineKind { store.device.timelineKind }
    private var canAdd: Bool { !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !pending.isEmpty || (kind == .taste && ph != nil) }

    var body: some View {
        let entries = Logic.timelineEntries(batch)
        let story = Logic.photoStory(batch)
        let hasPictures = !story.isEmpty
        Block(title: "Timeline", area: .jars, note: entries.isEmpty ? nil : "\(entries.count) \(entries.count == 1 ? "line" : "lines") \u{00b7} tap the words to change a line\(hasPictures ? ", a picture to see it large" : "")") {
            if entries.isEmpty {
                Text("Nothing logged yet.").font(.subheadline).foregroundStyle(Theme.muted)
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Logic.newestFirst(Logic.timelineDays(entries, start: batch.startDate))) { day in   // 7.6: today on top
                        dayBand(day)
                        VStack(alignment: .leading, spacing: 12) {
                            ForEach(day.lines) { l in line(l, story: story) }
                        }
                        .padding(.vertical, 10)
                        .background(alignment: .topLeading) {   // the timeline line, down the strip under the day number
                            Rectangle().fill(batch.color.opacity(0.3)).frame(width: 2)
                                .padding(.leading, Self.rail / 2 - 1)
                        }
                    }
                }
                .padding(.horizontal, -12)   // the day bands reach the card's edges
            }
            #if os(macOS)   // 7.4: iPhone and iPad add lines with the Log bar only
            Divider()
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) { kindSwitch; whenPicker; Spacer(minLength: 0) }
                VStack(alignment: .leading, spacing: Theme.gap) { kindSwitch; whenPicker }
            }
            TextField(kind == .did ? "What did you do? One step per line…" : "How does it taste, smell and look?",
                      text: $text, axis: .vertical).lineLimit(1...8)
                .fieldBox()
                .accessibilityIdentifier("jar-timeline-text")
            if kind == .taste {
                HStack(spacing: 6) {
                    JarNumberField(title: "pH", value: $ph, id: "jar-timeline-ph")
                    Text("optional, from a pH strip or meter").font(.caption).foregroundStyle(Theme.muted)
                }
            }
            PhotoStrip(names: $pending, editable: true, area: .jars, accessory: AnyView(addButton))
            Text(kind == .did
                 ? "One step per line — list numbers are removed. Pictures go with the last line; a picture alone is fine too."
                 : "A taste test also moves the next taste-test reminder. A picture alone is fine too.")
                .font(.caption).foregroundStyle(Theme.muted)
            if kind == .taste && AI.hasKey { voice }
            #endif
        }
        .sheet(item: $editing) { e in JarLineEditor(batch: batch, entry: e) }
        .photoViewer(story.map { store.photoURL($0.name) }, start: $viewing, captions: story.map(\.caption))
        .onAppear {   // pictures
            if PictureArgs.has("sheetLine"), editing == nil { editing = Logic.timelineEntries(batch).first }
            if PictureArgs.has("sheetPhotoLine"), editing == nil { editing = Logic.timelineEntries(batch).first { !$0.photos.isEmpty } }
            if PictureArgs.has("openStory"), viewing == nil, !Logic.photoStory(batch).isEmpty { viewing = 1 }
        }
    }

    private var addButton: some View {
        Button("Add") { add() }
            .buttonStyle(PrimaryButtonStyle(area: .jars))
            .disabled(!canAdd)
            .accessibilityIdentifier("jar-timeline-add")
    }

    private var kindSwitch: some View {
        Segments(selection: Binding(get: { store.device.timelineKind }, set: { store.device.timelineKind = $0 }),
                 options: [(TimelineKind.did, "What I did"), (TimelineKind.taste, "Taste test")], area: .jars, id: "jar-timeline-kind")
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("jar-timeline-kind")
    }

    private var whenPicker: some View {
        HStack(spacing: 6) {
            Text("When").font(.subheadline).foregroundStyle(Theme.muted)
            DatePicker("When", selection: Binding(get: { whenPicked ? when : Date() }, set: { when = $0; whenPicked = true })).labelsHidden().fixedSize()
                .accessibilityIdentifier("jar-timeline-when")
        }
    }

    /// 7.5: the strip at the left that holds the day number and, under it, the timeline line with one dot per line.
    private static let rail: CGFloat = 44

    /// 7.5: one day's band across the whole card: the big day number, the full weekday, the date and what happened that day.
    private func dayBand(_ day: TimelineDay) -> some View {
        let summary = Logic.daySummary(day.lines)
        let date = day.date.isEmpty ? "No day" : Human.dayMonth(day.date)
        let weekday = Human.weekday(day.date)
        return HStack(alignment: .center, spacing: 0) {
            VStack(spacing: -2) {
                Text(day.day.map(String.init) ?? "\u{2013}").font(.title2.weight(.bold)).monospacedDigit()
                Text("DAY").font(.caption2.weight(.bold)).kerning(0.5)
            }
            .foregroundStyle(batch.color)
            .frame(width: Self.rail)
            VStack(alignment: .leading, spacing: 0) {
                Text(weekday.isEmpty ? date : weekday).font(.headline).foregroundStyle(Theme.ink)
                Text([weekday.isEmpty ? "" : date, summary].filter { !$0.isEmpty }.joined(separator: " \u{00b7} "))
                    .font(.caption).foregroundStyle(Theme.muted)
                if let n = day.day {   // 7.6: what happens in the jar that day
                    Text(Logic.whatHappens(day: n, kind: batch.fermentKind))
                        .font(.caption).italic().foregroundStyle(batch.color)
                        .accessibilityIdentifier("jar-timeline-happens-\(n)")
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 6)
        
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(batch.color.opacity(0.13))
        .overlay(alignment: .top) { Rectangle().fill(batch.color.opacity(0.35)).frame(height: 0.5) }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("jar-timeline-day-\(day.date)")
    }

    /// One line: its dot on the timeline, its words as a heading with the time, and under them each picture
    /// with its own words to the right (7.5). Tap the words to change the line; tap a picture to see it large.
    private func line(_ l: TimelineLine, story: [StoryPhoto]) -> some View {
        let e = l.entry
        return HStack(alignment: .top, spacing: 0) {
            Text(" ").font(.subheadline).frame(width: Self.rail).overlay { dot(e.kind) }
            VStack(alignment: .leading, spacing: 8) {
                Button { editing = e } label: { heading(e) }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("jar-timeline-line-\(e.id)")
                ForEach(Array(e.photos.enumerated()), id: \.offset) { i, name in
                    photoRow(e, i: i, name: name, story: story)
                }
            }
            .padding(.trailing, 12)
        }
        .padding(.horizontal, 12)
    }

    private func heading(_ e: TimelineEntry) -> some View {
        Group {
            if e.kind == .taste {
                Text("Taste  ").foregroundColor(Theme.ok)
                    + Text(e.ph.map { Logic.phText($0) + (e.text.isEmpty ? "" : " \u{00b7} ") } ?? "").foregroundColor(e.ph.map { Logic.isAcidSafe($0) ? Theme.ok : Theme.caution } ?? Theme.ink)
                    + Text(e.text).foregroundColor(Theme.ink)
                    + time(e)
            } else {
                Text(e.text.isEmpty ? "Picture" : e.text).foregroundColor(e.text.isEmpty ? Theme.muted : Theme.ink) + time(e)
            }
        }
        .font(.subheadline.weight(.semibold))
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func time(_ e: TimelineEntry) -> Text {
        e.time.isEmpty ? Text("") : Text("   \(e.time)").font(.caption.weight(.regular)).monospacedDigit().foregroundColor(Theme.muted)
    }

    /// One picture of a line, 76 points, with its own words to the right — or grey "Add a few words" that opens the line to write them.
    private func photoRow(_ e: TimelineEntry, i: Int, name: String, story: [StoryPhoto]) -> some View {
        let note = Logic.photoNote(e, name)
        return HStack(alignment: .top, spacing: 10) {
            Button { viewing = story.firstIndex { $0.entryID == e.id && $0.name == name } } label: {
                PhotoImage(url: store.photoURL(name))
                    .frame(width: 76, height: 76)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Picture \(i + 1) of this line — see it large")
            .accessibilityIdentifier("jar-timeline-photo-\(e.id)-\(i)")
            Button { editing = e } label: {
                Text(note.isEmpty ? "Add a few words" : note)
                    .font(note.isEmpty ? .caption : .subheadline)
                    .foregroundStyle(note.isEmpty ? Theme.muted : Theme.ink)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("jar-timeline-note-\(e.id)-\(i)")
        }
    }

    private func dot(_ kind: TimelineEntry.Kind) -> some View {
        ZStack {
            Circle().fill(Theme.surface).frame(width: 13, height: 13)
            if kind == .taste {
                Circle().stroke(Theme.ok, lineWidth: 2.5).frame(width: 10, height: 10)
            } else {
                Circle().fill(batch.color).frame(width: 10, height: 10)
            }
        }
        .accessibilityHidden(true)
    }

    private var voice: some View {
        VStack(alignment: .leading, spacing: Theme.tight) {
            TextField("…or say it: “day 4, tangy and still crunchy”", text: $voiceText, axis: .vertical).lineLimit(2...4)
                .fieldBox().accessibilityIdentifier("jar-timeline-voice-text")
            Button(voiceBusy ? "Adding…" : "Add by voice") { addByVoice() }
                .buttonStyle(QuietButtonStyle(area: .jars))
                .disabled(voiceBusy || voiceText.trimmingCharacters(in: .whitespaces).isEmpty)
                .accessibilityIdentifier("jar-timeline-voice")
            if !voiceStatus.isEmpty { Text(voiceStatus).font(.caption).foregroundStyle(Theme.muted) }
        }
    }

    private func add() {
        let at = whenPicked ? when : Date()
        guard let n = Logic.addingLine(to: batch, kind: kind, text: text, photos: pending, date: Logic.isoDay(at), time: Logic.clock(at), ph: kind == .taste ? ph : nil) else { return }
        store.save(n)
        Alarms.reschedule(store: store)
        text = ""; pending = []; ph = nil; when = Date(); whenPicked = false
    }

    private func addByVoice() {
        voiceBusy = true; voiceStatus = "Adding…"
        let b = batch, said = voiceText
        Task {
            do {
                let ci = try await AI.buildCheckIn(from: said, startDate: b.startDate)
                var n = b; n.checkIns.append(ci); store.save(n)
                Alarms.reschedule(store: store)
                voiceText = ""; voiceStatus = ""
            } catch { voiceStatus = error.localizedDescription }
            voiceBusy = false
        }
    }
}
