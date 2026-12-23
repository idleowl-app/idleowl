import AppKit

enum PanelLayout {
    static let width: CGFloat = 300
    static let horizontalInset: CGFloat = 14
    static let contentInset: CGFloat = 40
    static let cornerRadius: CGFloat = 16
    static let verticalPadding: CGFloat = 6
    /// The height of a line in `PanelFont.item` or `PanelFont.title`.
    static let lineHeight: CGFloat = 16
}

/// The fonts of macOS's own menus and menu-bar panels, such as Wi-Fi's.
enum PanelFont {
    static let item = NSFont.menuFont(ofSize: 0)
    static let title = NSFont.systemFont(ofSize: item.pointSize, weight: .semibold)
    static let sectionHeader = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize, weight: .semibold)
    static let note = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
}

/// A borderless, non-activating panel styled like a Control Center module window.
///
/// `NSMenu` hosts custom views in a window that never becomes key, so `NSSwitch` and
/// `NSSlider` inside a menu draw in their inactive gray style. This panel can become key
/// without activating the app, which lets those controls use the system accent color.
final class ControlPanel: NSPanel {
    var onClose: (() -> Void)?

    private let effectView = NSVisualEffectView()
    private let borderView = PanelBorderView()
    private weak var anchorView: NSView?
    private var clickMonitor: Any?
    private var isClosing = false

    init() {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: PanelLayout.width, height: 100),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isFloatingPanel = true
        level = .popUpMenu
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        hidesOnDeactivate = false
        isMovable = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        autorecalculatesKeyViewLoop = true

        effectView.material = .popover
        effectView.blendingMode = .behindWindow
        effectView.state = .active
        effectView.maskImage = Self.roundedMask(radius: PanelLayout.cornerRadius)
        borderView.autoresizingMask = [.width, .height]
        effectView.addSubview(borderView)
        contentView = effectView
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    /// Shows the panel directly beneath `anchor` (the status item button) with `content` inside.
    func present(_ content: NSView, below anchor: NSView) {
        install(content)
        guard let anchorWindow = anchor.window, let screen = anchorWindow.screen ?? NSScreen.main else { return }
        anchorView = anchor

        let anchorRect = anchorWindow.convertToScreen(anchor.convert(anchor.bounds, to: nil))
        let size = frame.size
        let margin: CGFloat = 8
        var x = anchorRect.midX - size.width / 2
        x = min(max(x, screen.frame.minX + margin), screen.frame.maxX - size.width - margin)
        let y = anchorRect.minY - margin - size.height
        setFrameOrigin(NSPoint(x: x, y: y))

        isClosing = false
        alphaValue = 0
        makeKeyAndOrderFront(nil)
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.12
            animator().alphaValue = 1
        }

        removeClickMonitor()
        clickMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        ) { [weak self] _ in
            self?.dismissForOutsideInteraction()
        }
    }

    /// Swaps the content while visible, keeping the top edge anchored under the menu bar.
    func replaceContent(_ content: NSView) {
        let top = frame.maxY
        install(content)
        setFrameOrigin(NSPoint(x: frame.minX, y: top - frame.height))
    }

    private func install(_ content: NSView) {
        for view in effectView.subviews where view !== borderView {
            view.removeFromSuperview()
        }
        content.frame.origin = .zero
        effectView.addSubview(content, positioned: .below, relativeTo: borderView)
        setContentSize(content.frame.size)
        borderView.frame = effectView.bounds
    }

    override func close() {
        guard !isClosing else { return }
        isClosing = true
        removeClickMonitor()
        super.close()
        onClose?()
    }

    private func removeClickMonitor() {
        if let clickMonitor {
            NSEvent.removeMonitor(clickMonitor)
        }
        clickMonitor = nil
    }

    override func resignKey() {
        super.resignKey()
        dismissForOutsideInteraction()
    }

    /// Leave anchor clicks to the status item's action. Menu-bar clicks can be
    /// reported as outside clicks or take key focus before that action arrives.
    func dismissForOutsideInteraction() {
        guard isVisible else { return }
        if let anchor = anchorView, let window = anchor.window {
            let anchorRect = window.convertToScreen(anchor.convert(anchor.bounds, to: nil))
            if anchorRect.contains(NSEvent.mouseLocation) {
                return
            }
        }
        close()
    }

    override func cancelOperation(_ sender: Any?) {
        close()
    }

    private static func roundedMask(radius: CGFloat) -> NSImage {
        let side = radius * 2 + 1
        let image = NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        image.resizingMode = .stretch
        return image
    }
}

/// Hairline outline that follows the panel's rounded corners and ignores clicks.
private final class PanelBorderView: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect: NSRect) {
        let radius = PanelLayout.cornerRadius - 0.5
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: radius, yRadius: radius)
        path.lineWidth = 1
        NSColor.separatorColor.setStroke()
        path.stroke()
    }
}

/// Stacks fixed-height rows top to bottom into a single content view.
final class PanelContentBuilder {
    private var rows: [NSView] = []

    func add(_ row: NSView) {
        rows.append(row)
    }

    func addSeparator() {
        let container = NSView(frame: NSRect(x: 0, y: 0, width: PanelLayout.width, height: 9))
        let line = NSBox(frame: NSRect(
            x: PanelLayout.horizontalInset,
            y: 4,
            width: PanelLayout.width - PanelLayout.horizontalInset * 2,
            height: 1
        ))
        line.boxType = .separator
        container.addSubview(line)
        rows.append(container)
    }

    func addSectionHeader(_ text: String) {
        let container = NSView(frame: NSRect(x: 0, y: 0, width: PanelLayout.width, height: 25))
        let label = NSTextField(labelWithString: text)
        label.font = PanelFont.sectionHeader
        label.textColor = .secondaryLabelColor
        label.frame = NSRect(
            x: PanelLayout.horizontalInset,
            y: 4,
            width: PanelLayout.width - PanelLayout.horizontalInset * 2,
            height: 14
        )
        container.addSubview(label)
        rows.append(container)
    }

