#!/usr/bin/env swift
import AppKit
import Foundation

let root = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : FileManager.default.currentDirectoryPath, isDirectory: true)
let iconPreviewURL = root.appendingPathComponent("build/AppIcon-preview.png")
let outputURL = root.appendingPathComponent("assets/readme-cover.png")

guard let iconImg = NSImage(contentsOf: iconPreviewURL),
      let iconCG = iconImg.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
    fputs("Error: build/AppIcon-preview.png not found. Run build-app.sh or build-dmg.sh first.\n", stderr)
    exit(1)
}

let w = 2400
let h = 1120
guard let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: w,
    pixelsHigh: h,
    bitsPerSample: 8,
    samplesPerPixel: 4,
    hasAlpha: true,
    isPlanar: false,
    colorSpaceName: .deviceRGB,
    bytesPerRow: 0,
    bitsPerPixel: 0
), let ctx = NSGraphicsContext(bitmapImageRep: rep) else {
    exit(1)
}

NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = ctx
let cg = ctx.cgContext
cg.interpolationQuality = .high
let colorSpace = CGColorSpaceCreateDeviceRGB()

// 1. Calm Apple studio background (cool alabaster -> soft mist silver-blue, zero AI purple)
let bgColors = [
    CGColor(red: 0.968, green: 0.975, blue: 0.990, alpha: 1.0),
    CGColor(red: 0.922, green: 0.941, blue: 0.972, alpha: 1.0)
] as CFArray
if let grad = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0.0, 1.0]) {
    cg.drawLinearGradient(
        grad,
        start: CGPoint(x: 0, y: CGFloat(h)),
        end: CGPoint(x: CGFloat(w), y: 0),
        options: []
    )
}

// Soft subtle daylight sky-blue studio glow behind right-side floating panel
let glowColors = [
    CGColor(red: 0.16, green: 0.54, blue: 1.0, alpha: 0.13),
    CGColor(red: 0.16, green: 0.54, blue: 1.0, alpha: 0.0)
] as CFArray
if let radial = CGGradient(colorsSpace: colorSpace, colors: glowColors, locations: [0.0, 1.0]) {
    cg.drawRadialGradient(
        radial,
        startCenter: CGPoint(x: 1700, y: 560),
        startRadius: 40,
        endCenter: CGPoint(x: 1700, y: 560),
        endRadius: 680,
        options: []
    )
}

// Subtle architectural dot grid for tactile depth
cg.setFillColor(CGColor(red: 0.08, green: 0.14, blue: 0.28, alpha: 0.045))
for gx in stride(from: 64, to: w - 40, by: 48) {
    for gy in stride(from: 64, to: h - 40, by: 48) {
        cg.fillEllipse(in: CGRect(x: gx, y: gy, width: 3, height: 3))
    }
}

// 2. Left Column: Brand Identity (App Icon + Cue Wordmark + Crisp Tagline + Pills)
let leftX: CGFloat = 152

// App icon (already macOS squircle masked with shadow)
let iconSize: CGFloat = 206
let iconRect = CGRect(x: leftX - 18, y: 690, width: iconSize, height: iconSize)
cg.draw(iconCG, in: iconRect)

// Brand Title "Cue"
let titleAttrs: [NSAttributedString.Key: Any] = [
    .font: NSFont.systemFont(ofSize: 104, weight: .bold),
    .foregroundColor: NSColor(red: 0.09, green: 0.10, blue: 0.12, alpha: 1.0),
    .kern: -2.4
]
NSAttributedString(string: "Cue", attributes: titleAttrs)
    .draw(at: NSPoint(x: leftX, y: 552))

// Chinese + English crisp tagline
let zhSubAttrs: [NSAttributedString.Key: Any] = [
    .font: NSFont.systemFont(ofSize: 38, weight: .medium),
    .foregroundColor: NSColor(red: 0.24, green: 0.27, blue: 0.32, alpha: 1.0)
]
NSAttributedString(string: "按下快捷键，Prompt 直接落进输入框", attributes: zhSubAttrs)
    .draw(at: NSPoint(x: leftX, y: 472))

let enSubAttrs: [NSAttributedString.Key: Any] = [
    .font: NSFont.systemFont(ofSize: 28, weight: .regular),
    .foregroundColor: NSColor(red: 0.45, green: 0.49, blue: 0.56, alpha: 1.0)
]
NSAttributedString(string: "A minimal native macOS prompt launcher.", attributes: enSubAttrs)
    .draw(at: NSPoint(x: leftX, y: 416))

