import SwiftUI
import Charts

/// 7.6: how busy the jar is, day by day — burps and lines about bubbles — with one word for where it stands.
struct JarActivityBlock: View {
    let batch: Batch

    /// Day 1, the last day, and a few evenly between — never Day 0.
    static func ticks(_ n: Int) -> [Int] {
        guard n > 1 else { return [1] }
        let step = max(1, Int((Double(n - 1) / 4).rounded(.up)))
        var t = Array(stride(from: 1, through: n, by: step))
        if t.last != n { t.append(n) }
        return t
    }

    var body: some View {
        let days = Logic.activityDays(batch)
        if let word = Logic.activityWord(days) {
            Block(title: "Activity", area: .jars, note: "burps and bubbles per day") {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Image(systemName: word.hasPrefix("Settling") ? "arrow.down.right" : word == "Rising" ? "arrow.up.right" : "arrow.right")
                        .font(.subheadline.weight(.bold))
                    Text(word).font(.subheadline.weight(.semibold))
                }
                .foregroundStyle(batch.color)
                .accessibilityIdentifier("jar-activity-word")
                Chart(days) { d in
                    AreaMark(x: .value("Day", d.day), y: .value("Activity", d.score))
                        .interpolationMethod(.monotone)
                        .foregroundStyle(batch.color.opacity(0.18))
                    LineMark(x: .value("Day", d.day), y: .value("Activity", d.score))
                        .interpolationMethod(.monotone)
                        .foregroundStyle(batch.color)
                        .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
                }
                .chartYAxis(.hidden)
                .chartXScale(domain: 1...max(2, days.count))
                .chartXAxis {
                    AxisMarks(values: Self.ticks(days.count)) { v in
                        AxisValueLabel { if let n = v.as(Int.self) { Text("Day \(n)") } }
                    }
                }
                .frame(height: 70)
                .accessibilityIdentifier("jar-activity-chart")
            }
        }
    }
}
