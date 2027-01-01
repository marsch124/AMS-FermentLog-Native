import SwiftUI

/// Pick 13: choose another jar, then see the two jars side by side, row by row on the same day number.
struct CompareFlow: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    let batch: Batch
    @State private var other: String?

    private var others: [Batch] {
        store.data.liveBatches.filter { $0.id != batch.id }.sorted {
            $0.startDate != $1.startDate ? $0.startDate > $1.startDate : $0.createdAt > $1.createdAt
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if others.isEmpty {
                    Text("There is no other jar to compare with.").foregroundStyle(Theme.muted)
                        .frame(maxWidth: .infinity, maxHeight: .infinity).accessibilityIdentifier("compare-none")
                } else if others.count > AppPicks.many {
                    // 7.8.9: many jars — the list with a search.
                    SearchPickList(items: AppPicks.jars(others), chosen: [], tint: Area.jars.color, key: "compare-find",
                                   pick: { other = $0 }, close: { dismiss() })
                } else {
                    List(others) { j in
                        Button { other = j.id } label: {
                            HStack(spacing: 8) {
                                Circle().fill(j.color).frame(width: 12, height: 12)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(j.title).font(.body).foregroundStyle(Theme.ink)
                                    if !j.startDate.isEmpty { Text("started \(Human.day(j.startDate))").font(.caption).foregroundStyle(Theme.muted) }
                                }
                                Spacer(minLength: 0)
                                Image(systemName: "chevron.right").font(.caption).foregroundStyle(Theme.muted)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("compare-pick-\(j.id)")
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle("Compare with\u{2026}")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }.keyboardShortcut(.cancelAction).accessibilityIdentifier("compare-done")
                }
            }
            .navigationDestination(item: $other) { id in
                if let o = store.data.batch(id) { CompareScreen(a: batch, b: o) }
            }
        }
        #if os(macOS)
        .frame(minWidth: 560, idealWidth: 760, minHeight: 520, idealHeight: 720)
        #endif
    }
}

/// Two columns, one per jar, rows by day number.
struct CompareScreen: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    let a: Batch
    let b: Batch

    var body: some View {
        let rows = Logic.compareRows(a, b)
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                Section {
                    if rows.isEmpty {
                        Text("Neither jar has pictures, taste tests or burps yet.").font(.subheadline)
                            .foregroundStyle(Theme.muted).padding(.top, 12).accessibilityIdentifier("compare-empty")
                    }
                    ForEach(rows) { r in
                        VStack(spacing: 0) {
                            HStack(alignment: .top, spacing: 8) {
                                Text("Day \(r.day)").font(.caption.weight(.bold)).foregroundStyle(Theme.muted)
                                    .frame(width: 40, alignment: .leading)
                                cell(r.a, a); cell(r.b, b)
                            }
                            .padding(.vertical, 6)
                            Divider()
                        }
                        .accessibilityIdentifier("compare-row-\(r.day)")
                    }
                } header: {
                    HStack(alignment: .top, spacing: 8) {
                        Color.clear.frame(width: 40, height: 1)
                        header(a); header(b)
                    }
                    .padding(.vertical, 6).background(Theme.bg)
                }
            }
            .padding(.horizontal, Theme.gap + 4)
            #if os(macOS)
            .frame(maxWidth: 900)
            #endif
            .frame(maxWidth: .infinity)
        }
        .background(Theme.bg)
        .navigationTitle("Side by side")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    private func header(_ j: Batch) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(j.title).font(.headline).foregroundStyle(j.color).lineLimit(2)
            if !j.startDate.isEmpty { Text("started \(Human.day(j.startDate))").font(.caption).foregroundStyle(Theme.muted) }
            let v = Logic.compareVerdict(j)
            if !v.isEmpty { Text(v).font(.caption.weight(.semibold)).foregroundStyle(j.color) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityIdentifier("compare-header-\(j.id)")
    }

    @ViewBuilder private func cell(_ c: CompareCell?, _ j: Batch) -> some View {
        HStack(alignment: .top, spacing: 6) {
            if let p = c?.photo {
                PhotoImage(url: store.photoURL(p)).frame(width: 64, height: 64)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            VStack(alignment: .leading, spacing: 2) {
                if let c {
                    if !c.words.isEmpty { Text(c.words).font(.caption).foregroundStyle(Theme.ink) }
                    if let ph = c.ph { Text("pH \(String(format: "%.1f", ph))").font(.caption.weight(.semibold)).foregroundStyle(j.color) }
                    if c.burps > 0 { Text(c.burps == 1 ? "1 burp" : "\(c.burps) burps").font(.caption).foregroundStyle(Theme.muted) }
                } else {
                    Text("\u{2013}").font(.caption).foregroundStyle(Theme.muted)
                }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
