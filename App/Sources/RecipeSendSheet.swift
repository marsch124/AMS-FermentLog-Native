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
    /// 7.4: the iCloud link for the PDF, made when he taps Make a link.
    @State private var link: URL?
    @State private var linkBusy = false
    @State private var linkStatus = ""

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
                    linkRow
                    if making { Text("Making the files…").font(.caption).foregroundStyle(Theme.muted) }
                    if !problem.isEmpty { Text(problem).font(.caption).foregroundStyle(Theme.problem).accessibilityIdentifier("send-problem") }
                } footer: {
                    Text("PDF: opens on any phone and prints on A4. Web page: one file with the pictures inside — it opens in the phone's browser, no app needed. Link: the PDF goes into this app's folder in your iCloud Drive; your friend taps the link to get it.")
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

    /// 7.4: Make a link → (iCloud takes the PDF) → Send the link.
    @ViewBuilder private var linkRow: some View {
        let label = { (t: String) in
            Text(t).font(.headline).foregroundStyle(Area.recipes.color)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(Area.recipes.color.opacity(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        if let link {
            ShareLink(item: link, subject: Text(recipe.title), message: Text(recipe.title)) { label("Send the link") }
                .buttonStyle(.plain).accessibilityIdentifier("send-link")
        } else {
            Button { makeLink() } label: { label(linkBusy ? "Making the link…" : "Make a link") }
                .buttonStyle(.plain).disabled(linkBusy || pdf == nil).accessibilityIdentifier("send-make-link")
        }
        if !linkStatus.isEmpty {
            Text(linkStatus).font(.caption).foregroundStyle(linkBusy ? Theme.muted : Theme.problem).accessibilityIdentifier("send-link-status")
        }
    }

    @MainActor private func makeLink() {
        guard let pdf else { return }
        linkBusy = true; linkStatus = "Putting the recipe in iCloud…"
        Task {
            do {
                link = try await RecipeLink.make(from: pdf, title: recipe.title) { s in Task { @MainActor in linkStatus = s } }
                linkStatus = ""
            } catch { linkStatus = error.localizedDescription }
            linkBusy = false
        }
    }

    /// Makes both files for the current switches. A failure says why (never silent).
    @MainActor private func make() async {
        making = true; problem = ""; pdf = nil; page = nil; link = nil
        let r = recipe, o = options, a = author
        let photo: (String) -> Data? = { name in try? Data(contentsOf: store.photoURL(name)) }
        do { page = try RecipeExport.webPageFile(r, options: o, author: a, photo: photo) }
        catch { problem = "The web page could not be made: \(error.localizedDescription)" }
        do { pdf = try await RecipeExport.pdfFile(r, options: o, author: a, photo: photo) }
        catch { problem = "The PDF could not be made: \(error.localizedDescription)" }
        making = false
    }
}

/// 7.4: a link a friend can tap. The PDF is copied into this app's folder in iCloud Drive ("Sent recipes"),
/// and once iCloud has it, Apple gives a download link for it. No new account; it costs nothing.
@MainActor enum RecipeLink {
    enum Problem: LocalizedError {
        case noICloud, notUploaded
        var errorDescription: String? {
            switch self {
            case .noICloud: "This device is not signed in to iCloud Drive, so no link can be made. Send the PDF instead."
            case .notUploaded: "iCloud has not taken the recipe yet — is there internet? Try again in a minute, or send the PDF."
            }
        }
    }

    static func make(from pdf: URL, title: String, status: @escaping (String) -> Void) async throws -> URL {
        let fm = FileManager.default
        guard let cloud = fm.url(forUbiquityContainerIdentifier: Store.containerID) else { throw Problem.noICloud }
        let dir = cloud.appendingPathComponent("Documents", isDirectory: true).appendingPathComponent("Sent recipes", isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let name = title.components(separatedBy: CharacterSet(charactersIn: "/\\:?*\"<>|")).joined(separator: "-")
        let dest = dir.appendingPathComponent((name.isEmpty ? "Recipe" : name) + ".pdf")
        if fm.fileExists(atPath: dest.path) { try fm.removeItem(at: dest) }
        try fm.copyItem(at: pdf, to: dest)
        var uploaded = false
        for second in 0..<90 {   // iCloud usually takes a small PDF within seconds
            var u = dest
            u.removeAllCachedResourceValues()
            if (try? u.resourceValues(forKeys: [.ubiquitousItemIsUploadedKey]))?.ubiquitousItemIsUploaded == true { uploaded = true; break }
            if second > 0 { status("Waiting for iCloud to take the recipe… \(second) s") }
            try await Task.sleep(nanoseconds: 1_000_000_000)
        }
        guard uploaded else { throw Problem.notUploaded }
        var expires: NSDate?
        return try fm.url(forPublishingUbiquitousItemAt: dest, expiration: &expires)
    }
}
