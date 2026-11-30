import SwiftUI

/// 7.0: the "Safety" block on a jar's page: the newest acid reading in words, and "Is this safe?".
struct JarSafetyBlock: View {
    @EnvironmentObject var store: Store
    let batch: Batch
    @State private var checking = PictureArgs.has("sheetSafety")

    var body: some View {
        Block(title: "Safety", area: .jars, note: "acid enough at pH 4.6 or lower") {
            if let r = Logic.latestPH(batch) {
                let safe = Logic.isAcidSafe(r.ph)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(Logic.phText(r.ph)).font(.subheadline.weight(.bold)).foregroundStyle(safe ? Theme.ok : Theme.caution)
                    Text(safe ? "acid enough" : "not acid enough yet — keep it under the brine and wait")
                        .font(.subheadline).foregroundStyle(safe ? Theme.ok : Theme.caution)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("jar-ph")
                Text("Measured \(Human.day(r.date)), with a taste test.").font(.caption).foregroundStyle(Theme.muted)
            } else {
                Text("No acid reading yet — add one with a taste test (the pH box).").font(.subheadline).foregroundStyle(Theme.muted)
                    .accessibilityIdentifier("jar-ph-none")
            }
            Button("Is this safe?") { checking = true }
                .buttonStyle(QuietButtonStyle(area: .jars))
                .accessibilityIdentifier("jar-safety-check")
        }
        .sheet(isPresented: $checking) { SafetyCheckSheet(batch: batch) }
    }
}

