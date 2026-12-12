import Foundation
import AVFoundation
import CoreGraphics
import CoreText
import ImageIO

/// Pick 7: writes the flip book as a short square .mp4 (1080 px, picture fitted on the jar's colour, caption drawn in).
enum FlipBookExport {
    static let side = 1080

    struct Slide { var image: CGImage?; var caption: String; var words: String }

    static func write(slides: [Slide], seconds: Double, background: CGColor, to url: URL) async throws {
        try? FileManager.default.removeItem(at: url)
        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: side, AVVideoHeightKey: side,
        ])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: side, kCVPixelBufferHeightKey as String: side,
        ])
        writer.add(input)
        guard writer.startWriting() else { throw writer.error ?? CocoaError(.fileWriteUnknown) }
        writer.startSession(atSourceTime: .zero)
        let scale: Int32 = 600
        let step = CMTime(value: CMTimeValue(seconds * Double(scale)), timescale: scale)
        for (i, s) in slides.enumerated() {
            while !input.isReadyForMoreMediaData { try await Task.sleep(nanoseconds: 10_000_000) }
            guard let pool = adaptor.pixelBufferPool else { throw CocoaError(.fileWriteUnknown) }
            var pb: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pb)
            guard let buffer = pb else { throw CocoaError(.fileWriteUnknown) }
            draw(s, into: buffer, background: background)
            let t = CMTime(value: step.value * CMTimeValue(i), timescale: scale)
            if !adaptor.append(buffer, withPresentationTime: t) { throw writer.error ?? CocoaError(.fileWriteUnknown) }
            if i == slides.count - 1 {          // hold the last picture for its full time
                while !input.isReadyForMoreMediaData { try await Task.sleep(nanoseconds: 10_000_000) }
                _ = adaptor.append(buffer, withPresentationTime: CMTime(value: step.value * CMTimeValue(i + 1), timescale: scale))
            }
        }
        input.markAsFinished()
        await writer.finishWriting()
        if writer.status != .completed { throw writer.error ?? CocoaError(.fileWriteUnknown) }
    }

    private static func draw(_ s: Slide, into buffer: CVPixelBuffer, background: CGColor) {
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        guard let ctx = CGContext(data: CVPixelBufferGetBaseAddress(buffer), width: side, height: side, bitsPerComponent: 8,
                                  bytesPerRow: CVPixelBufferGetBytesPerRow(buffer), space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return }
        let full = CGRect(x: 0, y: 0, width: side, height: side)
        ctx.setFillColor(background); ctx.fill(full)
        if let img = s.image {
            let w = CGFloat(img.width), h = CGFloat(img.height), k = min(CGFloat(side) / w, CGFloat(side) / h)
            ctx.draw(img, in: CGRect(x: (CGFloat(side) - w * k) / 2, y: (CGFloat(side) - h * k) / 2, width: w * k, height: h * k))
        }
        // Caption on a dark strip along the bottom.
        let lines = [s.caption, s.words].filter { !$0.isEmpty }
        guard !lines.isEmpty else { return }
        let strip = CGFloat(lines.count == 1 ? 96 : 150)
        ctx.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 0.55))
        ctx.fill(CGRect(x: 0, y: 0, width: CGFloat(side), height: strip))
        var y = strip - 62
        for (n, line) in lines.enumerated() {
            let size: CGFloat = n == 0 ? 44 : 34
            let font = CTFontCreateWithName((n == 0 ? "Helvetica-Bold" : "Helvetica") as CFString, size, nil)
            let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: CGColor(red: 1, green: 1, blue: 1, alpha: 1)]
            let ctLine = CTLineCreateWithAttributedString(NSAttributedString(string: line, attributes: attrs))
            ctx.textPosition = CGPoint(x: 36, y: y)
            CTLineDraw(ctLine, ctx)
            y -= 48
        }
    }

    /// Loads the pictures (off the main thread) and writes the video to a temporary file.
    static func make(frames: [FlipBookFrame], urls: [URL], seconds: Double, background: CGColor, name: String) async throws -> URL {
        var slides: [Slide] = []
        for (f, u) in zip(frames, urls) {
            slides.append(Slide(image: await PhotoCache.shared.image(for: u), caption: f.caption, words: f.words))
        }
        let safe = name.replacingOccurrences(of: "/", with: "-")
        let out = FileManager.default.temporaryDirectory.appendingPathComponent("\(safe) flip book.mp4")
        try await write(slides: slides, seconds: seconds, background: background, to: out)
        return out
    }
}
