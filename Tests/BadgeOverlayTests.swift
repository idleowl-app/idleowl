import AppKit

@main
private enum BadgeOverlayTests {
    static func main() {
        let laptop = NSSize(width: 1512, height: 982)
        let single = DockBadgeLayout(text: "3", screenSize: laptop)
        precondition(single.size.width == single.size.height, "One digit makes a circle")
        precondition(DockBadgeLayout(text: "100+", screenSize: laptop).size.width > single.size.width)

        for screenSize in [laptop, NSSize(width: 1080, height: 1920), NSSize(width: 640, height: 480)] {
            for text in ["3", "100+", "12345+", "\(Int.max)+"] {
                let layout = DockBadgeLayout(text: text, screenSize: screenSize)
                let margin = DockBadgeLayout.edgeInset * 2 - 0.01
                precondition(layout.size.width + margin <= screenSize.width, "\(text) fits \(screenSize)")
                precondition(layout.size.height + margin <= screenSize.height, "\(text) fits \(screenSize)")
                let textWidth = (text as NSString).size(withAttributes: [.font: layout.font]).width
                precondition(textWidth < layout.size.width - layout.shadowMargin * 2, "\(text) fits its badge")
            }
        }
        print("BadgeOverlayTests passed")
    }
}