// Subtle native keyboard shortcut + spec pills
func drawPill(text: String, x: CGFloat, y: CGFloat, dark: Bool = false) -> CGFloat {
    let attrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: 23, weight: .medium),
        .foregroundColor: dark
            ? NSColor.white
            : NSColor(red: 0.22, green: 0.25, blue: 0.31, alpha: 1.0)
    ]
    let str = NSAttributedString(string: text, attributes: attrs)
    let sz = str.size()
    let padX: CGFloat = 22
    let pillH: CGFloat = 50
    let pillW = sz.width + padX * 2
    let rect = CGRect(x: x, y: y, width: pillW, height: pillH)
    let path = CGPath(roundedRect: rect, cornerWidth: 14, cornerHeight: 14, transform: nil)

    cg.saveGState()
    if dark {
        cg.setFillColor(CGColor(red: 0.10, green: 0.11, blue: 0.13, alpha: 0.92))
        cg.addPath(path)
        cg.fillPath()
    } else {
        cg.setFillColor(CGColor(gray: 1.0, alpha: 0.78))
        cg.addPath(path)
        cg.fillPath()
        cg.setStrokeColor(CGColor(red: 0.08, green: 0.12, blue: 0.22, alpha: 0.10))
        cg.setLineWidth(1.5)
        cg.addPath(path)
        cg.strokePath()
    }
    cg.restoreGState()

    str.draw(at: NSPoint(x: x + padX, y: y + (pillH - sz.height) / 2 + 1))
    return pillW
}

var px = leftX
px += drawPill(text: "⌥ Space", x: px, y: 316, dark: true) + 16
px += drawPill(text: "macOS 14+", x: px, y: 316) + 16
px += drawPill(text: "Native Swift", x: px, y: 316) + 16
_ = drawPill(text: "Local-First", x: px, y: 316)

// 3. Right Column: Authentic Floating Cue Picker Panel Mockup
let panelW: CGFloat = 1040
let panelH: CGFloat = 716
let panelX: CGFloat = 1210
let panelY: CGFloat = 202
let panelRect = CGRect(x: panelX, y: panelY, width: panelW, height: panelH)
let panelPath = CGPath(roundedRect: panelRect, cornerWidth: 28, cornerHeight: 28, transform: nil)

// Deep natural Apple window elevation shadow
cg.saveGState()
cg.setShadow(
    offset: CGSize(width: 0, height: -28),
    blur: 68,
    color: CGColor(red: 0.05, green: 0.11, blue: 0.24, alpha: 0.18)
)
cg.setFillColor(CGColor(red: 0.99, green: 0.992, blue: 0.996, alpha: 0.94))
cg.addPath(panelPath)
cg.fillPath()
cg.restoreGState()

// Crisp 1.5px macOS hairline rim
cg.saveGState()
cg.addPath(panelPath)
cg.setStrokeColor(CGColor(red: 0.08, green: 0.10, blue: 0.16, alpha: 0.11))
cg.setLineWidth(1.5)
cg.strokePath()
cg.restoreGState()

// Clip interior
cg.saveGState()
cg.addPath(panelPath)
cg.clip()

// Search bar row at top of panel
let searchH: CGFloat = 104
let searchTopY = panelRect.maxY - searchH

// Search icon circle + handle
cg.setStrokeColor(CGColor(red: 0.48, green: 0.51, blue: 0.56, alpha: 1.0))
cg.setLineWidth(3.2)
cg.setLineCap(.round)
let magCenter = CGPoint(x: panelX + 46, y: searchTopY + searchH / 2 + 2)
cg.strokeEllipse(in: CGRect(x: magCenter.x - 11, y: magCenter.y - 11, width: 22, height: 22))
cg.beginPath()
cg.move(to: CGPoint(x: magCenter.x + 8, y: magCenter.y - 8))
cg.addLine(to: CGPoint(x: magCenter.x + 15, y: magCenter.y - 15))
cg.strokePath()

// Search placeholder + blinking blue caret
cg.setFillColor(CGColor(red: 0.10, green: 0.48, blue: 0.98, alpha: 0.95))
cg.fill(CGRect(x: panelX + 78, y: searchTopY + 34, width: 3.5, height: 36))

let searchPlaceholder = NSAttributedString(
    string: "搜索 Prompt…",
    attributes: [
        .font: NSFont.systemFont(ofSize: 30, weight: .regular),
        .foregroundColor: NSColor(red: 0.62, green: 0.65, blue: 0.70, alpha: 1.0)
    ]
)
searchPlaceholder.draw(at: NSPoint(x: panelX + 90, y: searchTopY + 33))

// Right '+' and gear minimal symbols
let plusStr = NSAttributedString(
    string: "+",
    attributes: [
        .font: NSFont.systemFont(ofSize: 34, weight: .light),
        .foregroundColor: NSColor(red: 0.45, green: 0.48, blue: 0.53, alpha: 1.0)
    ]
)
plusStr.draw(at: NSPoint(x: panelRect.maxX - 112, y: searchTopY + 30))

let gearStr = NSAttributedString(
    string: "⚙",
    attributes: [
        .font: NSFont.systemFont(ofSize: 28, weight: .regular),
        .foregroundColor: NSColor(red: 0.52, green: 0.55, blue: 0.60, alpha: 1.0)
    ]
)
gearStr.draw(at: NSPoint(x: panelRect.maxX - 60, y: searchTopY + 33))

// Divider below search bar
cg.setFillColor(CGColor(red: 0.08, green: 0.10, blue: 0.15, alpha: 0.08))
cg.fill(CGRect(x: panelX, y: searchTopY, width: panelW, height: 1.5))

