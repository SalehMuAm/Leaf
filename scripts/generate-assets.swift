#!/usr/bin/env swift
// Regenerate Leaf's icon and welcome document using only macOS frameworks.
import AppKit
import CoreGraphics
import PDFKit

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let resources = root.appendingPathComponent("Resources", isDirectory: true)
let scratch = root.appendingPathComponent(".build/leaf-assets", isDirectory: true)
try FileManager.default.createDirectory(at: resources, withIntermediateDirectories: true)
try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)

extension NSColor {
    convenience init(hex: UInt32) {
        self.init(calibratedRed: CGFloat((hex >> 16) & 255) / 255,
                  green: CGFloat((hex >> 8) & 255) / 255,
                  blue: CGFloat(hex & 255) / 255, alpha: 1)
    }
}

let marigold = NSColor(hex: 0xF2B531)
let ink = NSColor(hex: 0x1D1609)
let cloth = NSColor(hex: 0xB93C1A)
let coverBlue = NSColor(hex: 0x1F3FA8)
let muted = NSColor(hex: 0x6A6358)
let hairline = NSColor(hex: 0xDAD4C8)

func shape(_ points: [(CGFloat, CGFloat)]) -> NSBezierPath {
    let path = NSBezierPath()
    path.move(to: NSPoint(x: points[0].0, y: points[0].1))
    points.dropFirst().forEach { path.line(to: NSPoint(x: $0.0, y: $0.1)) }
    path.close()
    path.lineJoinStyle = .round
    return path
}

func withShadow(_ alpha: CGFloat, x: CGFloat, y: CGFloat, blur: CGFloat, _ draw: () -> Void) {
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(alpha)
    shadow.shadowOffset = NSSize(width: x, height: y)
    shadow.shadowBlurRadius = blur
    shadow.set()
    draw()
    NSGraphicsContext.restoreGraphicsState()
}

/// A page with its cloth cover swinging closed over it, in a 1024-point square.
/// Shadow offsets ignore the context's scale, so they take it as an argument.
func book(scale: CGFloat, detailed: Bool) {
    let page = NSRect(x: 284, y: 252, width: 470, height: 540)
    withShadow(0.30, x: 0, y: -12 * scale, blur: 26 * scale) {
        NSColor.white.setFill()
        page.fill()
    }
    // The fore-edge: the other leaves, showing past the first.
    if detailed {
        for index in 0..<4 {
            NSColor(hex: index % 2 == 0 ? 0xCFC8BA : 0xF6F1E6).setFill()
            NSRect(x: page.maxX + CGFloat(index) * 9, y: page.minY + CGFloat(index + 1) * 5,
                   width: 9, height: page.height - CGFloat(index + 1) * 10).fill()
        }
    }
    let cover = shape([(page.minX, page.minY), (page.minX, page.maxY), (566, page.maxY + 76), (566, page.minY - 76)])
    NSGraphicsContext.saveGraphicsState()
    page.clip()
    withShadow(0.42, x: 26 * scale, y: 0, blur: 44 * scale) { coverBlue.setFill(); cover.fill() }
    NSGraphicsContext.restoreGraphicsState()
    NSGradient(starting: NSColor(hex: 0x162E80), ending: NSColor(hex: 0x2A4FC4))!.draw(in: cover, angle: 0)
    // The hinge, pressed into the cloth beside the spine.
    if detailed {
        NSColor.black.withAlphaComponent(0.28).setFill()
        shape([(316, 244), (316, 800), (326, 803), (326, 241)]).fill()
    }
}

