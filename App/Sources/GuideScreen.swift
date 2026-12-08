import SwiftUI

/// Settings › How it works: one card per part of `GuideContent.sections` (title, picture, short lines).
/// A tap on a picture opens it bigger: a sheet on iPhone, the whole screen on iPad (a sheet there is only a small
/// form), a large sheet on the Mac.
struct GuideScreen: View {
    @State private var viewing: GuideSection?
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    #endif

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.gap * 1.5) {
                // 7.2.1: the first line opens the course (a practice screen in the browser).
                Link("Course: learn it with a practice screen", destination: URL(string: "https://claude.ai/artifact/UYUhghCW7xmcPpU9xtuCVs")!)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Area.settings.color)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("guide-course")
                ForEach(GuideContent.sections) { s in
                    GuidePartView(section: s) { viewing = $0 }
                }
            }
            .page()
        }
        .background(Theme.bg)
        .navigationTitle("How it works")
        .accessibilityIdentifier("guide-screen")
        #if os(iOS)
        .sheet(item: sheetItem) { GuideViewerView(section: $0) }
        .fullScreenCover(item: coverItem) { GuideViewerView(section: $0) }
        #else
        .sheet(item: $viewing) { GuideViewerView(section: $0) }
        #endif
    }

    #if os(iOS)
    private var sheetItem: Binding<GuideSection?> {
        Binding(get: { sizeClass == .regular ? nil : viewing }, set: { viewing = $0 })
    }
    private var coverItem: Binding<GuideSection?> {
        Binding(get: { sizeClass == .regular ? viewing : nil }, set: { viewing = $0 })
    }
    #endif
}