/// Three questions with drawn pictures, then the verdict; "Write it in the Timeline" keeps it as a "What I did" line.
struct SafetyCheckSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    let batch: Batch
    @State private var top: SafetyTop? = PictureArgs.has("sheetSafety") ? .whiteFilm : nil
    @State private var smell: SafetySmell? = PictureArgs.has("sheetSafety") ? .yeasty : nil
    @State private var covered: Bool? = PictureArgs.has("sheetSafety") ? true : nil

    private var verdict: SafetyVerdict? {
        guard let top, let smell, let covered else { return nil }
        return Logic.safetyVerdict(top: top, smell: smell, covered: covered)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.gap * 1.5) {
                    question("1  What do you see on top?") {
                        choice(top == .clear, "Clear", id: "safety-top-clear") { top = .clear } picture: { JarTopDrawing(kind: .clear) }
                        choice(top == .bubbles, "Bubbles or cloudy", id: "safety-top-bubbles") { top = .bubbles } picture: { JarTopDrawing(kind: .bubbles) }
                        choice(top == .whiteFilm, "Flat white film", id: "safety-top-film") { top = .whiteFilm } picture: { JarTopDrawing(kind: .whiteFilm) }
                        choice(top == .fuzzy, "Fuzzy spots", id: "safety-top-fuzzy") { top = .fuzzy } picture: { JarTopDrawing(kind: .fuzzy) }
                    }
                    question("2  How does it smell?") {
                        choice(smell == .sour, "Sour, clean", id: "safety-smell-sour") { smell = .sour } picture: { EmptyView() }
                        choice(smell == .yeasty, "Yeasty, like beer", id: "safety-smell-yeasty") { smell = .yeasty } picture: { EmptyView() }
                        choice(smell == .rotten, "Rotten", id: "safety-smell-rotten") { smell = .rotten } picture: { EmptyView() }
                    }
                    question("3  Are the vegetables under the brine?") {
                        choice(covered == true, "Yes, all under", id: "safety-covered-yes") { covered = true } picture: { JarSideDrawing(covered: true) }
                        choice(covered == false, "Some stick out", id: "safety-covered-no") { covered = false } picture: { JarSideDrawing(covered: false) }
                    }
                    if let v = verdict { verdictCard(v) }
                    else {
                        Text("Answer all three to see what to do.").font(.subheadline).foregroundStyle(Theme.muted)
                    }
                }
                .page()
            }
            .background(Theme.bg)
            .navigationTitle("Is this safe?")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.accessibilityIdentifier("safety-cancel") }
            }
        }
        #if os(macOS)
        .frame(minWidth: 520, minHeight: 620)
        #endif
        .accessibilityIdentifier("safety-sheet")
    }

    private func question<C: View>(_ title: String, @ViewBuilder _ choices: () -> C) -> some View {
        VStack(alignment: .leading, spacing: Theme.gap) {
            SectionHeading(title, area: .jars)
            FlowLayout(spacing: 8) { choices() }
        }
    }

    /// One answer: an optional drawing above its words; the chosen one has a coloured outline.
    private func choice<P: View>(_ on: Bool, _ words: String, id: String, _ action: @escaping () -> Void, @ViewBuilder picture: () -> P) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                picture()
                Text(words).font(.subheadline.weight(on ? .bold : .regular))
                    .foregroundStyle(on ? Area.jars.color : Theme.ink)
            }
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(on ? Area.jars.color.opacity(0.14) : Theme.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(on ? Area.jars.color : Theme.line, lineWidth: on ? 2 : 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier(id)
    }

    private func color(_ l: SafetyLevel) -> Color {
        switch l { case .fine: Theme.ok; case .skim: Theme.caution; case .throwOut: Theme.problem }
    }

    private func verdictCard(_ v: SafetyVerdict) -> some View {
        let c = color(v.level)
        return VStack(alignment: .leading, spacing: Theme.gap) {
            Text(v.title).font(.title3.weight(.bold)).foregroundStyle(c).accessibilityIdentifier("safety-verdict")
            ForEach(Array(v.lines.enumerated()), id: \.offset) { _, l in
                Text(l).font(.subheadline).fixedSize(horizontal: false, vertical: true)
            }
            Button("Write it in the Timeline") { keep(v) }
                .buttonStyle(PrimaryButtonStyle(area: .jars))
                .accessibilityIdentifier("safety-keep")
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(c.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(c, lineWidth: 1.5))
    }

    private func keep(_ v: SafetyVerdict) {
        guard var n = store.data.batch(batch.id) else { return }
        let now = Date()
        n.steps.append(Step(date: Logic.isoDay(now), time: Logic.clock(now), text: v.timelineText, kind: "check"))
        store.save(n)
        store.showToast("Written in the Timeline")
        dismiss()
    }
}

/// A jar's mouth seen from above, drawn: clear brine, bubbles, a flat white film, or fuzzy mould spots.
struct JarTopDrawing: View {
    let kind: SafetyTop
    var body: some View {
        ZStack {
            Circle().fill(Color(day: 0xE9D9A6, night: 0x6B5A2E))              // the brine
            switch kind {
            case .clear: EmptyView()
            case .bubbles:
                ForEach(0..<7, id: \.self) { i in
                    let p = [(-10, -8), (6, -12), (12, 4), (-4, 8), (-14, 4), (2, -2), (9, 13)][i]
                    Circle().stroke(Color.white.opacity(0.9), lineWidth: 1.4).frame(width: i % 2 == 0 ? 7 : 5)
                        .offset(x: CGFloat(p.0), y: CGFloat(p.1))
                }
            case .whiteFilm:
                Circle().fill(Color(day: 0xFFFFFF, night: 0xEDEAE2).opacity(0.92)).padding(3)
                ForEach(0..<3, id: \.self) { i in
                    Path { p in
                        let y = CGFloat(14 + i * 8)
                        p.move(to: CGPoint(x: 10, y: y))
                        p.addCurve(to: CGPoint(x: 34, y: y), control1: CGPoint(x: 17, y: y - 4), control2: CGPoint(x: 27, y: y + 4))
                    }
                    .stroke(Color.gray.opacity(0.55), style: StrokeStyle(lineWidth: 1.2, lineCap: .round))
                }
                .frame(width: 44, height: 44)
            case .fuzzy:
                ForEach(0..<4, id: \.self) { i in
                    let p = [(-9, -7, 0x3F7D4E), (8, -4, 0x3D6FA8), (-2, 9, 0x2F2F2F), (11, 10, 0x3F7D4E)][i]
                    Circle().fill(Color(day: UInt32(p.2), night: UInt32(p.2))).frame(width: 11, height: 11)
                        .overlay(Circle().stroke(Color(day: UInt32(p.2), night: UInt32(p.2)).opacity(0.5), style: StrokeStyle(lineWidth: 3, dash: [1.5, 1.5])).padding(-2.5))
                        .offset(x: CGFloat(p.0), y: CGFloat(p.1))
                }
            }
            Circle().stroke(Theme.muted, lineWidth: 2)                        // the jar's rim
        }
        .frame(width: 44, height: 44)
        .accessibilityHidden(true)
    }
}

/// A jar seen from the side: vegetables under the brine line, or some sticking out above it.
struct JarSideDrawing: View {
    let covered: Bool
    var body: some View {
        ZStack(alignment: .bottom) {
            RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color(day: 0xE9D9A6, night: 0x6B5A2E))
                .frame(width: 34, height: 30)
            HStack(alignment: .bottom, spacing: 3) {
                ForEach(0..<4, id: \.self) { i in
                    Capsule().fill(Theme.brand)
                        .frame(width: 5, height: covered ? 22 : (i % 2 == 0 ? 38 : 24))
                }
            }
            .padding(.bottom, 3)
            RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(Theme.muted, lineWidth: 2)
                .frame(width: 38, height: 42)
        }
        .frame(width: 44, height: 44, alignment: .bottom)
        .accessibilityHidden(true)
    }
}
