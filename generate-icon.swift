import AppKit

// Draws the Homie app icon: a glowing green dot on frosted dark glass.
func drawIcon(_ size: CGFloat) -> Data {
    let img = NSImage(size: NSSize(width: size, height: size))
    img.lockFocus()
    let ctx = NSGraphicsContext.current!.cgContext

    let inset = size * 0.06
    let rect = CGRect(x: inset, y: inset, width: size - inset * 2, height: size - inset * 2)
    let radius = size * 0.225
    let path = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)

    ctx.saveGState()
    ctx.addPath(path); ctx.clip()
    // dark glass base
    ctx.setFillColor(NSColor(calibratedWhite: 0.11, alpha: 0.92).cgColor)
    ctx.fill(rect)
    // top highlight
    let rgb = CGColorSpaceCreateDeviceRGB()
    if let g = CGGradient(colorsSpace: rgb,
                          colors: [NSColor(white: 1, alpha: 0.22).cgColor,
                                   NSColor(white: 1, alpha: 0).cgColor] as CFArray,
                          locations: [0, 1]) {
        ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: rect.maxY),
                               end: CGPoint(x: 0, y: rect.midY), options: [])
    }
    // green glow + dot
    let c = CGPoint(x: rect.midX, y: rect.midY)
    let dotR = size * 0.17
    if let glow = CGGradient(colorsSpace: rgb,
                             colors: [NSColor.systemGreen.withAlphaComponent(0.85).cgColor,
                                      NSColor.systemGreen.withAlphaComponent(0).cgColor] as CFArray,
                             locations: [0, 1]) {
        ctx.drawRadialGradient(glow, startCenter: c, startRadius: 0,
                               endCenter: c, endRadius: dotR * 2.4, options: [])
    }
    ctx.setFillColor(NSColor.systemGreen.cgColor)
    ctx.fillEllipse(in: CGRect(x: c.x - dotR / 2, y: c.y - dotR / 2, width: dotR, height: dotR))
    ctx.restoreGState()

    // border
    ctx.addPath(path)
    ctx.setStrokeColor(NSColor(white: 1, alpha: 0.16).cgColor)
    ctx.setLineWidth(size * 0.006)
    ctx.strokePath()

    img.unlockFocus()
    let tiff = img.tiffRepresentation!
    let rep = NSBitmapImageRep(data: tiff)!
    return rep.representation(using: .png, properties: [:])!
}

let iconset = "Homie.iconset"
try? FileManager.default.createDirectory(atPath: iconset, withIntermediateDirectories: true)
let specs: [(String, CGFloat)] = [
    ("icon_16x16", 16), ("icon_16x16@2x", 32),
    ("icon_32x32", 32), ("icon_32x32@2x", 64),
    ("icon_128x128", 128), ("icon_128x128@2x", 256),
    ("icon_256x256", 256), ("icon_256x256@2x", 512),
    ("icon_512x512", 512), ("icon_512x512@2x", 1024),
]
for (name, px) in specs {
    try! drawIcon(px).write(to: URL(fileURLWithPath: "\(iconset)/\(name).png"))
}
print("wrote \(iconset)")
