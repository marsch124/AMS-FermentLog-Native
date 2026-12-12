import SwiftUI
#if os(iOS)
import UIKit
#else
import AppKit
#endif

/// Pick 7: the jar's Timeline pictures as a full-screen flip book, day 1 to today.
struct FlipBookScreen: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    let batch: Batch
    @State private var index = 0
    @State private var playing = true
    @State private var seconds = 0.8
    @State private var exporting = false
    @State private var exported: URL?
    @State private var exportFailed = false

    private var frames: [FlipBookFrame] { Logic.flipBookFrames(batch) }

    var body: some View {
        let frames = self.frames
        NavigationStack {
            Group {
                if frames.count < 2 {
                    Text("Take a picture on two or more days to see the jar change.")
                        .font(.body).multilineTextAlignment(.center).foregroundStyle(Theme.muted)
                        .padding(24).frame(maxWidth: .infinity, maxHeight: .infinity)
                        .accessibilityIdentifier("flipbook-empty")
                } else {
                    player(frames)
                }
            }
            .background(Theme.bg)
            .navigationTitle("Flip book")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .keyboardShortcut(.cancelAction)
                        .accessibilityIdentifier("flipbook-done")
                }
                if frames.count >= 2 {
                    ToolbarItem(placement: .primaryAction) { shareItem(frames) }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 560, idealWidth: 760, minHeight: 640, idealHeight: 820)
        #endif
        .task(id: PlayKey(playing: playing, seconds: seconds, count: frames.count)) {
            guard playing, frames.count >= 2 else { return }
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
                if Task.isCancelled { return }
                if index >= frames.count - 1 { playing = false; return }
                index += 1
            }
        }
        .onChange(of: seconds) { exported = nil }
    }

    private struct PlayKey: Hashable { var playing: Bool; var seconds: Double; var count: Int }

    private func player(_ frames: [FlipBookFrame]) -> some View {
        let i = min(max(0, index), frames.count - 1)
        let f = frames[i]
        return VStack(spacing: Theme.gap) {
            PhotoImage(url: store.photoURL(f.name), contentMode: .fit, backdrop: batch.color.opacity(0.22))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay(alignment: .bottomLeading) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(f.caption).font(.subheadline.weight(.semibold))
                            .accessibilityIdentifier("flipbook-caption")
                        if !f.words.isEmpty { Text(f.words).font(.caption) }
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10).padding(.vertical, 6)
                    .background(.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .padding(8)
                }
                .clipShape(RoundedRectangle(cornerRadius: Look.tileRadius, style: .continuous))
                .accessibilityLabel("Picture \(i + 1) of \(frames.count)")
                .accessibilityIdentifier("flipbook-picture")
            HStack(spacing: 10) {
                Button {
                    if !playing && index >= frames.count - 1 { index = 0 }
                    playing.toggle()
                } label: {
                    Label(playing ? "Pause" : "Play", systemImage: playing ? "pause.fill" : "play.fill")
                }
                .buttonStyle(FlipFillStyle(color: batch.color))
                .accessibilityIdentifier("flipbook-play")
                Picker("Speed", selection: $seconds) {
                    Text("0.5 s").tag(0.5); Text("0.8 s").tag(0.8); Text("1.5 s").tag(1.5)
                }
                .pickerStyle(.segmented).labelsHidden().frame(maxWidth: 200)
                .accessibilityIdentifier("flipbook-speed")
                Spacer(minLength: 0)
                Text("\(i + 1) of \(frames.count)").font(.caption).foregroundStyle(Theme.muted).monospacedDigit()
            }
            Slider(value: Binding(get: { Double(i) }, set: { index = Int($0.rounded()); playing = false }),
                   in: 0...Double(frames.count - 1), step: 1)
                .tint(batch.color)
                .accessibilityIdentifier("flipbook-slider")
        }
        .padding(Theme.gap + 4)
    }

    @ViewBuilder private func shareItem(_ frames: [FlipBookFrame]) -> some View {
        if exporting {
            ProgressView().controlSize(.small).accessibilityIdentifier("flipbook-exporting")
        } else if let exported {
            ShareLink(item: exported) { Label("Share video", systemImage: "square.and.arrow.up") }
                .accessibilityIdentifier("flipbook-share")
        } else {
            Button { makeVideo(frames) } label: { Label(exportFailed ? "Try again" : "Share", systemImage: "square.and.arrow.up") }
                .accessibilityIdentifier("flipbook-make-video")
        }
    }

    private func makeVideo(_ frames: [FlipBookFrame]) {
        exporting = true; exportFailed = false
        let urls = frames.map { store.photoURL($0.name) }
        let bg = cgColor(batch.color), secs = seconds, title = batch.title
        Task {
            do { exported = try await FlipBookExport.make(frames: frames, urls: urls, seconds: secs, background: bg, name: title) }
            catch { exportFailed = true; store.showToast("The video could not be made.") }
            exporting = false
        }
    }

    private func cgColor(_ c: Color) -> CGColor {
        #if os(iOS)
        UIColor(c).cgColor
        #else
        NSColor(c).cgColor
        #endif
    }
}

/// The jar's own colour as a full-colour button with white words.
struct FlipFillStyle: ButtonStyle {
    var color: Color
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold)).foregroundStyle(.white)
            .padding(.horizontal, 14).padding(.vertical, 8).frame(minHeight: 36)
            .background(color, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .opacity(configuration.isPressed ? 0.85 : 1)
    }
}

extension View {
    /// Opens the flip book: full screen on iPhone and iPad, a large sheet on the Mac.
    func flipBook(isPresented: Binding<Bool>, batch: Batch) -> some View {
        #if os(iOS)
        fullScreenCover(isPresented: isPresented) { FlipBookScreen(batch: batch) }
        #else
        sheet(isPresented: isPresented) { FlipBookScreen(batch: batch) }
        #endif
    }
}

/// Pick 7: a small button for a jar's page — plays the flip book.
struct FlipBookButton: View {
    let batch: Batch
    @State private var open = false
    var body: some View {
        Button { open = true } label: { Label("Play flip book", systemImage: "play.rectangle") }
            .buttonStyle(QuietButtonStyle(area: .jars, color: batch.color))
            .accessibilityIdentifier("jar-flipbook")
            .flipBook(isPresented: $open, batch: batch)
    }
}