func icon(size: Int, appIcon: Bool) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size,
                              bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                              isPlanar: false, colorSpaceName: .deviceRGB,
                              bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSColor.clear.setFill()
    NSRect(x: 0, y: 0, width: size, height: size).fill()
    let scale = CGFloat(size) / 1024
    NSGraphicsContext.current!.cgContext.scaleBy(x: scale, y: scale)
    if appIcon {
        let tile = NSBezierPath(roundedRect: NSRect(x: 82, y: 92, width: 860, height: 860), xRadius: 192, yRadius: 192)
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.23)
        shadow.shadowOffset = NSSize(width: 0, height: -20)
        shadow.shadowBlurRadius = 24
        shadow.set()
        marigold.setFill()
        tile.fill()
        NSGraphicsContext.restoreGraphicsState()
        NSGradient(starting: NSColor(hex: 0xF9C64E), ending: NSColor(hex: 0xEDA91F))!.draw(in: tile, angle: -90)
    }
    book(scale: scale, detailed: size >= 64)
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let iconset = scratch.appendingPathComponent("Leaf.iconset", isDirectory: true)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    try icon(size: size, appIcon: true).write(to: iconset.appendingPathComponent("icon_\(size)x\(size).png"))
    try icon(size: size * 2, appIcon: true).write(to: iconset.appendingPathComponent("icon_\(size)x\(size)@2x.png"))
}
try icon(size: 512, appIcon: false).write(to: resources.appendingPathComponent("LeafMark.png"))
// An ICNS container of native PNG representations also works in headless builds.
func bigEndian(_ value: Int) -> Data {
    var integer = UInt32(value).bigEndian
    return withUnsafeBytes(of: &integer) { Data($0) }
}
var iconEntries = Data()
for (type, size) in [("icp4", 16), ("icp5", 32), ("icp6", 64), ("ic07", 128),
                     ("ic08", 256), ("ic09", 512), ("ic10", 1024), ("ic11", 32),
                     ("ic12", 64), ("ic13", 256), ("ic14", 512)] {
    let pixels = icon(size: size, appIcon: true)
    iconEntries.append(type.data(using: .ascii)!)
    iconEntries.append(bigEndian(pixels.count + 8))
    iconEntries.append(pixels)
}
var iconFile = "icns".data(using: .ascii)!
iconFile.append(bigEndian(iconEntries.count + 8))
iconFile.append(iconEntries)
try iconFile.write(to: resources.appendingPathComponent("Leaf.icns"))

let pageWidth: CGFloat = 612
let pageHeight: CGFloat = 792
let margin: CGFloat = 66
let contentWidth = pageWidth - margin * 2
let pdfData = NSMutableData()
let consumer = CGDataConsumer(data: pdfData)!
var mediaBox = CGRect(x: 0, y: 0, width: pageWidth, height: pageHeight)
let context = CGContext(consumer: consumer, mediaBox: &mediaBox, [
    kCGPDFContextTitle: "Welcome to Leaf",
    kCGPDFContextAuthor: "Leaf",
    kCGPDFContextCreator: "Leaf for macOS"
] as CFDictionary)!

enum Face { case stamp, body, label }

func font(_ size: CGFloat, _ face: Face) -> NSFont {
    switch face {
    case .stamp: return NSFont.systemFont(ofSize: size, weight: .black, width: .compressed)
    case .body: return NSFont(name: "Charter-Roman", size: size) ?? NSFont.systemFont(ofSize: size)
    case .label: return NSFont.systemFont(ofSize: size, weight: .semibold)
    }
}

@discardableResult
func text(_ value: String, x: CGFloat = margin, top: CGFloat, width: CGFloat = contentWidth, size: CGFloat = 14,
          _ face: Face = .body, color: NSColor = ink, leading: CGFloat = 1.4, alignment: NSTextAlignment = .left) -> CGFloat {
    let paragraph = NSMutableParagraphStyle()
    paragraph.minimumLineHeight = size * leading
    paragraph.maximumLineHeight = size * leading
    paragraph.alignment = alignment
    let string = NSAttributedString(string: value, attributes: [
        .font: font(size, face), .foregroundColor: color, .paragraphStyle: paragraph
    ])
    let options: NSString.DrawingOptions = [.usesLineFragmentOrigin, .usesFontLeading]
    let measured = string.boundingRect(with: NSSize(width: width, height: 600), options: options).height
    string.draw(with: NSRect(x: x, y: pageHeight - top - measured, width: width, height: measured), options: options)
    return measured
}

