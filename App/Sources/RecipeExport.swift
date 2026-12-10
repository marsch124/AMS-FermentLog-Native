import Foundation
import ImageIO
import UniformTypeIdentifiers
import WebKit
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

/// What goes into the recipe for a friend.
struct FriendOptions: Equatable { var times = true; var tasting = true; var name = true }

/// A recipe as a PDF or a single self-contained web page (pictures inside as base64).
enum RecipeExport {
    // MARK: Page

    static func html(_ r: Recipe, options: FriendOptions, author: String?, photo: (String) -> Data?) -> String {
        page(r, options: options, author: author, photo: photo)
    }

    static func webPageFile(_ r: Recipe, options: FriendOptions, author: String?, photo: (String) -> Data?) throws -> URL {
        let text = html(r, options: options, author: author, photo: photo)
        let url = try freshFolder().appendingPathComponent(fileName(r.title) + ".html")
        try Data(text.utf8).write(to: url, options: .atomic)
        return url
    }

    // MARK: Pieces

    private static func esc(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&#39;")
    }

    private static func fileName(_ title: String) -> String {
        let bad = CharacterSet(charactersIn: "/\\:?*\"<>|%\n\r\t")
        let t = title.components(separatedBy: bad).joined(separator: " ").trimmingCharacters(in: .whitespaces)
        return t.isEmpty ? "Recipe" : String(t.prefix(80))
    }

