import SwiftUI

/// Ingredients, equipment, the numbered method and storage notes of a recipe (read only).
struct RecipeBlocks: View {
    @EnvironmentObject var store: Store
    let recipe: Recipe
    /// 7.3: every step picture, in order, for the large viewer.
    @State private var viewing: Int?
    private var stepPhotos: [String] { recipe.steps.flatMap(\.photos) }
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    private var wide: Bool { sizeClass == .regular }
    #else
    private var wide: Bool { true }
    #endif

    var body: some View {
        lists
        Block(title: "Method", area: .recipes, note: "\(recipe.steps.count) step\(recipe.steps.count == 1 ? "" : "s")") {
            if recipe.steps.isEmpty { Text("No steps yet.").font(.subheadline).foregroundStyle(Theme.muted) }
            else {
                if recipe.steps.filter({ Human.minutes(from: $0.time) != nil }).count >= 2 { RecipeRibbon(steps: recipe.steps) }
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(recipe.steps.enumerated()), id: \.element.id) { i, s in
                        stepRow(i, s, last: i == recipe.steps.count - 1)
                    }
                }
            }
        }
        .photoViewer(stepPhotos.map { store.photoURL($0) }, start: $viewing)
        if !recipe.whileFermenting.isEmpty {   // 7.3
            Block(title: "While it ferments", area: .recipes) {
                VStack(alignment: .leading, spacing: Theme.tight) {
                    ForEach(Array(recipe.whileFermenting.enumerated()), id: \.offset) { _, line in
                        HStack(alignment: .firstTextBaseline, spacing: Theme.gap) {
                            let taste = line.contains("“") || line.contains("pH")
                            Circle().fill(taste ? Color.clear : Area.recipes.color)
                                .overlay(Circle().stroke(taste ? Theme.ok : Area.recipes.color, lineWidth: 2))
                                .frame(width: 9, height: 9)
                            Text(line).font(.subheadline)
                        }
                    }
                }
                .accessibilityIdentifier("recipe-while-fermenting-block")
            }
        }
        if !recipe.tips.isEmpty {
            Block(title: "Tips", area: .recipes) {
                VStack(alignment: .leading, spacing: Theme.tight) {
                    ForEach(Array(recipe.tips.enumerated()), id: \.offset) { _, t in
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text("•").foregroundStyle(Area.recipes.color)
                            Text(t).font(.subheadline)
                        }
                    }
                }
                .accessibilityIdentifier("recipe-tips-block")
            }
        }
        if !recipe.storage.isEmpty {
            Block(title: "Storage and keeping", area: .recipes) { Text(recipe.storage).font(.subheadline) }
        }
    }

    @ViewBuilder private var lists: some View {
        let ing = Block(title: "Ingredients", area: .recipes) { ingredients(recipe.ingredients) }
        let eq = Block(title: "Equipment", area: .recipes) { equipment(recipe.equipment) }
        if wide && !recipe.ingredients.isEmpty && !recipe.equipment.isEmpty {
            HStack(alignment: .top, spacing: Theme.gap) {
                // Two equal halves. (A priority on one of them squeezed the other to one letter per line.)
                ing.frame(maxWidth: .infinity, alignment: .topLeading)
                eq.frame(maxWidth: .infinity, alignment: .topLeading)
            }
        } else {
            ing
            eq
        }
    }

    private func stepRow(_ i: Int, _ s: RecipeStep, last: Bool) -> some View {
        HStack(alignment: .top, spacing: Theme.gap) {
            VStack(spacing: 2) {
                StepDot(number: i + 1, area: .recipes)
                if !last {
                    Rectangle().fill(Area.recipes.color.opacity(0.18)).frame(width: 2).frame(maxHeight: .infinity)
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: Theme.gap) {
                    Text(s.title).font(.subheadline.weight(.bold))
                    if !s.time.isEmpty { Tag(text: s.time, color: Area.recipes.color) }
                }
                if !s.detail.isEmpty { Text(s.detail).font(.subheadline).foregroundStyle(Theme.muted) }
                if !s.photos.isEmpty { stepPictures(s) }
            }
            .padding(.bottom, last ? 0 : Theme.gap)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// 7.3: a step's pictures, tap = large (all step pictures in order).
    private func stepPictures(_ s: RecipeStep) -> some View {
        let before = recipe.steps.prefix { $0.id != s.id }.reduce(0) { $0 + $1.photos.count }
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Theme.tight) {
                ForEach(Array(s.photos.enumerated()), id: \.offset) { i, name in
                    Button { viewing = before + i } label: {
                        PhotoImage(url: store.photoURL(name)).frame(width: 96, height: 96)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Picture \(i + 1) of this step — see it large")
                    .accessibilityIdentifier("recipe-step-photo-\(s.id)-\(i)")
                }
            }
        }
        .padding(.top, 4)
    }

    @ViewBuilder private func ingredients(_ items: [String]) -> some View {
        if items.isEmpty { Text("\u{2014}").foregroundStyle(Theme.muted) }
        else {
            Grid(alignment: .topLeading, horizontalSpacing: Theme.gap, verticalSpacing: Theme.tight) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, line in
                    GridRow {
                        if let a = Human.amount(line) {
                            Text(a.amount).font(.subheadline.weight(.bold)).foregroundStyle(Area.recipes.color)
                                .gridColumnAlignment(.trailing)
                            Text(a.rest).font(.subheadline).frame(maxWidth: .infinity, alignment: .leading)
                        } else {
                            Color.clear.frame(width: 0, height: 0)
                            Text(line).font(.subheadline).frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder private func equipment(_ items: [String]) -> some View {
        if items.isEmpty { Text("\u{2014}").foregroundStyle(Theme.muted) }
        ForEach(Array(items.enumerated()), id: \.offset) { _, i in Text(i).font(.subheadline) }
    }
}
