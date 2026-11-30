import SwiftUI

/// 7.0: the salt calculator in New jar / Edit jar. In brine: % of the brine, from the Water field (the same measure as the
/// jar's brine figure). Dry-salted: % of the vegetables' weight. "Use 20.4 g" fills Salt (g).
struct SaltCalculator: View {
    @Binding var batch: Batch
    @State private var method: SaltMethod = .brine
    @State private var strength: Double = 2

    var body: some View {
        let need = Logic.saltNeeded(method: method, percent: strength, waterMl: batch.waterMl, vegGrams: batch.vegGrams)
        VStack(alignment: .leading, spacing: Theme.gap) {
            HStack(spacing: Theme.gap) {
                Text("Salt calculator").font(.subheadline.weight(.semibold)).foregroundStyle(Area.jars.color)
                Spacer(minLength: 0)
            }
            Segments(selection: $method, options: [(SaltMethod.brine, "In brine"), (SaltMethod.dry, "Dry-salted")], area: .jars, id: "salt-method")
                .fixedSize()
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("salt-method")
            HStack(spacing: 6) {
                ForEach(Logic.SALT_STRENGTHS, id: \.self) { p in
                    let on = p == strength
                    Button { strength = p } label: {
                        Text(Self.percent(p)).font(.subheadline.weight(on ? .bold : .regular))
                            .foregroundStyle(on ? Area.jars.color : Theme.ink)
                            .padding(.horizontal, 10).padding(.vertical, 4)
                            .background(on ? Area.jars.color.opacity(0.16) : Theme.surface2, in: Capsule())
                            .overlay(Capsule().stroke(on ? Area.jars.color : .clear, lineWidth: 1.5))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                    .accessibilityIdentifier("salt-strength-\(Self.percent(p))")
                }
            }
            Text(method == .brine
                 ? "Of the brine: uses Water (ml) above. 2–3 % suits most vegetables; cucumbers stay crisper at 3.5 %."
                 : "Of the vegetables’ weight, for sauerkraut and kimchi: weigh them below. 2 % is the classic.")
                .font(.caption).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: Theme.gap) {
                if let need {
                    Text("Salt: \(Self.grams(need))").font(.subheadline.weight(.bold)).accessibilityIdentifier("salt-need")
                    Button("Use \(Self.grams(need))") { batch.saltGrams = need }
                        .buttonStyle(PrimaryButtonStyle(area: .jars))
                        .disabled(batch.saltGrams == need)
                        .accessibilityIdentifier("salt-use")
                } else {
                    Text(method == .brine ? "Fill in Water (ml) to see the salt." : "Fill in Vegetables (g) to see the salt.")
                        .font(.subheadline).foregroundStyle(Theme.muted).accessibilityIdentifier("salt-need-missing")
                }
                Spacer(minLength: 0)
            }
        }
        .padding(.vertical, 2)
        .onAppear { method = Logic.saltMethod(batch) == .dry && batch.vegGrams != nil ? .dry : .brine }
    }

    static func percent(_ p: Double) -> String { String(format: "%g %%", p) }
    static func grams(_ g: Double) -> String { String(format: "%g g", g) }
}
