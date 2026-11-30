import SwiftUI

/// 7.0: "Day by day" on a jar's page — one big picture and a slider from the first Timeline picture to the newest,
/// so you watch the jar change. Tap the picture to open the photo story large there.
struct DayByDayBlock: View {
    @EnvironmentObject var store: Store
    let batch: Batch
    @State private var index: Double = -1
    @State private var viewing: Int?

    var body: some View {
        let frames = Logic.photoFlip(batch)
        let i = frames.isEmpty ? 0 : min(frames.count - 1, max(0, index < 0 ? frames.count - 1 : Int(index.rounded())))
        Block(title: "Day by day", area: .jars, note: "slide to watch the jar change") {
            if frames.indices.contains(i) {
                let f = frames[i]
                Button { viewing = i } label: {
                    PhotoImage(url: store.photoURL(f.name))
                        .frame(maxWidth: .infinity).frame(height: 240)
                        .clipShape(RoundedRectangle(cornerRadius: Look.tileRadius, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Picture \(i + 1) of \(frames.count) — see it large")
                .accessibilityIdentifier("daybyday-photo")
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(f.day.map { "Day \($0)" } ?? "Picture").font(.headline).foregroundStyle(Area.jars.color)
                        .accessibilityIdentifier("daybyday-day")
                    Text("\(i + 1) of \(frames.count)").font(.caption).foregroundStyle(Theme.muted).monospacedDigit()
                    Spacer(minLength: 0)
                }
                Slider(value: Binding(get: { Double(i) }, set: { index = $0 }), in: 0...Double(max(1, frames.count - 1)), step: 1)
                    .tint(Area.jars.color)
                    .accessibilityIdentifier("daybyday-slider")
                Text(f.caption).font(.caption).foregroundStyle(Theme.muted).lineLimit(2)
            }
        }
        .photoViewer(frames.map { store.photoURL($0.name) }, start: $viewing, captions: frames.map(\.caption))
        .onAppear { if PictureArgs.has("flipFirst") { index = 0 } }
    }
}
