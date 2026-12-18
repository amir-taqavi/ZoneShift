import AppKit
import Foundation

guard CommandLine.arguments.count > 1 else {
    fputs("Usage: swift generate_icon.swift <output_icns_path>\n", stderr)
    exit(1)
}

let outputICNSPath = CommandLine.arguments[1]

func renderIcon(size: Int) -> Data? {
    let s = CGFloat(size)
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: size,
        pixelsHigh: size,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!
    rep.size = NSSize(width: s, height: s)

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    guard let ctx = NSGraphicsContext.current?.cgContext else { return nil }

    let inset = s * 0.08
    let rect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let radius = rect.width * 0.225
    let squircle = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)

    // Soft outer shadow
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.02), blur: s * 0.04, color: NSColor.black.withAlphaComponent(0.28).cgColor)
    ctx.addPath(squircle)
    ctx.setFillColor(NSColor(red: 0.11, green: 0.15, blue: 0.34, alpha: 1.0).cgColor)
    ctx.fillPath()
    ctx.restoreGState()

    // Background rich gradient inside squircle
    ctx.saveGState()
    ctx.addPath(squircle)
    ctx.clip()

    let colors = [
        NSColor(red: 0.13, green: 0.21, blue: 0.56, alpha: 1.0).cgColor,
        NSColor(red: 0.10, green: 0.45, blue: 0.68, alpha: 1.0).cgColor,
        NSColor(red: 0.07, green: 0.64, blue: 0.66, alpha: 1.0).cgColor
    ] as CFArray
    let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0.0, 0.55, 1.0])!
    ctx.drawLinearGradient(
        grad,
        start: CGPoint(x: rect.minX, y: rect.maxY),
        end: CGPoint(x: rect.maxX, y: rect.minY),
        options: []
    )

    // Subtle top sheen
    let sheenRect = CGRect(x: rect.minX, y: rect.midY, width: rect.width, height: rect.height * 0.5)
    let sheenGrad = CGGradient(
        colorsSpace: CGColorSpaceCreateDeviceRGB(),
        colors: [NSColor.white.withAlphaComponent(0.18).cgColor, NSColor.white.withAlphaComponent(0.0).cgColor] as CFArray,
        locations: [0.0, 1.0]
    )!
    ctx.drawLinearGradient(
        sheenGrad,
        start: CGPoint(x: sheenRect.midX, y: sheenRect.maxY),
        end: CGPoint(x: sheenRect.midX, y: sheenRect.minY),
        options: []
    )

    // Inner glass clock face
    let center = CGPoint(x: s / 2, y: s / 2)
    let clockRadius = rect.width * 0.34
    let clockRect = CGRect(x: center.x - clockRadius, y: center.y - clockRadius, width: clockRadius * 2, height: clockRadius * 2)

    ctx.setFillColor(NSColor.white.withAlphaComponent(0.16).cgColor)
    ctx.fillEllipse(in: clockRect)

    // Outer split timezone ring (warm amber arc + cool cyan arc)
    let ringRadius = clockRadius * 1.12
    ctx.setLineWidth(max(1.5, s * 0.032))
    ctx.setLineCap(.round)

    ctx.setStrokeColor(NSColor(red: 1.0, green: 0.78, blue: 0.32, alpha: 0.95).cgColor)
    ctx.addArc(center: center, radius: ringRadius, startAngle: .pi * 0.15, endAngle: .pi * 0.92, clockwise: false)
    ctx.strokePath()

    ctx.setStrokeColor(NSColor(red: 0.52, green: 0.95, blue: 0.96, alpha: 0.95).cgColor)
    ctx.addArc(center: center, radius: ringRadius, startAngle: .pi * 1.15, endAngle: .pi * 1.92, clockwise: false)
    ctx.strokePath()

    // 12 crisp hour ticks
    for i in 0..<12 {
        let angle = CGFloat(i) * (.pi / 6.0)
        let innerR = clockRadius * (i % 3 == 0 ? 0.76 : 0.84)
        let outerR = clockRadius * 0.93
        ctx.setStrokeColor(NSColor.white.withAlphaComponent(i % 3 == 0 ? 0.95 : 0.55).cgColor)
        ctx.setLineWidth(max(1.0, s * (i % 3 == 0 ? 0.018 : 0.010)))
        ctx.move(to: CGPoint(x: center.x + cos(angle) * innerR, y: center.y + sin(angle) * innerR))
        ctx.addLine(to: CGPoint(x: center.x + cos(angle) * outerR, y: center.y + sin(angle) * outerR))
        ctx.strokePath()
    }

    // Hour hand (white)
    ctx.setStrokeColor(NSColor.white.cgColor)
    ctx.setLineWidth(max(1.5, s * 0.034))
    ctx.setLineCap(.round)
    let hourAngle: CGFloat = .pi * 0.72
    ctx.move(to: center)
    ctx.addLine(to: CGPoint(x: center.x + cos(hourAngle) * clockRadius * 0.48, y: center.y + sin(hourAngle) * clockRadius * 0.48))
    ctx.strokePath()

    // Minute hand (white)
    ctx.setLineWidth(max(1.2, s * 0.025))
    let minAngle: CGFloat = .pi * 0.22
    ctx.move(to: center)
    ctx.addLine(to: CGPoint(x: center.x + cos(minAngle) * clockRadius * 0.68, y: center.y + sin(minAngle) * clockRadius * 0.68))
    ctx.strokePath()

    // Shifted second-zone ghost hand (warm gold)
    ctx.setStrokeColor(NSColor(red: 1.0, green: 0.82, blue: 0.35, alpha: 0.95).cgColor)
    ctx.setLineWidth(max(1.0, s * 0.020))
    let shiftAngle: CGFloat = -.pi * 0.35
    ctx.move(to: center)
    ctx.addLine(to: CGPoint(x: center.x + cos(shiftAngle) * clockRadius * 0.58, y: center.y + sin(shiftAngle) * clockRadius * 0.58))
    ctx.strokePath()

    // Center cap
    let capR = max(2.0, s * 0.032)
    ctx.setFillColor(NSColor.white.cgColor)
    ctx.fillEllipse(in: CGRect(x: center.x - capR, y: center.y - capR, width: capR * 2, height: capR * 2))

    // Subtle border stroke
    ctx.restoreGState()
    ctx.addPath(squircle)
    ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.24).cgColor)
    ctx.setLineWidth(max(1.0, s * 0.01))
    ctx.strokePath()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])
}

