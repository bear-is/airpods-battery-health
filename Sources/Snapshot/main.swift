import SwiftUI
import AppKit

// Test tool: render the pane's content to a PNG without installing anything.
// usage: snapshot <out.png> [--advanced] [--dir <AirPodsHealth data folder>] [--width N] [--dark]
let args = CommandLine.arguments
func arg(_ name: String) -> String? { args.firstIndex(of: name).flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil } }

MainActor.assumeIsolated {
    let app = NSApplication.shared
    if args.contains("--dark") { app.appearance = NSAppearance(named: .darkAqua) }
    let store = Store(dir: arg("--dir").map { URL(fileURLWithPath: $0) } ?? Store.defaultDir)
    let width = Double(arg("--width") ?? "520") ?? 520
    let view = HealthView(store: store, showAdvanced: args.contains("--advanced"))
        .frame(width: width)
        .background(Color(nsColor: .windowBackgroundColor))
        .environment(\.colorScheme, args.contains("--dark") ? .dark : .light)
    let renderer = ImageRenderer(content: view)
    renderer.scale = 2
    guard let img = renderer.nsImage, let tiff = img.tiffRepresentation,
          let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else {
        print("render failed"); exit(1)
    }
    try! png.write(to: URL(fileURLWithPath: args[1]))
    print("wrote \(args[1]) \(Int(img.size.width))x\(Int(img.size.height)); devices: \(store.devices.map(\.name).count)")
}
