import SwiftUI

/// Short explanation of a page, shown in the ⓘ popover. The guided tour starts from there.
struct FeatureGuide {
    struct Step {
        let symbol: String
        let title: String
        let text: String
    }

    let id: String
    let name: String
    let symbol: String
    let summary: String
    let steps: [Step]
    let tip: String

    static let routines = FeatureGuide(
        id: "routines",
        name: "Routines",
        symbol: "clock.badge.checkmark",
        summary: "A routine is a list of things Brisa does for you at a set time, like playing sounds, starting a focus session or showing a reminder.",
        steps: [
            Step(symbol: "clock", title: "Pick a time", text: "Choose the time of day and the days of the week."),
            Step(symbol: "list.bullet", title: "Add actions", text: "Play sounds, start focus or a break, set the volume, start a mode and more. Actions run in order."),
            Step(symbol: "checkmark.circle", title: "Let it run", text: "Routines run on their own while Brisa is open, including in the menu bar.")
        ],
        tip: "Not sure where to start? Use one of the templates and adjust it."
    )

    static let modes = FeatureGuide(
        id: "modes",
        name: "Modes",
        symbol: "rectangle.3.group",
        summary: "A mode is a workspace for studying, working or anything else. It opens your apps, arranges their windows and starts your sounds in one click.",
        steps: [
            Step(symbol: "square.grid.2x2", title: "Choose your apps", text: "Pick the apps the mode needs. Brisa opens them for you."),
            Step(symbol: "rectangle.split.2x1", title: "Arrange the windows", text: "Place the windows once and Brisa puts them back every time you start the mode."),
            Step(symbol: "moon", title: "Quiet distractions", text: "Hide or quit other apps while the mode runs, and choose what happens when it ends.")
        ],
        tip: "Arranging windows needs Accessibility access in System Settings → Privacy & Security."
    )
}

/// ⓘ button placed next to a page title. Shows the summary in a popover and starts the guided tour.
/// The tour also starts by itself the first time the page is opened.
struct GuideInfoButton: View {
    let guide: FeatureGuide
    let startTour: () -> Void
    @State private var showSummary = false
    @ObservedObject private var themeStore = BrisaThemeStore.shared

    private var seenKey: String { "didSeeTour.\(guide.id)" }

    var body: some View {
        Button { showSummary.toggle() } label: {
            Image(systemName: "info.circle").font(.system(size: 17, weight: .regular)).foregroundStyle(.secondary)
        }
        .buttonStyle(.plain)
        .help("What is this?")
        .accessibilityLabel("About \(guide.name)")
        .popover(isPresented: $showSummary, arrowEdge: .bottom) { summaryView }
        .onAppear {
            guard !UserDefaults.standard.bool(forKey: seenKey) else { return }
            UserDefaults.standard.set(true, forKey: seenKey)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { startTour() }
        }
    }

