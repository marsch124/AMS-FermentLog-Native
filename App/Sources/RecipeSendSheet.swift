import SwiftUI

/// 7.3 — "Send to a friend": three switches, then the recipe as a PDF or as one web-page file, through the share sheet.
/// Both files are made as soon as the card opens (and again when a switch changes), so each Send is one tap.
struct RecipeSendSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    let recipe: Recipe
    @State private var options = FriendOptions()
    @State private var pdf: URL?
    @State private var page: URL?
    @State private var problem = ""
    @State private var making = false

    private var author: String? {
        let n = store.data.settings.activePerson.trimmingCharacters(in: .whitespaces)
        return options.name && !n.isEmpty ? n : nil
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Show the times", isOn: $options.times).accessibilityIdentifier("send-times")
                    Toggle("Show taste tests + pH", isOn: $options.tasting).accessibilityIdentifier("send-tasting")
                    Toggle("Show my name", isOn: $options.name).accessibilityIdentifier("send-name")
                } footer: {
                    Text(store.data.settings.activePerson.isEmpty
                         ? "Your name comes from Settings › People."
                         : "The top says “From \(store.data.settings.activePerson)'s kitchen”.").font(.caption)
                }
                Section {
                    HStack(spacing: Theme.gap) {
                        sendButton("Send as PDF", url: pdf, primary: true, id: "send-pdf")
                        sendButton("Send as web page", url: page, primary: false, id: "send-page")
                    }
                    .buttonStyle(.plain)
                    if making { Text("Making the files…").font(.caption).foregroundStyle(Theme.muted) }
                    if !problem.isEmpty { Text(problem).font(.caption).foregroundStyle(Theme.problem).accessibilityIdentifier("send-problem") }
                } footer: {
                    Text("PDF: opens on any phone and prints on A4. Web page: one file with the pictures inside — it opens in the phone's browser, no app needed.")
                        .font(.caption)
                }
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden).background(Theme.bg)
            .navigationTitle("Send to a friend")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }.keyboardShortcut(.cancelAction).accessibilityIdentifier("send-done")
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 480, minHeight: 360)
        #endif
        .task(id: options) { await make() }
    }

    @ViewBuilder private func sendButton(_ title: String, url: URL?, primary: Bool, id: String) -> some View {
        let label = Text(title).font(.headline)
            .foregroundStyle(primary ? Color.white : Area.recipes.color)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(primary ? Area.recipes.color : Area.recipes.color.opacity(0.14),
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        if let url {
            ShareLink(item: url, subject: Text(recipe.title), message: Text(recipe.title)) { label }
                .accessibilityIdentifier(id)
        } else {
            label.opacity(0.5).accessibilityIdentifier(id)
        }
    }

    /// Makes both files for the current switches. A failure says why (never silent).
    @MainActor private func make() async {
        making = true; problem = ""; pdf = nil; page = nil
        let r = recipe, o = options, a = author
        let photo: (String) -> Data? = { name in try? Data(contentsOf: store.photoURL(name)) }
        do { page = try RecipeExport.webPageFile(r, options: o, author: a, photo: photo) }
        catch { problem = "The web page could not be made: \(error.localizedDescription)" }
        do { pdf = try await RecipeExport.pdfFile(r, options: o, author: a, photo: photo) }
        catch { problem = "The PDF could not be made: \(error.localizedDescription)" }
        making = false
    }
}