let icnsChunks: [(ostype: String, px: Int)] = [
    ("icp4", 16),
    ("icp5", 32),
    ("ic11", 32),
    ("ic12", 64),
    ("ic07", 128),
    ("ic13", 256),
    ("ic08", 256),
    ("ic14", 512),
    ("ic09", 512),
    ("ic10", 1024)
]

func bigEndianUInt32(_ value: UInt32) -> Data {
    var be = value.bigEndian
    return Data(bytes: &be, count: 4)
}

var body = Data()
for chunk in icnsChunks {
    guard let pngData = renderIcon(size: chunk.px) else { continue }
    let typeData = Data(chunk.ostype.utf8)
    let chunkLength = UInt32(8 + pngData.count)
    body.append(typeData)
    body.append(bigEndianUInt32(chunkLength))
    body.append(pngData)
}

var icnsData = Data("icns".utf8)
icnsData.append(bigEndianUInt32(UInt32(8 + body.count)))
icnsData.append(body)

let outURL = URL(fileURLWithPath: outputICNSPath)
try FileManager.default.createDirectory(at: outURL.deletingLastPathComponent(), withIntermediateDirectories: true)
try icnsData.write(to: outURL)

if CommandLine.arguments.count > 2, let previewPNG = renderIcon(size: 512) {
    let pngURL = URL(fileURLWithPath: CommandLine.arguments[2])
    try FileManager.default.createDirectory(at: pngURL.deletingLastPathComponent(), withIntermediateDirectories: true)
    try previewPNG.write(to: pngURL)
}

