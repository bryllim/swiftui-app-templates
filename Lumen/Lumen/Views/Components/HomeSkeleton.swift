import SwiftUI

/// Today before it has loaded: the disc in the middle, its neighbours at the edges, and
/// bars where the words go. Shown as rows when that is how today is being looked at.
struct HomeSkeleton: View {
    var isList: Bool

    @Environment(\.dynamicTypeSize) private var typeSize

    private var isListOnly: Bool { typeSize.isAccessibilitySize }

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 0) {
                VStack(alignment: .leading, spacing: 2) {
                    SkeletonBar("Thursday", .heading)
                    SkeletonBar("1 of 6 done", .caption)
                }
                Spacer(minLength: Metrics.small)
                if !isListOnly { SkeletonIcon(icon: isList ? .disc : .rows) }
                SkeletonIcon(icon: .plus)
            }
            .modifier(HomeHeaderInsets())
            if isList || isListOnly { rows } else { stage }
        }
    }

    private var stage: some View {
        GeometryReader { proxy in
            let layout = HomeLayout(size: proxy.size)
            ForEach(-1..<2) { page in
                SkeletonDisc(diameter: (layout.diameter * (page == 0 ? 1 : HomeLayout.neighbour)).rounded())
                    .position(layout.center(ofPage: page, at: 0))
            }
            VStack(spacing: 0) {
                SkeletonBar("Drink water", .display)
                SkeletonBar("5 of 8 glasses", .body).padding(.top, 8)
                HStack(spacing: 0) {
                    ForEach(0..<7) { _ in SkeletonDot(diameter: 6).frame(width: 38, height: 18) }
                }
                .padding(.top, 34)
            }
            .frame(maxWidth: .infinity)
            .offset(y: layout.captionTop)
        }
    }

    private var rows: some View {
        ScrollView {
            VStack(spacing: 0) {
                ForEach(0..<SkeletonBar.samples.count, id: \.self) { index in
                    if index > 0 { SkeletonLine().padding(.leading, Metrics.moon + Metrics.medium) }
                    row(SkeletonBar.samples[index])
                }
            }
            .padding(.horizontal, Metrics.margin)
            .padding(.top, Metrics.small)
            .padding(.bottom, Metrics.wide)
        }
        .scrollDisabled(true)
        .mask { EdgeFade() }
    }

    private func row(_ name: String) -> some View {
        HStack(spacing: Metrics.medium) {
            SkeletonDisc(diameter: Metrics.moon).frame(minHeight: Metrics.target)
            VStack(alignment: .leading, spacing: 3) {
                SkeletonBar(name, .heading)
                SkeletonBar("4 days in a row", .caption)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !isListOnly {
                HStack(spacing: 0) {
                    ForEach(0..<7) { _ in SkeletonDot(diameter: 3).frame(width: 11, height: 11) }
                }
            }
        }
        .padding(.vertical, 18)
    }
}

/// Shared by today's header and its skeleton, so the stage below starts at the same height.
struct HomeHeaderInsets: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(.leading, Metrics.margin)
            .padding(.trailing, Metrics.margin - 10)
            .padding(.vertical, Metrics.small)
    }
}