    private static func freshFolder() throws -> URL {
        let u = FileManager.default.temporaryDirectory.appendingPathComponent("RecipeExport-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }

    /// Picture bytes shrunk to 1200 px on the long side, JPEG 0.75, as a data: URL.
    static func dataURL(_ data: Data) -> String? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 1200, kCGImageSourceShouldCacheImmediately: true]
        guard let img = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else { return nil }
        let out = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(out, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dest, img, [kCGImageDestinationLossyCompressionQuality: 0.75] as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { return nil }
        return "data:image/jpeg;base64," + (out as Data).base64EncodedString()
    }

    private static func img(_ name: String, _ cls: String, _ photo: (String) -> Data?) -> String {
        guard let d = photo(name), let u = dataURL(d) else { return "" }
        return "<img class=\"\(cls)\" src=\"\(u)\" alt=\"\">"
    }

    private static func page(_ r: Recipe, options o: FriendOptions, author: String?, photo: (String) -> Data?) -> String {
        let title = r.title.trimmingCharacters(in: .whitespaces).isEmpty ? "Recipe" : r.title
        var body = ""
        let by: String = {
            guard o.name, let a = author?.trimmingCharacters(in: .whitespaces), !a.isEmpty else { return "" }
            return "From \(esc(a))’s kitchen"
        }()
        var cover = ""
        for n in r.photos { let c = img(n, "cv", photo); if !c.isEmpty { cover = c; break } }
        let desc = r.description.trimmingCharacters(in: .whitespacesAndNewlines)

        body += "<div class=\"cover\(cover.isEmpty ? " nocover" : "")\">\(cover)<div class=\"t\"><h1>\(esc(title))</h1>"
        if !by.isEmpty { body += "<p class=\"by\">\(by)</p>" }
        body += "</div></div>"

        var facts: [(String, String)] = []
        if !r.makes.isEmpty { facts.append((r.makes, "makes")) }
        if o.times, !r.activeTime.isEmpty { facts.append((r.activeTime, "hands-on")) }
        if o.times, !r.totalTime.isEmpty { facts.append((r.totalTime, "fermenting")) }
        if !r.salt.isEmpty { facts.append((r.salt, "salt")) }
        if !facts.isEmpty {
            body += "<div class=\"facts\">" + facts.map { "<div class=\"f\"><b>\(esc($0.0))</b><span>\($0.1)</span></div>" }.joined() + "</div>"
        }
        if !desc.isEmpty { body += "<p class=\"desc\">\(esc(desc))</p>" }

        let ing = r.ingredients.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        if !ing.isEmpty {
            body += "<div class=\"sec ing\"><h2>Ingredients</h2>"
            for l in ing {
                if let p = Human.amount(l) { body += "<div><span>\(esc(p.rest))</span><em>\(esc(p.amount))</em></div>" }
                else { body += "<div><span>\(esc(l))</span></div>" }
            }
            body += "</div>"
        }
        let eq = r.equipment.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        if !eq.isEmpty { body += "<div class=\"sec\"><h2>Equipment</h2><p class=\"eq\">\(esc(eq.joined(separator: " · ")))</p></div>" }

        if !r.steps.isEmpty {
            body += "<div class=\"sec\"><h2>Method</h2>"
            for (i, s) in r.steps.enumerated() {
                body += "<div class=\"step\"><div class=\"n\">\(i + 1)</div><div class=\"sb\">"
                if !s.title.isEmpty { body += "<h3>\(esc(s.title))</h3>" }
                if !s.detail.isEmpty { body += "<p>\(esc(s.detail).replacingOccurrences(of: "\n", with: "<br>"))</p>" }
                if o.times, !s.time.isEmpty { body += "<span class=\"tm\">\(esc(s.time))</span>" }
                let pics = s.photos.map { img($0, "ph", photo) }.filter { !$0.isEmpty }
                if !pics.isEmpty { body += "<div class=\"pics\">" + pics.joined() + "</div>" }
                body += "</div></div>"
            }
            body += "</div>"
        }

        let wf = r.whileFermenting.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        if o.tasting, !wf.isEmpty {
            body += "<div class=\"sec\"><h2>While it ferments</h2><div class=\"track\">"
            for l in wf {
                let taste = l.contains("“") || l.contains("pH")
                body += "<div class=\"ev\(taste ? " t" : "")\">\(eventLine(l))</div>"
            }
            body += "</div></div>"
        }
        let st = r.storage.trimmingCharacters(in: .whitespacesAndNewlines)
        if !st.isEmpty { body += "<div class=\"sec\"><h2>Storage</h2><p class=\"eq\">\(esc(st))</p></div>" }
        let tips = r.tips.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        if !tips.isEmpty { body += "<div class=\"tip\"><h2>Tips</h2><ul>" + tips.map { "<li>\(esc($0))</li>" }.joined() + "</ul></div>" }
        body += "<div class=\"foot\">Made with AMS FermentLog</div>"

        return """
        <!DOCTYPE html>
        <html lang="en"><head><meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <meta name="color-scheme" content="light dark">
        <title>\(esc(title))</title>
        <style>\(css)</style></head><body><main class="page">\(body)</main></body></html>
        """
    }

    /// "Day 5 · tangy, still crunchy · pH 4.1": the first part (up to " · ") is bold, the rest muted.
    private static func eventLine(_ l: String) -> String {
        if let r = l.range(of: " · ") {
            return "<b>\(esc(String(l[..<r.lowerBound])))</b> <span>\(esc(String(l[r.upperBound...])))</span>"
        }
        return "<span>\(esc(l))</span>"
    }

    private static let css = """
    :root{--p:#7a4cc2;--p2:#efe7fb;--ink:#1d1b20;--mut:#6d6873;--line:#e7e2ee;--gold:#b7791f;--green:#2f8f4e;--bg:#fbf9fd;--tipbg:#fdf6e7;--rail:#d8cdea}
    @media (prefers-color-scheme: dark){:root{--p:#b48df0;--p2:#2c2340;--ink:#f1eef5;--mut:#a59fae;--line:#3a3445;--gold:#e3b04b;--green:#5fcf84;--bg:#16131b;--tipbg:#2d2616;--rail:#4a3d66}}
    *{box-sizing:border-box;margin:0;padding:0}
    html{-webkit-text-size-adjust:100%}
    body{font-family:-apple-system,"SF Pro Text",system-ui,sans-serif;background:var(--bg);color:var(--ink);line-height:1.35}
    .page{max-width:640px;margin:0 auto;padding-bottom:8px}
    .cover{position:relative;min-height:120px;background-color:#7a4cc2;background-image:linear-gradient(160deg,#9a78d4,#5b3a96);overflow:hidden}
    .cover .cv{display:block;width:100%;height:auto;max-height:340px;object-fit:cover}
    .cover:after{content:"";position:absolute;inset:0;background:linear-gradient(180deg,transparent 40%,rgba(0,0,0,.55));pointer-events:none}
    .cover.nocover{min-height:150px}
    .cover .t{position:absolute;left:18px;right:18px;bottom:16px;color:#fff;z-index:1}
    .cover h1{font:700 30px/1.1 "New York","Iowan Old Style",Georgia,serif}
    .cover .by{font-size:13px;opacity:.92;margin-top:4px}
    .facts{display:grid;grid-template-columns:repeat(auto-fit,minmax(70px,1fr));gap:6px;padding:12px 14px 4px}
    .f{background:var(--p2);border-radius:12px;padding:7px 6px;text-align:center}
    .f b{display:block;font-size:15px;color:var(--p)}
    .f span{font-size:10.5px;color:var(--mut)}
    .desc{padding:10px 16px 0;font-size:14.5px;color:var(--mut)}
    .sec{padding:14px 16px 4px}
    h2{font:700 13px -apple-system,system-ui,sans-serif;letter-spacing:1px;text-transform:uppercase;color:var(--p);margin-bottom:6px}
    .ing div{display:flex;justify-content:space-between;gap:12px;font-size:14.5px;padding:5px 0;border-bottom:1px solid var(--line)}
    .ing em{font-style:normal;color:var(--mut);font-variant-numeric:tabular-nums;text-align:right;white-space:nowrap}
    .eq{font-size:14px;color:var(--ink)}
    .step{display:flex;gap:10px;padding:9px 0;border-bottom:1px solid var(--line);break-inside:avoid;page-break-inside:avoid}
    .n{flex:none;width:26px;height:26px;border-radius:50%;background:var(--p);color:#fff;font:700 13px/26px -apple-system,system-ui,sans-serif;text-align:center}
    .sb{flex:1;min-width:0}
    .step h3{font-size:15px;font-weight:600}
    .step p{font-size:13.5px;color:var(--mut);margin-top:2px}
    .tm{display:inline-block;font-size:11px;font-weight:600;color:var(--p);background:var(--p2);border-radius:8px;padding:1px 7px;margin-top:4px}
    .pics{display:flex;flex-wrap:wrap;gap:6px;margin-top:6px}
    .ph{display:block;max-width:100%;max-height:260px;border-radius:12px;object-fit:cover;flex:1 1 140px;min-width:0;width:100%}
    .pics .ph:nth-child(n+2){width:calc(50% - 3px);flex:1 1 40%}
    .track{position:relative;padding-left:18px}
    .track:before{content:"";position:absolute;left:5px;top:6px;bottom:6px;width:2px;background:var(--rail)}
    .ev{position:relative;font-size:13.5px;padding:4px 0}
    .ev:before{content:"";position:absolute;left:-17px;top:8px;width:10px;height:10px;border-radius:50%;background:var(--p)}
    .ev.t:before{background:var(--bg);border:2px solid var(--green);width:10px;height:10px}
    .ev b{color:var(--ink)} .ev span{color:var(--mut)}
    .tip{margin:14px 16px 10px;background:var(--tipbg);border-radius:14px;padding:10px 12px;font-size:13.5px;break-inside:avoid}
    .tip h2{color:var(--gold)}
    .tip li{margin:3px 0 3px 16px}
    .foot{text-align:center;font-size:11px;color:var(--mut);padding:14px 0 20px}
    @media print{
      :root{--p:#7a4cc2;--p2:#efe7fb;--ink:#1d1b20;--mut:#6d6873;--line:#e7e2ee;--gold:#b7791f;--green:#2f8f4e;--bg:#fff;--tipbg:#fdf6e7;--rail:#d8cdea}
      *{-webkit-print-color-adjust:exact;print-color-adjust:exact}
      body{background:#fff}
      .page{max-width:none}
      .cover{border-radius:14px;background-image:none}
      .cover:after{display:none}
      .cover .t{text-shadow:0 1px 6px rgba(0,0,0,.9),0 0 2px rgba(0,0,0,.9)}
      .cover .cv{max-height:260pt}
      .ph{max-height:150pt}
      .sec{break-inside:auto}
      h2{break-after:avoid}
      .ev,.ing div{break-inside:avoid}
    }
    """

    // MARK: PDF

    @MainActor static func pdfFile(_ r: Recipe, options: FriendOptions, author: String?, photo: (String) -> Data?) async throws -> URL {
        let text = html(r, options: options, author: author, photo: photo)
        let url = try freshFolder().appendingPathComponent(fileName(r.title) + ".pdf")
        let data = try await PDFMaker().make(html: text, to: url)
        if !data.isEmpty { try data.write(to: url, options: .atomic) }
        return url
    }

    enum ExportError: Error { case failed }
}

// MARK: - WebKit rendering

@MainActor
private final class PDFMaker: NSObject, WKNavigationDelegate {
    private var web: WKWebView?
    private var cont: CheckedContinuation<Void, Error>?
    #if os(macOS)
    private var window: NSWindow?
    #else
    private var window: UIWindow?
    #endif

