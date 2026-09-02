import AppKit

final class BadgeOverlayController {
    private let badgeCounter: DockBadgeCounter
    private let countPollInterval: TimeInterval = 2
    private let placementInterval = 4.5...5.5

    private var countTimer: Timer?
    private var placementTimer: Timer?
    private var screenObserver: NSObjectProtocol?
    private var overlays: [NSNumber: RandomBadgeOverlay] = [:]
    private var currentBadgeCount = DockBadgeCount.zero

    init(badgeCounter: DockBadgeCounter = DockBadgeCounter()) {
        self.badgeCounter = badgeCounter
    }

    func start() {
        guard countTimer == nil else { return }

        refreshBadgeCount()
        let countTimer = Timer(timeInterval: countPollInterval, repeats: true) {
            [weak self] _ in
            self?.refreshBadgeCount()
        }
        RunLoop.main.add(countTimer, forMode: .common)
        self.countTimer = countTimer

        scheduleNextPlacement()

        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.reconcileOverlays()
        }
    }

    func stop() {
        countTimer?.invalidate()
        countTimer = nil
        placementTimer?.invalidate()
        placementTimer = nil

        if let screenObserver {
            NotificationCenter.default.removeObserver(screenObserver)
            self.screenObserver = nil
        }

        overlays.values.forEach { $0.close() }
        overlays.removeAll()
        currentBadgeCount = .zero
    }

    private func refreshBadgeCount() {
        let badgeCount = badgeCounter.currentCount()
        guard badgeCount != currentBadgeCount else { return }
        currentBadgeCount = badgeCount
        reconcileOverlays()
    }

    private func reconcileOverlays() {
        guard currentBadgeCount.minimum > 0 else {
            overlays.values.forEach { $0.close() }
            overlays.removeAll()
            return
        }

        let screens = NSScreen.screens
        let currentScreenIDs = Set(screens.compactMap(Self.screenID))

        let removedScreenIDs = overlays.keys.filter { !currentScreenIDs.contains($0) }
        for screenID in removedScreenIDs {
            overlays.removeValue(forKey: screenID)?.close()
        }

        for screen in screens {
            guard let screenID = Self.screenID(screen) else { continue }
            let overlay: RandomBadgeOverlay
            if let existingOverlay = overlays[screenID] {
                overlay = existingOverlay
                overlay.updateScreen(screen)
            } else {
                overlay = RandomBadgeOverlay(screen: screen)
                overlays[screenID] = overlay
            }
            overlay.update(text: currentBadgeCount.displayText)
            overlay.show()
        }
    }

    private func scheduleNextPlacement() {
        placementTimer?.invalidate()
        let timer = Timer(
            timeInterval: TimeInterval.random(in: placementInterval),
            repeats: false
        ) { [weak self] _ in
            guard let self, self.countTimer != nil else { return }
            self.overlays.values.forEach { $0.relocate() }
            self.scheduleNextPlacement()
        }
        timer.tolerance = 0.2
        RunLoop.main.add(timer, forMode: .common)
        placementTimer = timer
    }

    private static func screenID(_ screen: NSScreen) -> NSNumber? {
        screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
    }

    deinit {
        stop()
    }
}

private final class RandomBadgeOverlay {
    private let edgeInset: CGFloat = 24
    private let fadeOutDuration: TimeInterval = 1.0
    private let fadeInDuration: TimeInterval = 1.2
    private let panel: NSPanel
    private let badgeView: DockBadgeView
    private var screenFrame: NSRect
    private var isShown = false
    private var isTransitioning = false
    private var isClosed = false

