import AppKit
import QuartzCore
import SwiftUI

enum NotchIslandPalette {
    static let recording = Color(red: 1.0, green: 0.27, blue: 0.23)
    static let primary = Color.white.opacity(0.92)
    static let secondary = Color.white.opacity(0.45)
}

/// Red dot with its halo looping in Core Animation, so SwiftUI does no work per frame.
struct NotchIslandRecordingDot: NSViewRepresentable {
    private static let size: CGFloat = 8

    final class DotView: NSView {
        private let halo = CALayer()
        private let dot = CALayer()

        override init(frame: NSRect) {
            super.init(frame: frame)
            wantsLayer = true
            let color = NSColor(NotchIslandPalette.recording)
            halo.backgroundColor = color.withAlphaComponent(0.45).cgColor
            halo.opacity = 0
            dot.backgroundColor = color.cgColor
            dot.shadowColor = color.cgColor
            dot.shadowOpacity = 0.7
            dot.shadowRadius = 3
            dot.shadowOffset = .zero
            for circle in [halo, dot] {
                circle.frame = bounds
                circle.cornerRadius = bounds.width / 2
                layer?.addSublayer(circle)
            }
            dot.shadowPath = CGPath(ellipseIn: dot.bounds, transform: nil)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard window != nil else { return }
            for (keyPath, from, to) in [("transform.scale", 1.0, 1.9), ("opacity", 1.0, 0.0)] {
                halo.add(
                    LayerMotion.loop(
                        keyPath: keyPath, from: from, to: to, duration: 1.3,
                        autoreverses: false, timing: .easeOut, frameRate: LayerMotion.smoothFrameRate),
                    forKey: keyPath)
            }
        }

        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }

    func makeNSView(context: Context) -> DotView {
        DotView(frame: CGRect(x: 0, y: 0, width: Self.size, height: Self.size))
    }

    func updateNSView(_ view: DotView, context: Context) {}

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: DotView, context: Context) -> CGSize? {
        CGSize(width: Self.size, height: Self.size)
    }
}

struct NotchIslandElapsedTime: View {
    let startedAt: Date

    var body: some View {
        TimelineView(.periodic(from: startedAt, by: 1)) { context in
            let seconds = max(0, Int(context.date.timeIntervalSince(startedAt)))
            Text(String(format: "%d:%02d", seconds / 60, seconds % 60))
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(NotchIslandPalette.primary)
                .contentTransition(.numericText())
        }
    }
}

/// Level bars moved by a display link, so a recording never re-runs SwiftUI per frame.
struct NotchIslandWaveform: NSViewRepresentable {
    let levelProvider: () -> Double
    let isActive: Bool
    let maxBarHeight: CGFloat

    private static let weights: [Double] = [0.5, 0.78, 1.0, 0.78, 0.5]
    private static let barWidth: CGFloat = 3
    private static let barSpacing: CGFloat = 2.5
    private static let minBarHeight: CGFloat = 3

    final class BarsView: NSView {
        var levelProvider: () -> Double = { 0 }
        var isActive = false {
            didSet { if isActive != oldValue { updateLink() } }
        }
        private let bars = NotchIslandWaveform.weights.map { _ in CALayer() }
        private var link: CADisplayLink?

        override init(frame: NSRect) {
            super.init(frame: frame)
            wantsLayer = true
            for bar in bars {
                bar.cornerRadius = NotchIslandWaveform.barWidth / 2
                layer?.addSublayer(bar)
            }
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            updateLink()
        }

        override func layout() {
            super.layout()
            drawBars()
        }

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        // The link retains this view, so it must stop as soon as the panel goes away.
        func updateLink() {
            link?.invalidate()
            link = nil
            let color = isActive ? NotchIslandPalette.primary : NotchIslandPalette.secondary
            LayerMotion.withoutActions { bars.forEach { $0.backgroundColor = NSColor(color).cgColor } }
            drawBars()
            guard isActive, window != nil else { return }
            let newLink = displayLink(target: self, selector: #selector(drawBars))
            newLink.preferredFrameRateRange = LayerMotion.smoothFrameRate
            newLink.add(to: .main, forMode: .common)
            link = newLink
        }

        @objc private func drawBars() {
            let level = isActive ? max(0, min(1, pow(levelProvider(), 0.6))) : 0
            let time = CACurrentMediaTime()
            LayerMotion.withoutActions {
                for (index, bar) in bars.enumerated() {
                    let height = NotchIslandWaveform.barHeight(
                        index: index, level: level, time: time, maxHeight: bounds.height)
                    bar.frame = CGRect(
                        x: CGFloat(index) * (NotchIslandWaveform.barWidth + NotchIslandWaveform.barSpacing),
                        y: (bounds.height - height) / 2, width: NotchIslandWaveform.barWidth, height: height)
                }
            }
        }
    }

    static func barHeight(index: Int, level: Double, time: TimeInterval, maxHeight: CGFloat) -> CGFloat {
        let wobble = 0.65 + 0.35 * sin(time * 9 + Double(index) * 1.3)
        return minBarHeight + CGFloat(level * weights[index] * wobble) * max(0, maxHeight - minBarHeight)
    }

    func makeNSView(context: Context) -> BarsView { BarsView() }

    func updateNSView(_ view: BarsView, context: Context) {
        view.levelProvider = levelProvider
        view.isActive = isActive
    }

    static func dismantleNSView(_ view: BarsView, coordinator: ()) {
        view.isActive = false
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: BarsView, context: Context) -> CGSize? {
        let count = CGFloat(Self.weights.count)
        return CGSize(width: count * Self.barWidth + (count - 1) * Self.barSpacing, height: maxBarHeight)
    }
}

struct NotchIslandProcessingIndicator: View {
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30)) { context in
            let time = context.date.timeIntervalSinceReferenceDate
            HStack(spacing: 3.5) {
                ForEach(0..<3, id: \.self) { index in
                    let wave = (sin(time * 5 - Double(index) * 0.9) + 1) / 2
                    Circle()
                        .fill(NotchIslandPalette.primary.opacity(0.35 + 0.65 * wave))
                        .frame(width: 4.5, height: 4.5)
                        .offset(y: -2.5 * wave)
                }
            }
        }
    }
}

struct NotchIslandSpinner: View {
    @State private var isRotating = false

    var body: some View {
        Circle()
            .trim(from: 0.12, to: 0.82)
            .stroke(NotchIslandPalette.primary, style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
            .frame(width: 11, height: 11)
            .rotationEffect(.degrees(isRotating ? 360 : 0))
            .onAppear {
                withAnimation(.linear(duration: 0.9).repeatForever(autoreverses: false)) {
                    isRotating = true
                }
            }
    }
}