    func make(html: String, to url: URL) async throws -> Data {
        let config = WKWebViewConfiguration()
        #if os(macOS)
        let frame = NSRect(x: 0, y: 0, width: 595, height: 842)
        let w = WKWebView(frame: frame, configuration: config)
        let win = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: true)
        win.contentView = w
        win.setFrameOrigin(NSPoint(x: -20000, y: -20000))
        window = win
        #else
        let w = WKWebView(frame: CGRect(x: 0, y: 0, width: 595, height: 842), configuration: config)
        w.isOpaque = false
        #endif
        w.navigationDelegate = self
        web = w
        defer { web = nil; window = nil }
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
            cont = c
            w.loadHTMLString(html, baseURL: nil)
        }
        // let images decode and layout settle
        try? await Task.sleep(nanoseconds: 400_000_000)
        #if os(macOS)
        return try await printMac(w, url: url)
        #else
        return printiOS(w)
        #endif
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { cont?.resume(); cont = nil }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { cont?.resume(throwing: error); cont = nil }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { cont?.resume(throwing: error); cont = nil }

    #if os(macOS)
    private func printMac(_ w: WKWebView, url: URL) async throws -> Data {
        let info = NSPrintInfo()
        info.paperSize = NSSize(width: 595, height: 842)
        info.topMargin = 36; info.bottomMargin = 36; info.leftMargin = 36; info.rightMargin = 36
        info.jobDisposition = .save
        info.dictionary()[NSPrintInfo.AttributeKey.jobSavingURL] = url
        info.isHorizontallyCentered = false; info.isVerticallyCentered = false
        info.horizontalPagination = .fit; info.verticalPagination = .automatic
        let op = w.printOperation(with: info)
        op.showsPrintPanel = false
        op.showsProgressPanel = false
        op.view?.frame = NSRect(x: 0, y: 0, width: 595 - 72, height: 842 - 72)
        let done = await withCheckedContinuation { (c: CheckedContinuation<Bool, Never>) in
            op.runModal(for: window ?? NSWindow(), delegate: PrintDone.shared.set(c), didRun: #selector(PrintDone.run(_:success:contextInfo:)), contextInfo: nil)
        }
        guard done, FileManager.default.fileExists(atPath: url.path) else { throw RecipeExport.ExportError.failed }
        return Data()
    }
    #else
    private func printiOS(_ w: WKWebView) -> Data {
        let renderer = UIPrintPageRenderer()
        renderer.addPrintFormatter(w.viewPrintFormatter(), startingAtPageAt: 0)
        let paper = CGRect(x: 0, y: 0, width: 595, height: 842)
        let printable = paper.insetBy(dx: 36, dy: 36)
        renderer.setValue(NSValue(cgRect: paper), forKey: "paperRect")
        renderer.setValue(NSValue(cgRect: printable), forKey: "printableRect")
        let data = NSMutableData()
        UIGraphicsBeginPDFContextToData(data, paper, nil)
        renderer.prepare(forDrawingPages: NSRange(location: 0, length: renderer.numberOfPages))
        let bounds = UIGraphicsGetPDFContextBounds()
        for i in 0..<renderer.numberOfPages {
            UIGraphicsBeginPDFPage()
            renderer.drawPage(at: i, in: bounds)
        }
        UIGraphicsEndPDFContext()
        return data as Data
    }
    #endif
}

#if os(macOS)
private final class PrintDone: NSObject {
    static let shared = PrintDone()
    private var c: CheckedContinuation<Bool, Never>?
    func set(_ c: CheckedContinuation<Bool, Never>) -> PrintDone { self.c = c; return self }
    @objc func run(_ op: NSPrintOperation, success: Bool, contextInfo: UnsafeMutableRawPointer?) { c?.resume(returning: success); c = nil }
}
#endif