func rule(top: CGFloat, x: CGFloat = margin, width: CGFloat = contentWidth) {
    hairline.setFill()
    NSRect(x: x, y: pageHeight - top, width: width, height: 0.75).fill()
}

func page(_ number: Int, ground: NSColor = .white, _ draw: () -> Void) {
    context.beginPDFPage(nil)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
    ground.setFill()
    NSRect(x: 0, y: 0, width: pageWidth, height: pageHeight).fill()
    draw()
    if number > 1 { text("\(number)", top: 730, size: 11, color: muted) }
    NSGraphicsContext.restoreGraphicsState()
    context.endPDFPage()
}

/// A small window with one part of the cover in view.
func windowSketch(top: CGFloat, _ part: String) {
    let frame = NSRect(x: margin, y: pageHeight - top - 128, width: 100, height: 128)
    let outline = NSBezierPath(roundedRect: frame, xRadius: 6, yRadius: 6)
    NSGraphicsContext.saveGraphicsState()
    outline.addClip()
    NSColor(hex: 0xF7F4EE).setFill()
    frame.fill()
    hairline.setFill()
    for line in 0..<9 where line != 4 {
        NSRect(x: frame.minX + 16, y: frame.maxY - 28 - CGFloat(line) * 10, width: line % 4 == 3 ? 42 : 68, height: 2.5).fill()
    }
    cloth.setFill()
    switch part {
    case "top": NSRect(x: frame.minX, y: frame.maxY - 14, width: frame.width, height: 14).fill()
    case "left": NSRect(x: frame.minX, y: frame.minY, width: 44, height: frame.height).fill()
    default:
        for leaf in 0..<30 {
            let distance = abs(CGFloat(leaf) - 12)
            let width = 5 + 13 * exp(-distance * distance / 14)
            NSRect(x: frame.maxX - width, y: frame.maxY - 6 - CGFloat(leaf) * 4, width: width, height: 1.6).fill()
        }
    }
    NSGraphicsContext.restoreGraphicsState()
    NSColor(hex: 0xBDB5A6).setStroke()
    outline.lineWidth = 0.75
    outline.stroke()
}

page(1, ground: marigold) {
    text("This is\nthe page.\nThe rest is\nbehind it.", top: 60, width: 520, size: 104, .stamp, leading: 0.9)
    text("Leaf shows your PDF and nothing else. Move the pointer to an edge of the window and the controls come to you. Move away and they go.",
         top: 560, width: 400, size: 17, leading: 1.45)
    text("Press the right arrow key to turn the page.", top: 690, size: 13, .label)
}

page(2) {
    text("Reach for an edge", top: 62, size: 46, .stamp, leading: 1)
    let edges: [(String, String, String)] = [
        ("top", "Top", "The way back to your shelf, the page number, find, page size and layout, mark up, and a menu for everything else. Type a page number to go straight there."),
        ("left", "Left", "The cover: contents, every page in miniature, and find. Click the pin to keep it open while you work."),
        ("right", "Right", "The edge of the book, one line for each page. Click to jump, or drag to riffle through.")
    ]
    for (index, edge) in edges.enumerated() {
        let top = CGFloat(150 + index * 172)
        windowSketch(top: top, edge.0)
        text(edge.1, x: 196, top: top - 2, width: 350, size: 26, .stamp, color: cloth, leading: 1.1)
        text(edge.2, x: 196, top: top + 34, width: 350, size: 14, leading: 1.5)
    }
    text("Prefer to see the controls all the time? Choose Read, then Keep Controls in View.", top: 672, size: 13, color: muted)
}

