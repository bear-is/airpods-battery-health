// Draws the pane icon (AirPods Pro symbol on a rounded tile) into Resources/icon.icns.
// run: swift Resources/makeicon.swift
import AppKit

let set = URL(fileURLWithPath: "Resources/icon.iconset")
try? FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
for (px, name) in [(16, "16x16"), (32, "16x16@2x"), (32, "32x32"), (64, "32x32@2x"), (128, "128x128"),
                   (256, "128x128@2x"), (256, "256x256"), (512, "256x256@2x"), (512, "512x512"), (1024, "512x512@2x")] {
    let s = CGFloat(px)
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let tile = NSRect(x: s * 0.06, y: s * 0.06, width: s * 0.88, height: s * 0.88)
    NSGradient(starting: NSColor(white: 0.97, alpha: 1), ending: NSColor(white: 0.84, alpha: 1))!
        .draw(in: NSBezierPath(roundedRect: tile, xRadius: s * 0.2, yRadius: s * 0.2), angle: -90)
    let cfg = NSImage.SymbolConfiguration(pointSize: s * 0.5, weight: .regular)
        .applying(.init(hierarchicalColor: NSColor(white: 0.25, alpha: 1)))
    if let sym = NSImage(systemSymbolName: "airpodspro", accessibilityDescription: nil)?.withSymbolConfiguration(cfg) {
        let sz = sym.size
        sym.draw(in: NSRect(x: (s - sz.width) / 2, y: (s - sz.height) / 2, width: sz.width, height: sz.height))
    }
    NSGraphicsContext.restoreGraphicsState()
    try! rep.representation(using: .png, properties: [:])!.write(to: set.appendingPathComponent("icon_\(name).png"))
}
print("iconset written")