    private var summaryView: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label(guide.name, systemImage: guide.symbol).font(.headline).foregroundStyle(accent)
            Text(guide.summary).font(.callout).fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 10) {
                ForEach(Array(guide.steps.enumerated()), id: \.offset) { index, step in
                    HStack(alignment: .top, spacing: 10) {
                        Text("\(index + 1)").font(.caption.weight(.bold)).foregroundStyle(onAccent)
                            .frame(width: 20, height: 20).background(accent, in: Circle())
                        VStack(alignment: .leading, spacing: 2) {
                            Text(step.title).font(.callout.weight(.semibold))
                            Text(step.text).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
            Text(guide.tip).font(.caption).foregroundStyle(.tertiary).fixedSize(horizontal: false, vertical: true)
            Button {
                showSummary = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { startTour() }
            } label: { Label("Take the guided tour", systemImage: "play.circle") }
                .buttonStyle(.plain).font(.caption.weight(.semibold)).foregroundStyle(accent)
        }
        .padding(18).frame(width: 330)
        .preferredColorScheme(themeStore.current.scheme).tint(accent)
    }
}

/// Small button for the editors that restarts their tour.
struct TourButton: View {
    let action: () -> Void
    var body: some View {
        Button(action: action) { Label("Tour", systemImage: "questionmark.circle").font(.system(size: 12, weight: .medium)) }
            .buttonStyle(.plain).foregroundStyle(.secondary).help("Take the guided tour")
    }
}

// MARK: - Guided tour

/// One stop of a tour. `target` is the id given with `.tourTarget`; with no target the bubble is centred.
struct TourStep {
    let target: String?
    let symbol: String
    let title: String
    let text: String
}

struct TourTargetKey: PreferenceKey {
    static var defaultValue: [String: Anchor<CGRect>] = [:]
    static func reduce(value: inout [String: Anchor<CGRect>], nextValue: () -> [String: Anchor<CGRect>]) {
        value.merge(nextValue()) { $1 }
    }
}

extension View {
    /// Marks a view as something a tour can point at.
    func tourTarget(_ id: String, enabled: Bool = true) -> some View {
        anchorPreference(key: TourTargetKey.self, value: .bounds) { enabled ? [id: $0] : [:] }
    }

    /// Dims the view and walks through `steps`, highlighting one target at a time.
    /// `index` is the current step (nil when no tour is running); `onFinish(true)` fires when the last step is completed, `false` on skip.
    func tour(steps: [TourStep], index: Binding<Int?>, finishTitle: String = "Done", onFinish: @escaping (Bool) -> Void = { _ in }) -> some View {
        overlayPreferenceValue(TourTargetKey.self) { anchors in
            if let i = index.wrappedValue, steps.indices.contains(i) {
                TourOverlay(steps: steps, current: i, anchors: anchors, index: index, finishTitle: finishTitle, onFinish: onFinish)
                    .transition(.opacity)
            }
        }
    }
}

private struct TourOverlay: View {
    let steps: [TourStep]
    let current: Int
    let anchors: [String: Anchor<CGRect>]
    @Binding var index: Int?
    let finishTitle: String
    let onFinish: (Bool) -> Void
    @ObservedObject private var themeStore = BrisaThemeStore.shared

    private let bubbleSize = CGSize(width: 310, height: 160)
    private let margin: CGFloat = 16

    var body: some View {
        GeometryReader { geo in
            let step = steps[current]
            let rect = step.target.flatMap { anchors[$0] }.map { geo[$0].insetBy(dx: -8, dy: -8) }
            ZStack {
                Color.clear.contentShape(Rectangle()).onTapGesture {}
                dim(rect)
                if let rect {
                    RoundedRectangle(cornerRadius: 14).stroke(accent, lineWidth: 2)
                        .frame(width: rect.width, height: rect.height)
                        .position(x: rect.midX, y: rect.midY).allowsHitTesting(false)
                }
                bubble(step).position(bubbleCenter(rect, in: geo.size))
            }
            .animation(.easeInOut(duration: 0.25), value: current)
        }
    }

    private func dim(_ rect: CGRect?) -> some View {
        Color.black.opacity(0.62)
            .mask {
                Rectangle().overlay {
                    if let rect {
                        RoundedRectangle(cornerRadius: 14).frame(width: rect.width, height: rect.height)
                            .position(x: rect.midX, y: rect.midY).blendMode(.destinationOut)
                    }
                }.compositingGroup()
            }
            .contentShape(Rectangle()).onTapGesture {}
            .ignoresSafeArea()
    }

    private func bubble(_ step: TourStep) -> some View {
        let isLast = current == steps.count - 1
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: step.symbol).foregroundStyle(accent)
                Text(step.title).font(.system(size: 15, weight: .semibold))
                Spacer(minLength: 0)
                Text("\(current + 1) of \(steps.count)").font(.caption).foregroundStyle(.secondary)
            }
            Text(step.text).font(.system(size: 13)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            HStack {
                Button("Skip") { finish(false) }.buttonStyle(.plain).foregroundStyle(.secondary)
                Spacer()
                if current > 0 {
                    Button("Back") { withAnimation { index = current - 1 } }.buttonStyle(.plain).foregroundStyle(.secondary)
                }
                Button(isLast ? finishTitle : "Next") {
                    if isLast { finish(true) } else { withAnimation { index = current + 1 } }
                }
                .buttonStyle(.plain).font(.system(size: 13, weight: .semibold)).foregroundStyle(onAccent)
                .padding(.horizontal, 16).padding(.vertical, 7).background(accent, in: Capsule())
            }.font(.system(size: 13))
        }
        .padding(16).frame(width: bubbleSize.width, height: bubbleSize.height, alignment: .top)
        .background(themeStore.current.background[1], in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(surface.opacity(0.18), lineWidth: 1))
        .shadow(color: .black.opacity(0.35), radius: 18, y: 8)
        .preferredColorScheme(themeStore.current.scheme)
    }

    private func finish(_ completed: Bool) {
        withAnimation { index = nil }
        onFinish(completed)
    }

    /// Below the target if it fits, else above, else beside it, else over the emptier half of the screen.
    private func bubbleCenter(_ rect: CGRect?, in size: CGSize) -> CGPoint {
        let w = bubbleSize.width, h = bubbleSize.height, gap: CGFloat = 14
        guard let rect else { return CGPoint(x: size.width / 2, y: size.height / 2) }
        let x = min(max(rect.midX, w / 2 + margin), size.width - w / 2 - margin)
        if rect.maxY + gap + h <= size.height - margin { return CGPoint(x: x, y: rect.maxY + gap + h / 2) }
        if rect.minY - gap - h >= margin { return CGPoint(x: x, y: rect.minY - gap - h / 2) }
        let y = min(max(rect.midY, h / 2 + margin), size.height - h / 2 - margin)
        if rect.maxX + gap + w <= size.width - margin { return CGPoint(x: rect.maxX + gap + w / 2, y: y) }
        if rect.minX - gap - w >= margin { return CGPoint(x: rect.minX - gap - w / 2, y: y) }
        let bottom = rect.midY < size.height / 2
        return CGPoint(x: size.width / 2, y: bottom ? size.height - h / 2 - margin : h / 2 + margin)
    }
}
