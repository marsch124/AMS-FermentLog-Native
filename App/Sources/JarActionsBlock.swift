import SwiftUI

/// 7.4: the AI tips, asked for from the jar's More menu (Duplicate, Share and Make a recipe live in that menu too).
struct JarTipsBlock: View {
    @EnvironmentObject var store: Store
    let batch: Batch
    @Binding var ask: Bool
    @State private var tips = ""
    @State private var tipsStatus = ""
    @State private var tipsBusy = false

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.gap) {
            if tipsBusy { Text("Thinking…").font(.caption).foregroundStyle(Theme.muted) }
            if !tipsStatus.isEmpty { Text(tipsStatus).font(.caption).foregroundStyle(Theme.muted) }
            if !tips.isEmpty {
                Block(title: "Suggested tips", area: .jars) {
                    Text(tips).font(.subheadline)
                    HStack {
                        Button("Add to notes") { addToNotes() }
                            .buttonStyle(QuietButtonStyle(area: .jars)).accessibilityIdentifier("jar-tips-add")
                        Button("Dismiss") { tips = "" }
                            .buttonStyle(QuietButtonStyle(area: .jars)).accessibilityIdentifier("jar-tips-dismiss")
                    }
                }
            }
        }
        .onChange(of: ask) { _, on in if on { ask = false; getTips() } }
    }

    private func getTips() {
        tipsBusy = true; tipsStatus = ""
        let b = batch
        Task {
            do {
                let t = try await AI.batchTips(b)
                if t.isEmpty { tipsStatus = "No tips this time — try again." } else { tips = t }
            } catch { tipsStatus = error.localizedDescription }
            tipsBusy = false
        }
    }

    private func addToNotes() {
        var n = batch
        n.notes = n.notes.isEmpty ? tips : "\(n.notes)\n\n\(tips)"
        store.save(n)
        tips = ""
    }
}

/// The plain-words summary of a jar that Share sends (same lines as the web's).
enum JarSummary {
    static func text(_ b: Batch) -> String {
        func g(_ d: Double?) -> String { d.map { String(format: "%g", $0) } ?? "—" }
        var lines = [
            "\(b.title) — \(Logic.statusLabel(Logic.batchStatus(b)))",
            "Vegetable: \(b.vegetable)",
            "Brine: \(JarStyle.brineText(b)) (\(g(b.saltGrams))g salt / \(g(b.waterMl))ml water)",
            "Room temp: \(b.roomTempC.map { String(format: "%g", $0) } ?? "—")°C",
            "Equipment: \(b.vesselType.isEmpty ? "—" : b.vesselType), \(b.weightType.isEmpty ? "—" : b.weightType) weight, \(b.lidType.isEmpty ? "—" : b.lidType)",
            "Started: \(b.startDate)" + (b.movedToFridgeDate.isEmpty ? "" : " · fridge: \(b.movedToFridgeDate)"),
        ]
        if let r = Logic.overallRating(b) { lines.append("Result: \(Logic.ratingStars(r))" + (b.outcome?.success == true ? " (success)" : "")) }
        if !b.notes.isEmpty { lines.append("Notes: \(b.notes)") }
        let tl = Logic.timelineEntries(b)
        if !tl.isEmpty {
            lines += ["", "Timeline:"]
            lines += tl.map { "\([$0.date, $0.time].filter { !$0.isEmpty }.joined(separator: " ")) · \($0.kind == .did ? "Did" : "Taste") · \(Logic.lineWords($0))" }
        }
        return lines.joined(separator: "\n")
    }
}