    func build() -> NSView {
        let height = rows.reduce(PanelLayout.verticalPadding * 2) { $0 + $1.frame.height }
        let content = NSView(frame: NSRect(x: 0, y: 0, width: PanelLayout.width, height: height))
        var y = height - PanelLayout.verticalPadding
        for row in rows {
            y -= row.frame.height
            row.frame.origin = NSPoint(x: 0, y: y)
            content.addSubview(row)
        }
        return content
    }
}

/// A menu-item-like row with an SF Symbol and a title that highlights on hover.
final class PanelRowButton: NSControl {
    static let height: CGFloat = 34

    var title: String {
        didSet {
            titleLabel.stringValue = title
            updateAccessibility()
        }
    }

    /// Setting this replaces `icon` with the SF Symbol of that name.
    var symbolName: String? {
        didSet { icon = Self.symbolImage(named: symbolName) }
    }

    /// A template image, tinted with the row's color.
    var icon: NSImage? {
        didSet { iconView.image = icon }
    }

    /// When false the row reads as a status line: no hover highlight and no action.
    var isInteractive = true {
        didSet {
            isHovered = false
            isPressed = false
            updateColors()
            updateAccessibility()
        }
    }

    override var isEnabled: Bool {
        didSet { updateColors() }
    }

    private let iconView = NSImageView()
    private let titleLabel: NSTextField
    private var trackingArea: NSTrackingArea?
    private var isHovered = false { didSet { needsDisplay = true } }
    private var isPressed = false { didSet { needsDisplay = true } }

    init(title: String, symbolName: String?, target: AnyObject? = nil, action: Selector? = nil) {
        self.title = title
        self.symbolName = symbolName
        titleLabel = NSTextField(labelWithString: title)
        super.init(frame: NSRect(x: 0, y: 0, width: PanelLayout.width, height: Self.height))
        self.target = target
        self.action = action

        iconView.frame = NSRect(x: PanelLayout.horizontalInset, y: (Self.height - 20) / 2, width: 20, height: 20)
        iconView.imageScaling = .scaleProportionallyDown
        iconView.imageAlignment = .alignCenter
        addSubview(iconView)

        titleLabel.font = PanelFont.item
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.frame = NSRect(
            x: PanelLayout.contentInset,
            y: (Self.height - PanelLayout.lineHeight) / 2,
            width: PanelLayout.width - PanelLayout.contentInset - PanelLayout.horizontalInset,
            height: PanelLayout.lineHeight
        )
        addSubview(titleLabel)

        focusRingType = .exterior
        setAccessibilityElement(true)
        updateAccessibility()
        icon = Self.symbolImage(named: symbolName)
        iconView.image = icon
        updateColors()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("PanelRowButton does not support NSCoding")
    }

    private var isClickable: Bool { isInteractive && isEnabled }

    private static func symbolImage(named symbolName: String?) -> NSImage? {
        guard let symbolName else { return nil }
        let configuration = NSImage.SymbolConfiguration(pointSize: PanelFont.item.pointSize, weight: .medium)
        let image = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil)?
            .withSymbolConfiguration(configuration)
        image?.isTemplate = true
        return image
    }

    private func updateColors() {
        let color: NSColor
        if !isEnabled {
            color = .tertiaryLabelColor
        } else if isInteractive {
            color = .labelColor
        } else {
            color = .secondaryLabelColor
        }
        titleLabel.textColor = color
        iconView.contentTintColor = color
        needsDisplay = true
    }

    private func updateAccessibility() {
        setAccessibilityRole(isInteractive ? .button : .staticText)
        setAccessibilityLabel(title)
        // VoiceOver reads a static text's value.
        setAccessibilityValue(isInteractive ? nil : title)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea {
            removeTrackingArea(trackingArea)
        }
        let area = NSTrackingArea(
            rect: .zero,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = isClickable
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
    }

    override func mouseDown(with event: NSEvent) {
        guard isClickable else { return }
        isPressed = true
    }

    override func mouseDragged(with event: NSEvent) {
        guard isClickable else { return }
        let isInside = bounds.contains(convert(event.locationInWindow, from: nil))
        isHovered = isInside
        isPressed = isInside
    }

    override func mouseUp(with event: NSEvent) {
        isPressed = false
        guard isClickable, bounds.contains(convert(event.locationInWindow, from: nil)) else { return }
        sendAction(action, to: target)
    }

    // The keyboard reaches the row where macOS's keyboard navigation is on, as it does a button.
    override var acceptsFirstResponder: Bool { isClickable && NSApp.isFullKeyboardAccessEnabled }
    override var focusRingMaskBounds: NSRect { bounds }

    override func drawFocusRingMask() {
        highlightPath.fill()
    }

    override func keyDown(with event: NSEvent) {
        if isClickable, [" ", "\r"].contains(event.charactersIgnoringModifiers) {
            sendAction(action, to: target)
        } else {
            super.keyDown(with: event)
        }
    }

    override func accessibilityPerformPress() -> Bool {
        guard isClickable else { return false }
        sendAction(action, to: target)
        return true
    }

    override func draw(_ dirtyRect: NSRect) {
        guard isClickable, isHovered || isPressed else { return }
        NSColor.labelColor.withAlphaComponent(isPressed ? 0.14 : 0.08).setFill()
        highlightPath.fill()
    }

    private var highlightPath: NSBezierPath {
        NSBezierPath(roundedRect: bounds.insetBy(dx: 6, dy: 2), xRadius: 6, yRadius: 6)
    }
}
