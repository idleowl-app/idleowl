import AppKit

private let outputDirectory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
private let iconFiles: [(name: String, pixels: Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]

guard let baseSymbol = NSImage(
    systemSymbolName: "moon.zzz",
    accessibilityDescription: "Idleless"
) else {
    fatalError("The moon.zzz SF Symbol is unavailable")
}

try FileManager.default.createDirectory(
    at: outputDirectory,
    withIntermediateDirectories: true
)

for iconFile in iconFiles {
    let pixels = iconFile.pixels
    guard let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pixels,
        pixelsHigh: pixels,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else {
        fatalError("Could not create the \(pixels)-pixel icon canvas")
    }

    bitmap.size = NSSize(width: pixels, height: pixels)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)

    let canvas = NSRect(x: 0, y: 0, width: pixels, height: pixels)
    NSColor.clear.setFill()
    canvas.fill()

    let inset = CGFloat(pixels) * 0.035
    let backgroundRect = canvas.insetBy(dx: inset, dy: inset)
    let background = NSBezierPath(
        roundedRect: backgroundRect,
        xRadius: CGFloat(pixels) * 0.215,
        yRadius: CGFloat(pixels) * 0.215
    )
    let gradient = NSGradient(colors: [
        NSColor(srgbRed: 0.25, green: 0.28, blue: 0.39, alpha: 1),
        NSColor(srgbRed: 0.08, green: 0.10, blue: 0.17, alpha: 1)
    ])!
    gradient.draw(in: background, angle: -90)

    let pointSize = CGFloat(pixels) * 0.49
    let symbolConfiguration = NSImage.SymbolConfiguration(
        pointSize: pointSize,
        weight: .regular
    ).applying(NSImage.SymbolConfiguration(paletteColors: [.white]))
    let symbol = baseSymbol.withSymbolConfiguration(symbolConfiguration) ?? baseSymbol
    let symbolSize = symbol.size
    let maximumWidth = CGFloat(pixels) * 0.69
    let maximumHeight = CGFloat(pixels) * 0.57
    let scale = min(maximumWidth / symbolSize.width, maximumHeight / symbolSize.height)
    let drawSize = NSSize(width: symbolSize.width * scale, height: symbolSize.height * scale)
    let symbolRect = NSRect(
        x: (CGFloat(pixels) - drawSize.width) / 2,
        y: (CGFloat(pixels) - drawSize.height) / 2,
        width: drawSize.width,
        height: drawSize.height
    )
    symbol.draw(in: symbolRect)

    NSGraphicsContext.restoreGraphicsState()

    guard let png = bitmap.representation(using: .png, properties: [:]) else {
        fatalError("Could not encode the \(pixels)-pixel app icon")
    }
    try png.write(to: outputDirectory.appendingPathComponent(iconFile.name))
}
