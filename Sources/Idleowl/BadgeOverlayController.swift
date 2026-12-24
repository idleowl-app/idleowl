import AppKit

/// Shows the total of the Dock's badges over each display while the displays are dimmed.
final class BadgeOverlayController {
    private static let countPollInterval: TimeInterval = 2
    private static let placementInterval: ClosedRange<TimeInterval> = 4.5...5.5

    private let badgeCounter = DockBadgeCounter()
    private var countTimer: Timer?
    private var countTask: Task<Void, Never>?
    private var placementTimer: Timer?
    private var overlays: [CGDirectDisplayID: RandomBadgeOverlay] = [:]
    private var currentBadgeCount = DockBadgeCount.zero

    func start() {
        guard countTimer == nil else { return }

        AppLog.log(.badges, "Badge overlay monitoring started "
            + "(Dock badges polled every \(Int(Self.countPollInterval)) s)")
        countTimer = .onMain(after: Self.countPollInterval, repeats: true, tolerance: 0.2) { [weak self] in
            self?.refreshBadgeCount()
        }
        refreshBadgeCount()
        scheduleNextPlacement()
    }

    func stop() {
        guard countTimer != nil else { return }
        AppLog.log(.badges, "Badge overlay monitoring stopped; closing \(overlays.count) overlay(s)")
        countTimer?.invalidate()
        countTimer = nil
        countTask?.cancel()
        countTask = nil
        placementTimer?.invalidate()
        placementTimer = nil
        currentBadgeCount = .zero
        reconcileOverlays()
    }

    /// A display was connected, disconnected or changed.
    func displaysChanged() {
        reconcileOverlays()
    }

    private func refreshBadgeCount() {
        // The last count may still be waiting for the Dock.
        guard countTask == nil else { return }
        countTask = Task { [weak self, badgeCounter] in
            let badgeCount = await badgeCounter.currentCount()
            guard !Task.isCancelled, let self else { return }
            countTask = nil
            // Without an answer, such as while the Dock restarts, the last count stands.
            if let badgeCount { show(badgeCount) }
        }
    }

    private func show(_ badgeCount: DockBadgeCount) {
        guard badgeCount != currentBadgeCount else { return }
        currentBadgeCount = badgeCount
        reconcileOverlays()
        AppLog.log(.badges, badgeCount.minimum > 0
            ? "Dock badge total is \(badgeCount.displayText); showing overlay on \(overlays.count) display(s)"
            : "Dock badge total is zero; overlay hidden")
    }

    private func reconcileOverlays() {
        var closing = overlays
        overlays = [:]
        if currentBadgeCount.minimum > 0 {
            for screen in NSScreen.screens {
                guard let displayID = screen.displayID else { continue }
                let overlay = closing.removeValue(forKey: displayID) ?? RandomBadgeOverlay()
                overlay.show(currentBadgeCount.displayText, on: screen.frame)
                overlays[displayID] = overlay
            }
        }
        closing.values.forEach { $0.close() }
    }

    private func scheduleNextPlacement() {
        placementTimer = .onMain(after: .random(in: Self.placementInterval), tolerance: 0.2) { [weak self] in
            guard let self else { return }
            overlays.values.forEach { $0.relocate() }
            scheduleNextPlacement()
        }
    }
}

/// The badge's size, for its text to fit on the screen.
struct DockBadgeLayout: Equatable {
    static let edgeInset: CGFloat = 24

    let diameter: CGFloat
    /// The badge and the margin its shadow needs.
    let size: NSSize

    init(text: String, screenSize: NSSize) {
        let preferred = min(660, max(450, min(screenSize.width, screenSize.height) * 0.60))
        let preferredSize = Self.size(of: text, diameter: preferred)
        let scale = min(
            1,
            (screenSize.width - Self.edgeInset * 2) / preferredSize.width,
            (screenSize.height - Self.edgeInset * 2) / preferredSize.height
        )
        diameter = preferred * scale
        size = NSSize(width: preferredSize.width * scale, height: preferredSize.height * scale)
    }

    var shadowMargin: CGFloat { Self.shadowMargin(diameter: diameter) }

    var font: NSFont { Self.font(diameter: diameter) }

    private static func size(of text: String, diameter: CGFloat) -> NSSize {
        let textWidth = (text as NSString).size(withAttributes: [.font: font(diameter: diameter)]).width
        let margins = shadowMargin(diameter: diameter) * 2
        return NSSize(width: max(diameter, textWidth + diameter * 0.42) + margins, height: diameter + margins)
    }

