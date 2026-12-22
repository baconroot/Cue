#!/usr/bin/env swift
import AppKit
import Foundation

guard CommandLine.arguments.count >= 3 else {
    fputs("Usage: generate-icon.swift <source-image-png> <output-iconset-dir> [preview-png]\n", stderr)
    exit(1)
}

let sourceURL = URL(fileURLWithPath: CommandLine.arguments[1])
let outputDir = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true)
let previewURL = CommandLine.arguments.count >= 4 ? URL(fileURLWithPath: CommandLine.arguments[3]) : nil

guard let sourceImage = NSImage(contentsOf: sourceURL),
      let sourceCG = sourceImage.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
    fputs("Error: could not load source image at \(sourceURL.path)\n", stderr)
    exit(1)
}

try FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)

let specs: [(name: String, px: Int)] = [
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

/// Apple-authentic continuous superellipse (macOS Big Sur+ / Tahoe app icon shape).
func macOSSquirclePath(in rect: CGRect) -> CGPath {
    let bezier = NSBezierPath(roundedRect: rect, xRadius: rect.width * 0.225, yRadius: rect.height * 0.225)
    let path = CGMutablePath()
    var points = [NSPoint](repeating: .zero, count: 3)
    for i in 0..<bezier.elementCount {
        let type = bezier.element(at: i, associatedPoints: &points)
        switch type {
        case .moveTo:
            path.move(to: points[0])
        case .lineTo:
            path.addLine(to: points[0])
        case .curveTo, .cubicCurveTo:
            path.addCurve(to: points[2], control1: points[0], control2: points[1])
        case .quadraticCurveTo:
            path.addQuadCurve(to: points[1], control: points[0])
        case .closePath:
            path.closeSubpath()
        @unknown default:
            break
        }
    }
    return path
}

func renderMaskedIcon(size: Int, source: CGImage) -> Data? {
    let s = CGFloat(size)
    guard let rep = NSBitmapImageRep(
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
    ) else { return nil }

    NSGraphicsContext.saveGraphicsState()
    guard let ctx = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
    NSGraphicsContext.current = ctx
    let cg = ctx.cgContext
    cg.interpolationQuality = .high

    // Standard Apple macOS icon grid: ~9.7% inset (824/1024 tile size) so icons align visually in Dock & Finder.
    let inset = s * 0.097
    let tileRect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let squircle = macOSSquirclePath(in: tileRect)

    // Subtle macOS icon drop shadow underneath the tile
    cg.saveGState()
    cg.setShadow(
        offset: CGSize(width: 0, height: -s * 0.014),
        blur: s * 0.026,
        color: CGColor(gray: 0.0, alpha: 0.22)
    )
    cg.setFillColor(CGColor(gray: 0.96, alpha: 1.0))
    cg.addPath(squircle)
    cg.fillPath()
    cg.restoreGState()

    // Clip to macOS squircle and draw full-bleed source artwork centered (square crop if needed)
    cg.saveGState()
    cg.addPath(squircle)
    cg.clip()

    let srcW = CGFloat(source.width)
    let srcH = CGFloat(source.height)
    let side = min(srcW, srcH)
    let cropRect = CGRect(
        x: (srcW - side) / 2,
        y: (srcH - side) / 2,
        width: side,
        height: side
    )
    let cropped = source.cropping(to: cropRect) ?? source
    cg.draw(cropped, in: tileRect)
    cg.restoreGState()

    // Subtle hairline border so light ceramic icons stay defined against white Finder backgrounds
    cg.saveGState()
    cg.addPath(squircle)
    cg.setStrokeColor(CGColor(gray: 0.0, alpha: 0.11))
    cg.setLineWidth(max(0.8, s * 0.008))
    cg.strokePath()
    cg.restoreGState()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])
}

for spec in specs {
    if let data = renderMaskedIcon(size: spec.px, source: sourceCG) {
        try data.write(to: outputDir.appendingPathComponent(spec.name))
        if spec.px == 512, spec.name == "icon_512x512.png", let previewURL {
            try data.write(to: previewURL)
        }
    }
}
