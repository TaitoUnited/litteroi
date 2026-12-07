// Renders an SVG here to a PNG, as in: swift render.swift social-preview.svg social-preview.png 1280 640
import AppKit
let a = CommandLine.arguments
let (src, dst, w, h) = (a[1], a[2], Int(a[3])!, Int(a[4])!)
guard let img = NSImage(contentsOfFile: src) else { print("cannot read \(src)"); exit(1) }
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
img.draw(in: NSRect(x: 0, y: 0, width: w, height: h))
NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: dst))