// Prompt rows
struct MockRow {
    let title: String
    let preview: String
    let shortcut: String
    let pinned: Bool
    let selected: Bool
}

let rows: [MockRow] = [
    MockRow(
        title: "代码审查（找真问题）",
        preview: "请直接审查下面的改动，只指出真正的 bug、边界条件、并发安全或性能隐患…",
        shortcut: "⌘1",
        pinned: true,
        selected: true
    ),
    MockRow(
        title: "先分析方案，暂不改代码",
        preview: "先不要修改任何文件。请阅读相关代码后，用简洁的要点说明根因和修改方案…",
        shortcut: "⌘2",
        pinned: true,
        selected: false
    ),
    MockRow(
        title: "文字润色（克制自然）",
        preview: "请帮我润色下面这段文字，保持原意、语气自然克制、删掉冗余修饰词…",
        shortcut: "⌘3",
        pinned: false,
        selected: false
    ),
    MockRow(
        title: "提炼核心要点",
        preview: "请将以下内容提炼为 3-5 条核心结论，每条不超过两句话，优先保留关键决策…",
        shortcut: "⌘4",
        pinned: false,
        selected: false
    ),
    MockRow(
        title: "翻译为地道英文",
        preview: "请将下面的中文翻译为简洁、地道、符合母语习惯的英文，用于日常工作沟通…",
        shortcut: "⌘5",
        pinned: false,
        selected: false
    )
]

let rowH: CGFloat = 104
var rowY = searchTopY - 14 - rowH
for row in rows {
    let rRect = CGRect(x: panelX + 14, y: rowY, width: panelW - 28, height: rowH - 4)
    if row.selected {
        let rPath = CGPath(roundedRect: rRect, cornerWidth: 16, cornerHeight: 16, transform: nil)
        cg.setFillColor(CGColor(red: 0.09, green: 0.11, blue: 0.16, alpha: 0.07))
        cg.addPath(rPath)
        cg.fillPath()
    }

    var titleX = rRect.minX + 24
    if row.pinned {
        cg.setFillColor(CGColor(red: 0.16, green: 0.52, blue: 0.98, alpha: 0.85))
        cg.fillEllipse(in: CGRect(x: titleX, y: rRect.maxY - 38, width: 10, height: 10))
        titleX += 20
    }

    NSAttributedString(
        string: row.title,
        attributes: [
            .font: NSFont.systemFont(ofSize: 27, weight: .medium),
            .foregroundColor: NSColor(red: 0.10, green: 0.11, blue: 0.13, alpha: 1.0)
        ]
    ).draw(at: NSPoint(x: titleX, y: rRect.maxY - 47))

    NSAttributedString(
        string: row.preview,
        attributes: [
            .font: NSFont.systemFont(ofSize: 22, weight: .regular),
            .foregroundColor: NSColor(red: 0.45, green: 0.48, blue: 0.53, alpha: 1.0)
        ]
    ).draw(at: NSPoint(x: rRect.minX + 24, y: rRect.minY + 18))

    let scStr = NSAttributedString(
        string: row.shortcut,
        attributes: [
            .font: NSFont.monospacedSystemFont(ofSize: 22, weight: .regular),
            .foregroundColor: NSColor(red: 0.56, green: 0.59, blue: 0.64, alpha: 1.0)
        ]
    )
    let scSize = scStr.size()
    scStr.draw(at: NSPoint(x: rRect.maxX - scSize.width - 24, y: rRect.midY - scSize.height / 2))

    rowY -= rowH
}

// Footer bar
let footerH: CGFloat = 66
cg.setFillColor(CGColor(red: 0.08, green: 0.10, blue: 0.15, alpha: 0.025))
cg.fill(CGRect(x: panelX, y: panelY, width: panelW, height: footerH))
cg.setFillColor(CGColor(red: 0.08, green: 0.10, blue: 0.15, alpha: 0.08))
cg.fill(CGRect(x: panelX, y: panelY + footerH, width: panelW, height: 1.5))

NSAttributedString(
    string: "点击或 ↵ 填入  ·  ⇧ 仅复制  ·  ⌘E 编辑",
    attributes: [
        .font: NSFont.systemFont(ofSize: 21, weight: .regular),
        .foregroundColor: NSColor(red: 0.53, green: 0.56, blue: 0.61, alpha: 1.0)
    ]
).draw(at: NSPoint(x: panelX + 34, y: panelY + 20))

let hkFooter = NSAttributedString(
    string: "⌥ Space",
    attributes: [
        .font: NSFont.monospacedSystemFont(ofSize: 21, weight: .medium),
        .foregroundColor: NSColor(red: 0.53, green: 0.56, blue: 0.61, alpha: 1.0)
    ]
)
let hkSize = hkFooter.size()
hkFooter.draw(at: NSPoint(x: panelRect.maxX - hkSize.width - 34, y: panelY + 20))

cg.restoreGState()
NSGraphicsContext.restoreGraphicsState()

guard let png = rep.representation(using: .png, properties: [:]) else {
    exit(1)
}
try png.write(to: outputURL)
print("Generated cover banner: \(outputURL.path)")
