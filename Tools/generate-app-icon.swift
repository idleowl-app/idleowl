import AppKit

guard CommandLine.arguments.count == 3 else {
    fatalError("Usage: generate-app-icon <icon.svg> <output.iconset>")
}

private let sourceURL = URL(fileURLWithPath: CommandLine.arguments[1])
private let outputDirectory = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true)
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

guard let artwork = NSImage(contentsOf: sourceURL) else {
    fatalError("Could not read the app icon at \(sourceURL.path)")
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
    artwork.draw(in: NSRect(x: 0, y: 0, width: pixels, height: pixels))
    NSGraphicsContext.restoreGraphicsState()

    guard let png = bitmap.representation(using: .png, properties: [:]) else {
        fatalError("Could not encode the \(pixels)-pixel app icon")
    }
    try png.write(to: outputDirectory.appendingPathComponent(iconFile.name))
}
