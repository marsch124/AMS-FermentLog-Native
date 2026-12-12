import SwiftUI

/// One jar: facts, burp block, plan, Timeline, outcome and actions.
struct JarDetailScreen: View {
    let batchID: String
    @EnvironmentObject var store: Store
    /// The head card's picture opened large.
    @State private var viewing: Int? = PictureArgs.has("openViewer") ? 0 : nil   // pictures: opens the head picture large
    /// 6.9: the Taste test action opens this jar scrolled to its Timeline.
    @MainActor static var scrollToTimeline: String?
    /// 7.4: the More menu's targets.
    @State private var recipeDraft: Recipe?
    @State private var openRecipe = false
    @State private var askTips = false
    @State private var checkingSafety = false
    @State private var showDayByDay = false
    @State private var showFlipBook = false
    @State private var showCompare = false

    var body: some View {
        if let b = store.data.batch(batchID) {
            content(b)
        } else {
            Text("This jar is no longer here.").foregroundStyle(Theme.muted)
                .frame(maxWidth: .infinity, maxHeight: .infinity).background(Theme.bg)
                .accessibilityIdentifier("jar-missing")
        }
    }

    private func content(_ b: Batch) -> some View {
        let status = Logic.batchStatus(b)
        return ScrollViewReader { reader in ScrollView {
            VStack(alignment: .leading, spacing: Theme.gap) {
                if let p = Logic.headPhoto(b) { latestPicture(b, p) }   // 7.6: how the jar looks now, on top
                if Logic.flipBookFrames(b).count >= 2 { FlipBookButton(batch: b) }   // 7.6
                hero(b, status)
                JarActivityBlock(batch: b)   // 7.6
                if !b.photos.isEmpty { PhotoStrip(names: .constant(b.photos), editable: false, area: .jars) }
                facts(b)
                if Logic.photoFlip(b).count >= 2 { dayByDay(b) }
                if !b.plan.isEmpty { JarPlanBlock(batch: b) }
                JarTimelineBlock(batch: b).id("timeline")
                if status != .done, Logic.latestPH(b) != nil { JarSafetyBlock(batch: b) }   // 7.4: only once there is a pH
                if status == .fermenting { fridgeButton(b) }
                JarOutcomeBlock(batch: b)
                JarTipsBlock(batch: b, ask: $askTips)
            }
            .page(.jars)
        }
        .onAppear {
            guard Self.scrollToTimeline == batchID || PictureArgs.has("toTimeline") else { return }
            Self.scrollToTimeline = nil
            Task { try? await Task.sleep(nanoseconds: 350_000_000); withAnimation { reader.scrollTo("timeline", anchor: .top) } }
        }
        }
        .safeAreaInset(edge: .bottom) { if status != .done { JarLogBar(batch: b) } }   // 7.3
        .onAppear { keepAwake(Logic.keepsScreenOn(b, switchOn: store.device.keepScreenOn ?? true)) }
        .onDisappear { keepAwake(false) }
        .backdrop(.jars)
        .photoViewer(viewer.map { store.photoURL($0.name) }, start: $viewing, captions: viewer.map(\.caption))
        .sheet(isPresented: $checkingSafety) { SafetyCheckSheet(batch: b) }
        .flipBook(isPresented: $showFlipBook, batch: b)
        .sheet(isPresented: $showCompare) { CompareFlow(batch: b) }
        .navigationDestination(isPresented: $openRecipe) {
            if let d = recipeDraft { RecipeFormScreen(recipeID: nil, draft: d) }
        }
        .navigationTitle(b.title)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .primaryAction) { moreMenu(b, status) }
            ToolbarItem(placement: .primaryAction) {
                NavigationLink(value: Route.jarEdit(b.id)) { Text("Edit") }.accessibilityIdentifier("jar-edit")
            }
        }
    }

    /// 7.3: the screen stays on while you make a jar (its first day) — wet hands cannot wake the phone.
    private func keepAwake(_ on: Bool) {
        #if os(iOS)
        UIApplication.shared.isIdleTimerDisabled = on
        #endif
    }

    /// The head card: the jar, its name, which day it is on, and how far it is to the next taste test.
    private func hero(_ b: Batch, _ status: JarStatus) -> some View {
        let days = Logic.dayNumber(b)
        return Hero(area: .jars) {
            HStack(alignment: .center, spacing: 12) {
                if Logic.headPhoto(b) == nil { headPicture(b) }   // 7.6: a picture now sits large above
                VStack(alignment: .leading, spacing: 3) {
                    Text(b.title).font(.title3.weight(.bold)).fixedSize(horizontal: false, vertical: true)
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        if let days { Text("Day \(days)").font(.title.weight(.heavy)).accessibilityIdentifier("jar-day") }
                        Pill(text: Logic.statusLabel(status), color: JarStyle.color(status))
                            .accessibilityIdentifier("jar-status")
                    }
                    Text(sinceLine(b)).font(.caption).foregroundStyle(Look.heroSoft)
                    if let due = Logic.nextCheckDue(b) {
                        Text("Until the next taste test").font(.caption2.weight(.semibold)).foregroundStyle(Look.heroSoft)   // 7.6.1: says what the line is
                            .padding(.top, 2)
                        ProgressLine(share: Logic.tasteProgress(b) ?? 0, area: .jars)
                            .accessibilityLabel("Until the next taste test")
                        Text(dueLine(b, due)).font(.caption.weight(.semibold))
                            .foregroundStyle(Logic.isCheckDue(b) ? Color.white : Look.heroSoft)
                            .accessibilityIdentifier("jar-due")
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }

    /// 7.6: the newest picture, large, at the top of the jar page, with the day on it; a tap opens the photo story there.
    private func latestPicture(_ b: Batch, _ p: String) -> some View {
        let shape = RoundedRectangle(cornerRadius: Look.radius, style: .continuous)
        let story = Logic.photoStory(b)
        let line = story.last.flatMap { s in Logic.timelineEntries(b).first { $0.id == s.entryID } }
        let day = line.flatMap { Logic.dayNumber(of: $0.date, start: b.startDate) }
        let label = [day.map { "Day \($0)" }, line.map { Human.weekday($0.date) }.flatMap { $0.isEmpty ? nil : $0 }, line.map(\.time).flatMap { $0.isEmpty ? nil : $0 }]
            .compactMap { $0 }.joined(separator: " \u{00b7} ")
        return Button { viewing = story.isEmpty ? 0 : viewer.count - 1 } label: {
            Color.clear.frame(maxWidth: .infinity).aspectRatio(4 / 3, contentMode: .fit)
                .overlay { PhotoImage(url: store.photoURL(p)).scaledToFill() }
                .clipShape(shape)
                .overlay(alignment: .bottomLeading) {
                    HStack(spacing: 6) {
                        KindChip(kind: b.fermentKind)
                        if !label.isEmpty { Text(label).font(.subheadline.weight(.semibold)).foregroundStyle(.white) }
                    }
                    .padding(.horizontal, 10).padding(.vertical, 7)
                    .background(.black.opacity(0.45), in: Capsule())
                    .padding(10)
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Newest picture of the jar\(label.isEmpty ? "" : ", " + label) — see it large")
        .accessibilityIdentifier("jar-latest-photo")
    }

    /// What the head card's picture opens: the photo story when the picture came from the Timeline, else the jar's own pictures.
    private var viewer: [StoryPhoto] {
        guard let b = store.data.batch(batchID) else { return [] }
        let story = Logic.photoStory(b)
        return story.isEmpty ? b.photos.map { StoryPhoto(name: $0, entryID: "", caption: "") } : story
    }

    /// The newest Timeline picture on the head card (6.7), else the jar's own first picture; the drawn jar when it has none.
    @ViewBuilder private func headPicture(_ b: Batch) -> some View {
        let frame = RoundedRectangle(cornerRadius: Look.tileRadius, style: .continuous)
        if let p = Logic.headPhoto(b) {
            Button { viewing = Logic.photoStory(b).isEmpty ? 0 : viewer.count - 1 } label: {     // the story opens on its newest picture
                PhotoImage(url: store.photoURL(p))
                    .frame(width: 60, height: 76)
                    .clipShape(frame)
                    .overlay(frame.stroke(Color.white.opacity(0.45), lineWidth: 1.5))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Picture of the jar — see it large")
            .accessibilityIdentifier("jar-head-photo")
        } else {
            Mark(.jarBig).frame(width: 40, height: 40)
                .frame(width: 60, height: 76)
                .background(Color.white.opacity(0.17), in: frame)
                .accessibilityHidden(true)
        }
    }

    private func sinceLine(_ b: Batch) -> String {
        var t = b.startDate.isEmpty ? "" : "started \(Human.day(b.startDate))"
        if !b.movedToFridgeDate.isEmpty { t += (t.isEmpty ? "" : " \u{00b7} ") + "in the fridge since \(Human.day(b.movedToFridgeDate))" }
        return t
    }

    private func dueLine(_ b: Batch, _ due: String) -> String {
        if Logic.isCheckDue(b) {
            return due == Logic.isoDay(Date()) ? "Taste test due today" : "Taste test due since \(Human.day(due))"
        }
        return "Taste test \(Human.day(due))" + (Human.fromNow(due).map { " \u{00b7} \($0)" } ?? "")
    }

    /// 7.4: the facts as one line (vegetable · form · weight · salt · room); a green tick = salt in the 2–3 % sweet spot.
    /// Lid, weight and who logged it are in Edit. Then the spices and the notes.
    @ViewBuilder private func facts(_ b: Batch) -> some View {
        let parts = Logic.factsParts(b)
        if !parts.isEmpty {
            parts.enumerated().reduce(Text("")) { line, p in
                let sep = p.offset == 0 ? Text("") : Text(" \u{00b7} ").foregroundColor(Theme.muted)
                let part = Text(p.element.text) + (p.element.good ? Text(" ✓").foregroundColor(Theme.ok) : Text(""))
                return line + sep + part
            }
            .font(.subheadline.weight(.semibold))
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("jar-facts")
        }
        if !b.additions.isEmpty {
            FlowLayout(spacing: 4) { ForEach(b.additions, id: \.self) { Tag(text: $0, color: Theme.muted) } }
        }
        if !b.notes.isEmpty {
            Block(title: "Notes", area: .jars) {
                Text(b.notes).font(.subheadline).accessibilityIdentifier("jar-notes")
            }
        }
    }

    /// 7.4: Day by day folded — one row; tap it to open the pictures.
    @ViewBuilder private func dayByDay(_ b: Batch) -> some View {
        Button { withAnimation { showDayByDay.toggle() } } label: {
            HStack {
                Text("Day by day").font(.headline).foregroundStyle(Area.jars.color)
                Text("\(Logic.photoFlip(b).count) pictures").font(.subheadline).foregroundStyle(Theme.muted)
                Spacer(minLength: 0)
                Image(systemName: showDayByDay ? "chevron.up" : "chevron.down").foregroundStyle(Area.jars.color)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("jar-daybyday-fold")
        if showDayByDay { DayByDayBlock(batch: b) }
    }

    /// 7.4: the less-used actions in one menu next to Edit.
    private func moreMenu(_ b: Batch, _ status: JarStatus) -> some View {
        Menu {
            if status != .done {
                Button("I had some of this jar") {
                    let s = Logic.serving(food: b.title, batchID: b.id, at: Date(), loggedBy: store.data.settings.activePerson)
                    store.save(s)
                    store.showToast("Logged: \(b.title) at \(s.time)", undo: { store.remove(serving: s.id) })
                }
                .accessibilityIdentifier("jar-had-some")
                Button("Is this safe?") { checkingSafety = true }.accessibilityIdentifier("jar-safety-check")
            }
            if Logic.timelineEntries(b).contains(where: { $0.kind == .did && !$0.isBurp }) {
                Button("Make a recipe") { recipeDraft = Logic.friendRecipe(from: b, now: Date()); openRecipe = true }
                    .accessibilityIdentifier("jar-steps-to-recipe")
            }
            Button("Duplicate") {
                let dup = Logic.duplicateBatch(b)
                store.save(dup)
                NotificationCenter.default.post(name: .openRoute, object: Route.jar(dup.id))
            }
            .accessibilityIdentifier("jar-duplicate")
            Button("Flip book") { showFlipBook = true }.accessibilityIdentifier("jar-more-flipbook")
            Button("Compare with\u{2026}") { showCompare = true }.accessibilityIdentifier("jar-more-compare")
            ShareLink(item: JarSummary.text(b), subject: Text("FermentLog jar")) { Text("Share") }
                .accessibilityIdentifier("jar-share")
            if AI.hasKey { Button("AI tips") { askTips = true }.accessibilityIdentifier("jar-ai-tips") }
        } label: {
            Text("More")
        }
        .accessibilityIdentifier("jar-more")
    }

    private func fridgeButton(_ b: Batch) -> some View {
        Button("Move to the fridge") {
            var n = b; n.movedToFridgeDate = Logic.isoDay(Date()); store.save(n)
            Alarms.reschedule(store: store)
        }
        .buttonStyle(QuietButtonStyle(area: .jars))
        .accessibilityIdentifier("jar-to-fridge")
    }
}
