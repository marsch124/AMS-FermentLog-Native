import SwiftUI

/// What stands on this app's search lists (since 7.8.9; SearchPick.swift draws them).
enum AppPicks {
    /// Vegetable and Form: "None" where allowed, the words, then "Add your own…" as before.
    static func choices(_ options: [String], allowNone: Bool) -> [PickItem<String>] {
        var out: [PickItem<String>] = allowNone ? [PickItem(id: "", name: "None", pinned: true)] : []
        out += options.map { PickItem(id: $0, name: $0) }
        out.append(PickItem(id: JarChoicePicker.addOwn, name: "Add your own…"))
        return out
    }

    static func templates(_ list: [Preset]) -> [PickItem<String>] {
        [PickItem(id: "", name: "None", pinned: true)] + list.map {
            PickItem(id: $0.id, name: $0.name.isEmpty ? $0.vegetable : $0.name, detail: $0.name.isEmpty ? "" : $0.vegetable)
        }
    }

    /// Recipes in the order given. A chosen recipe that is no longer there stays on the list.
    static func recipes(_ list: [Recipe], chosen: String, chosenTitle: String = "") -> [PickItem<String>] {
        var out = [PickItem(id: "", name: "None", pinned: true)]
        out += list.map { PickItem(id: $0.id, name: $0.title.isEmpty ? "Untitled" : $0.title, detail: $0.category) }
        if !chosen.isEmpty, !list.contains(where: { $0.id == chosen }) {
            out.append(PickItem(id: chosen, name: chosenTitle.isEmpty ? "Removed recipe" : chosenTitle))
        }
        return out
    }

    /// "From a jar or bake": the jars, then the bakes; the day tells two same names apart.
    static func sources(jars: [Batch], bakes: [Bake]) -> [PickItem<String>] {
        var out = [PickItem(id: "", name: "None", pinned: true)]
        out += jars.map { PickItem(id: "batch:\($0.id)", name: "Jar: \($0.title)", detail: $0.startDate.isEmpty ? "" : Human.day($0.startDate)) }
        out += bakes.map { PickItem(id: "bake:\($0.id)", name: "Bake: \($0.name.isEmpty ? $0.category : $0.name)", detail: $0.bakeDate.isEmpty ? "" : Human.day($0.bakeDate)) }
        return out
    }

    static func vegetableFilter(_ vegetables: [String]) -> [PickItem<String>] {
        [PickItem(id: "", name: "All vegetables", pinned: true)] + vegetables.map { PickItem(id: $0, name: $0) }
    }

    static func words(_ list: [String]) -> [PickItem<String>] { list.map { PickItem(id: $0, name: $0) } }

    static func jars(_ list: [Batch]) -> [PickItem<String>] {
        list.map { PickItem(id: $0.id, name: $0.title, detail: $0.startDate.isEmpty ? "" : "started \(Human.day($0.startDate))") }
    }

    /// Above this many, a row of chips also gets a search button, and Compare gets the search list.
    static let many = 12
}
