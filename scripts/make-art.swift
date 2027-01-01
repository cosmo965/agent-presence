// Draws assets/art/*.png. Run from the repo root: swift scripts/make-art.swift
import AppKit

func draw(_ name: String, _ size: CGFloat = 1024, _ body: (CGContext) -> Void) throws {
    let context = CGContext(data: nil, width: Int(size), height: Int(size), bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.setLineCap(.round)
    context.setLineJoin(.round)
    body(context)
    let data = NSBitmapImageRep(cgImage: context.makeImage()!).representation(using: .png, properties: [:])!
    try data.write(to: URL(fileURLWithPath: "assets/art/\(name).png"))
}

func rgb(_ hex: Int) -> CGColor {
    CGColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
}

let ink = rgb(0x14213D), paper = rgb(0xFFF8E7), coral = rgb(0xFF6B4A)
try FileManager.default.createDirectory(atPath: "assets/art", withIntermediateDirectories: true)

/// A prompt chevron sending out a signal.
func mark(_ c: CGContext) {
    c.setLineWidth(84)
    c.setStrokeColor(paper)
    c.move(to: CGPoint(x: 270, y: 690))
    c.addLine(to: CGPoint(x: 448, y: 512))
    c.addLine(to: CGPoint(x: 270, y: 334))
    c.strokePath()
    c.setStrokeColor(coral)
    for radius in [150.0, 300.0] {
        c.addArc(center: CGPoint(x: 470, y: 512), radius: radius, startAngle: -.pi / 4, endAngle: .pi / 4, clockwise: false)
        c.strokePath()
    }
}

// Full bleed: Discord rounds the corners itself.
try draw("logo") { c in
    c.setFillColor(ink)
    c.fill(CGRect(x: 0, y: 0, width: 1024, height: 1024))
    mark(c)
}
// macOS expects its own margin and corners.
try draw("app-icon") { c in
    c.addPath(CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), cornerWidth: 185, cornerHeight: 185, transform: nil))
    c.setFillColor(ink)
    c.fillPath()
    c.translateBy(x: 102, y: 102)
    c.scaleBy(x: 0.8, y: 0.8)
    mark(c)
}

func badge(_ name: String, _ color: Int, _ body: @escaping (CGContext) -> Void) throws {
    try draw(name, 512) { c in
        c.setFillColor(rgb(color))
        c.fillEllipse(in: CGRect(x: 0, y: 0, width: 512, height: 512))
        c.setFillColor(CGColor(gray: 1, alpha: 1))
        c.setStrokeColor(CGColor(gray: 1, alpha: 1))
        body(c)
    }
}
try badge("working", 0x1F9D61) { c in
    for x in [136.0, 256, 376] { c.fillEllipse(in: CGRect(x: x - 42, y: 214, width: 84, height: 84)) }
}
try badge("waiting", 0xD97706) { c in
    c.setLineWidth(72)
    c.move(to: CGPoint(x: 256, y: 384))
    c.addLine(to: CGPoint(x: 256, y: 246))
    c.strokePath()
    c.fillEllipse(in: CGRect(x: 214, y: 104, width: 84, height: 84))
}
try badge("idle", 0x64748B) { c in
    c.setLineWidth(68)
    for x in [194.0, 318] {
        c.move(to: CGPoint(x: x, y: 342))
        c.addLine(to: CGPoint(x: x, y: 170))
        c.strokePath()
    }
}