    init(screen: NSScreen) {
        screenFrame = screen.frame

        let diameter = min(660, max(450, min(screen.frame.width, screen.frame.height) * 0.60))
        badgeView = DockBadgeView(diameter: diameter)
        panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: badgeView.preferredSize),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false,
            screen: screen
        )

        configurePanel()
        positionRandomly()
    }

    func update(text: String) {
        guard badgeView.text != text else { return }
        let oldCenter = NSPoint(x: panel.frame.midX, y: panel.frame.midY)
        badgeView.text = text
        panel.setContentSize(badgeView.preferredSize)
        panel.setFrameOrigin(NSPoint(
            x: oldCenter.x - panel.frame.width / 2,
            y: oldCenter.y - panel.frame.height / 2
        ))
        constrainToScreen()
    }

    func updateScreen(_ screen: NSScreen) {
        screenFrame = screen.frame
        constrainToScreen()
    }

    func show() {
        guard !isShown else { return }
        isShown = true
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        fade(to: 1, duration: fadeInDuration)
    }

    func close() {
        isClosed = true
        panel.orderOut(nil)
        panel.close()
    }

    func relocate() {
        guard isShown, !isTransitioning, !isClosed else { return }
        isTransitioning = true
        fade(to: 0, duration: fadeOutDuration) { [weak self] in
            guard let self, !self.isClosed else { return }
            self.positionRandomly()
            self.fade(to: 1, duration: self.fadeInDuration) { [weak self] in
                self?.isTransitioning = false
            }
        }
    }

    private var placementBounds: NSRect {
        let minimumX = screenFrame.minX + edgeInset
        let minimumY = screenFrame.minY + edgeInset
        let maximumX = max(minimumX, screenFrame.maxX - panel.frame.width - edgeInset)
        let maximumY = max(minimumY, screenFrame.maxY - panel.frame.height - edgeInset)
        return NSRect(
            x: minimumX,
            y: minimumY,
            width: maximumX - minimumX,
            height: maximumY - minimumY
        )
    }

    private func configurePanel() {
        panel.contentView = badgeView
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.animationBehavior = .none
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue - 1)
        panel.collectionBehavior = [
            .canJoinAllSpaces,
            .fullScreenAuxiliary,
            .stationary,
            .ignoresCycle
        ]
        panel.setAccessibilityElement(false)
    }

    private func positionRandomly() {
        let bounds = placementBounds
        panel.setFrameOrigin(NSPoint(
            x: bounds.minX + bounds.width * CGFloat.random(in: 0...1),
            y: bounds.minY + bounds.height * CGFloat.random(in: 0...1)
        ))
    }

    private func constrainToScreen() {
        let bounds = placementBounds
        panel.setFrameOrigin(NSPoint(
            x: min(max(panel.frame.minX, bounds.minX), bounds.maxX),
            y: min(max(panel.frame.minY, bounds.minY), bounds.maxY)
        ))
    }

    private func fade(
        to alpha: CGFloat,
        duration: TimeInterval,
        completion: (() -> Void)? = nil
    ) {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = duration
            context.allowsImplicitAnimation = true
            panel.animator().alphaValue = alpha
        } completionHandler: {
            completion?()
        }
    }
}

private final class DockBadgeView: NSView {
    private let diameter: CGFloat
    var text = "" {
        didSet { needsDisplay = true }
    }

    init(diameter: CGFloat) {
        self.diameter = diameter
        super.init(frame: NSRect(origin: .zero, size: NSSize(width: diameter, height: diameter)))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    var preferredSize: NSSize {
        let textWidth = (text as NSString).size(withAttributes: [.font: badgeFont]).width
        let badgeWidth = max(diameter, ceil(textWidth + diameter * 0.42))
        let shadowMargin = diameter * 0.09
        return NSSize(
            width: badgeWidth + shadowMargin * 2,
            height: diameter + shadowMargin * 2
        )
    }

    override var isOpaque: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard !text.isEmpty else { return }

        let shadowMargin = diameter * 0.09
        let badgeRect = bounds.insetBy(dx: shadowMargin, dy: shadowMargin)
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
            .font: badgeFont,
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

    private var badgeFont: NSFont {
        NSFont.monospacedDigitSystemFont(ofSize: diameter * 0.56, weight: .regular)
    }
}
