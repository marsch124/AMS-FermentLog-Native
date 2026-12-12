import WidgetKit
import SwiftUI
import AppIntents

// 7.6: the "Jars" Home Screen widget. Small = the jar most due; medium = up to 3. "Burped" logs a burp without opening the app.

struct BurpedIntent: AppIntent {
    static var title: LocalizedStringResource = "Burped"
    static var description = IntentDescription("Writes a burp into the jar's Timeline.")
    @Parameter(title: "Jar") var jarID: String
    init() {}
    init(jarID: String) { self.jarID = jarID }
    func perform() async throws -> some IntentResult {
        WidgetBridge.burpFromWidget(jarID: jarID)
        WidgetCenter.shared.reloadTimelines(ofKind: WidgetBridge.widgetKind)
        return .result()
    }
}

struct JarsEntry: TimelineEntry {
    let date: Date
    let jars: [WidgetJar]
}

struct JarsProvider: TimelineProvider {
    func placeholder(in context: Context) -> JarsEntry {
        JarsEntry(date: Date(), jars: [WidgetJar(id: "p", name: "Kimchi", kind: "kimchi", startDate: WidgetBridge.todayKey, slots: [Date().addingTimeInterval(3600)], lastBurp: nil)])
    }
    func getSnapshot(in context: Context, completion: @escaping (JarsEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : entry(Date()))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<JarsEntry>) -> Void) {
        let now = Date()
        let snap = WidgetBridge.readSnapshot()
        // One entry now and one at each coming burp time, so "Next burp" moves on by itself.
        let times = snap.jars.flatMap(\.slots).filter { $0 > now }.sorted().prefix(6)
        let entries = [entry(now)] + times.map { entry($0.addingTimeInterval(1)) }
        completion(Timeline(entries: entries, policy: .after(now.addingTimeInterval(30 * 60))))
    }
    private func entry(_ d: Date) -> JarsEntry {
        JarsEntry(date: d, jars: WidgetSnapshot.ordered(WidgetBridge.readSnapshot().jars, now: d))
    }
}

/// 7.6.1: the app's Jars orange; the kind of ferment shows as a chip with its name (KindChip in the app).
enum JarTint {
    static let orange = dyn(0xE8722C, 0xD9651F)
    static func kind(_ kind: String) -> (String, Color) {
        switch kind {
        case "kimchi": ("Kimchi", dyn(0xC2346E, 0xC2346E))
        case "sauerkraut": ("Sauerkraut", dyn(0x8F7200, 0x8F7200))
        case "pickles": ("Pickles", dyn(0x627519, 0x627519))
        default: ("Other", dyn(0x4F5FB0, 0x4F5FB0))
        }
    }
    private static func dyn(_ light: UInt32, _ dark: UInt32) -> Color {
        func c(_ v: UInt32) -> UIColor { UIColor(red: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255, blue: CGFloat(v & 0xFF) / 255, alpha: 1) }
        return Color(UIColor { $0.userInterfaceStyle == .dark ? c(dark) : c(light) })
    }
}

struct BurpedButton: View {
    let jar: WidgetJar
    var body: some View {
        Button(intent: BurpedIntent(jarID: jar.id)) {
            Label("Burped", systemImage: "checkmark")
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 8).padding(.vertical, 5)
                .foregroundStyle(.white)
                .background(JarTint.orange, in: Capsule())
        }
        .buttonStyle(.plain)
    }
}

struct JarLine: View {
    let jar: WidgetJar
    let now: Date
    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 4) {
                Text(jar.name).font(.subheadline.weight(.semibold)).foregroundStyle(.primary).lineLimit(1)
                let k = JarTint.kind(jar.kind)
                Text(k.0).font(.caption2.weight(.bold)).foregroundStyle(.white)
                    .padding(.horizontal, 5).padding(.vertical, 1)
                    .background(k.1, in: Capsule())
            }
            HStack(spacing: 4) {
                if let d = jar.dayNumber(now: now) { Text("Day \(d)") }
                if let n = jar.nextBurp(now: now) {
                    Text("\u{00B7}")
                    Text("Next burp \(n, style: .time)")
                }
            }
            .font(.caption).foregroundStyle(.secondary).lineLimit(1)
        }
    }
}

struct JarsView: View {
    @Environment(\.widgetFamily) private var family
    let entry: JarsEntry

    var body: some View {
        Group {
            if entry.jars.isEmpty {
                VStack(spacing: 4) {
                    Image(systemName: "tray").font(.title3).foregroundStyle(.secondary)
                    Text("No jars fermenting").font(.subheadline).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if family == .systemSmall, let j = entry.jars.first {
                VStack(alignment: .leading, spacing: 6) {
                    JarLine(jar: j, now: entry.date)
                    Spacer(minLength: 0)
                    BurpedButton(jar: j)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .widgetURL(WidgetBridge.jarURL(j.id))
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(entry.jars.prefix(3)) { j in
                        HStack {
                            Link(destination: WidgetBridge.jarURL(j.id)) { JarLine(jar: j, now: entry.date).frame(maxWidth: .infinity, alignment: .leading) }
                            BurpedButton(jar: j)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
        .containerBackground(.background, for: .widget)
    }
}

struct JarsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetBridge.widgetKind, provider: JarsProvider()) { JarsView(entry: $0) }
            .configurationDisplayName("Jars")
            .description("Your fermenting jars, the day, the next burp, and a Burped button.")
            .supportedFamilies([.systemSmall, .systemMedium])
    }
}

@main
struct AMSFermentLogWidgets: WidgetBundle {
    var body: some Widget { JarsWidget() }
}