    private static func shadowMargin(diameter: CGFloat) -> CGFloat { diameter * 0.09 }

    private static func font(diameter: CGFloat) -> NSFont {
        .monospacedDigitSystemFont(ofSize: diameter * 0.56, weight: .regular)
    }
}

/// One display's badge, which moves about so as not to burn in.
private final class RandomBadgeOverlay {
    private let panel = NSPanel(
        contentRect: .zero,
        styleMask: [.borderless, .nonactivatingPanel],
        backing: .buffered,
        defer: false
    )
    private let badgeView = DockBadgeView()
    private var screenFrame = NSRect.zero

    init() {
        panel.contentView = badgeView
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.animationBehavior = .none
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue - 1)
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.setAccessibilityElement(false)
    }

    func show(_ text: String, on screenFrame: NSRect) {
        guard badgeView.text != text || self.screenFrame != screenFrame else { return }
        let isPlaced = panel.isVisible && self.screenFrame == screenFrame
        let center = NSPoint(x: panel.frame.midX, y: panel.frame.midY)
        self.screenFrame = screenFrame

        let layout = DockBadgeLayout(text: text, screenSize: screenFrame.size)
        badgeView.text = text
        badgeView.layoutMetrics = layout
        panel.setContentSize(layout.size)
        if isPlaced {
            // Around the same point, as far as the edges allow.
            let bounds = placementBounds
            panel.setFrameOrigin(NSPoint(
                x: min(max(center.x - layout.size.width / 2, bounds.minX), bounds.maxX),
                y: min(max(center.y - layout.size.height / 2, bounds.minY), bounds.maxY)
            ))
        } else {
            relocate()
        }
        panel.orderFrontRegardless()
    }

    func close() {
        panel.close()
    }

    func relocate() {
        let bounds = placementBounds
        panel.setFrameOrigin(NSPoint(
            x: .random(in: bounds.minX...bounds.maxX),
            y: .random(in: bounds.minY...bounds.maxY)
        ))
        DebugSupport.logPosition(of: "badge overlay", at: panel.frame)
    }

    /// Where the panel's origin may be.
    private var placementBounds: NSRect {
        let area = screenFrame.insetBy(dx: DockBadgeLayout.edgeInset, dy: DockBadgeLayout.edgeInset)
        return NSRect(
            x: area.minX,
            y: area.minY,
            width: max(0, area.width - panel.frame.width),
            height: max(0, area.height - panel.frame.height)
        )
    }
}

private final class DockBadgeView: NSView {
    var text = "" {
        didSet { needsDisplay = true }
    }
    var layoutMetrics: DockBadgeLayout? {
        didSet { needsDisplay = true }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let layoutMetrics, !text.isEmpty else { return }
        let diameter = layoutMetrics.diameter
        let badgeRect = bounds.insetBy(dx: layoutMetrics.shadowMargin, dy: layoutMetrics.shadowMargin)
        let path = NSBezierPath(
            roundedRect: badgeRect,
            xRadius: diameter / 2,
            yRadius: diameter / 2
        )

        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.30)
        shadow.shadowBlurRadius = diameter * 0.08
        shadow.shadowOffset = NSSize(width: 0, height: -diameter * 0.025)
        shadow.set()

        let gradient = NSGradient(colors: [
            NSColor(red: 1.00, green: 0.31, blue: 0.27, alpha: 1),
            NSColor(red: 0.96, green: 0.13, blue: 0.16, alpha: 1)
        ])
        gradient?.draw(in: path, angle: -90)
        NSGraphicsContext.restoreGraphicsState()

        NSColor.white.withAlphaComponent(0.18).setStroke()
        path.lineWidth = max(1, diameter * 0.008)
        path.stroke()

        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        let attributes: [NSAttributedString.Key: Any] = [
            .font: layoutMetrics.font,
            .foregroundColor: NSColor.white,
            .paragraphStyle: paragraph
        ]
        let string = text as NSString
        let textSize = string.size(withAttributes: attributes)
        let textRect = NSRect(
            x: badgeRect.minX,
            y: badgeRect.midY - textSize.height / 2 + diameter * 0.025,
            width: badgeRect.width,
            height: textSize.height
        )
        string.draw(in: textRect, withAttributes: attributes)
    }
}