page(3) {
    text("Set the page your way", top: 62, size: 46, .stamp, leading: 1)
    text("The two letters at the top of the window open the reading settings.", top: 126, size: 14)
    let settings: [(String, String)] = [
        ("Fit page", "The whole page at once. A window opens in the shape of its first page, so nothing is wasted."),
        ("Fit width", "The page fills the window from side to side. Good for small type."),
        ("Fit height", "Top and bottom both stay in view, useful for wide pages and slides."),
        ("Layout", "Scroll down, scroll sideways, turn one page at a time, or see two facing pages."),
        ("Around the page", "When the window is larger than the page, choose what surrounds it: the cover cloth, or a warm, light or dark ground.")
    ]
    for (index, setting) in settings.enumerated() {
        let top = CGFloat(186 + index * 96)
        rule(top: top)
        text(setting.0, top: top + 16, width: 150, size: 20, .stamp, color: cloth, leading: 1.15)
        text(setting.1, x: 226, top: top + 17, width: 320, size: 14, leading: 1.5)
    }
}

page(4) {
    text("Write in the margins", top: 62, size: 46, .stamp, leading: 1)
    text("Select the sentence below. Highlight, Note and Copy appear beside it.", top: 126, size: 14)
    text("A pencil mark in a margin is a letter to whoever opens the book next, and that is usually you.",
         top: 176, width: 460, size: 25, leading: 1.36)
    rule(top: 312)
    text("Draw", top: 330, width: 150, size: 20, .stamp, color: cloth, leading: 1.15)
    text("The pencil at the top of the window brings out a tray with a pen, shapes and arrows. Press Escape to put it away.", x: 226, top: 331, width: 320, leading: 1.5)
    rule(top: 416)
    text("Type", top: 434, width: 150, size: 20, .stamp, color: cloth, leading: 1.15)
    text("Add a text box from the same tray. Drag it to move it, double-click it to edit.", x: 226, top: 435, width: 320, leading: 1.5)
    rule(top: 500)
    text("Save", top: 518, width: 150, size: 20, .stamp, color: cloth, leading: 1.15)
    text("Save appears beside the title once you change something. Save As leaves the original as it was. Marks are saved in the PDF, so other apps can show them too.", x: 226, top: 519, width: 320, leading: 1.5)
    rule(top: 622)
    text("Leaf adds marks and arranges pages. It does not rewrite the words already in a PDF.", top: 640, size: 13, color: muted)
}

page(5) {
    text("Without the pointer", top: 62, size: 46, .stamp, leading: 1)
    let keys: [(String, String)] = [
        ("Turn the page", "← →"), ("Find", "⌘F"), ("Next match", "⌘G"),
        ("Fit page, width, height", "⌘0  ⌘1  ⌘2"), ("Actual size", "⌘3"), ("Zoom in, zoom out", "⌘+  ⌘−"),
        ("Highlight the selection", "⇧⌘H"), ("Add a note", "⇧⌘N"), ("Add a text box", "⇧⌘T"), ("Draw", "⇧⌘D"),
        ("Rotate the page", "⇧⌘R"), ("Keep the cover open", "⌃⌘S"), ("Keep controls in view", "⇧⌘F"), ("Back to the shelf", "⇧⌘W")
    ]
    for (index, key) in keys.enumerated() {
        let top = CGFloat(140 + index * 37)
        rule(top: top)
        text(key.0, top: top + 9, width: 300, size: 15)
        text(key.1, x: 366, top: top + 9, width: 180, size: 14, .label, color: cloth, leading: 1.5, alignment: .right)
    }
}

context.closePDF()
let document = PDFDocument(data: pdfData as Data)!
let outline = PDFOutline()
let contents = ["This is the page", "Reach for an edge", "Set the page your way", "Write in the margins", "Without the pointer"]
for (index, title) in contents.enumerated() {
    let child = PDFOutline()
    child.label = title
    child.destination = PDFDestination(page: document.page(at: index)!, at: NSPoint(x: 0, y: pageHeight))
    outline.insertChild(child, at: index)
}
document.outlineRoot = outline
guard document.write(to: resources.appendingPathComponent("Welcome.pdf")) else { fatalError("Could not write welcome PDF") }
print("Generated Resources/Leaf.icns, Resources/LeafMark.png, and Resources/Welcome.pdf (\(document.pageCount) pages).")
