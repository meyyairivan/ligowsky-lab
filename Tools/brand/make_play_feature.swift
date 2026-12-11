// Makes the Google Play feature graphic (1024 x 500, 24-bit PNG, no transparency). Not shipped in either app.
//   swift Tools/brand/make_play_feature.swift "build/store/play/03 Feature graphic/feature-1024x500.png"
// Run from the repository root. The emblem comes from the app icon; the name is set in Bebas Neue and the line in
// Inter, the app's own fonts. See docs/android/play-store.md, section 5.
import AppKit
import CoreText

let icon = "LIGOWSKY/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png"
let fonts = "Packages/TrapDesign/Sources/TrapDesign/Resources/Fonts"
let name = [("LIGOWSKY ", (6.0, 92.0, 122.0)), ("LAB", (254.0, 88.0, 2.0))]   // the logo's blue and orange
let line = "Trap shot timer & scorecard"                                     // the approved App Store subtitle
let ink = (38.0, 42.0, 48.0)
let size = CGSize(width: 1024, height: 500)
let emblemWidth: CGFloat = 400, gap: CGFloat = 44, nameSize: CGFloat = 104, lineSize: CGFloat = 27

func color(_ c: (Double, Double, Double)) -> CGColor {
    CGColor(srgbRed: c.0 / 255, green: c.1 / 255, blue: c.2 / 255, alpha: 1)
}

func font(_ file: String, _ points: CGFloat) -> CTFont {
    let url = URL(fileURLWithPath: "\(fonts)/\(file)") as CFURL
    guard let descriptors = CTFontManagerCreateFontDescriptorsFromURL(url) as? [CTFontDescriptor],
          let first = descriptors.first else { fatalError("font not found: \(file)") }
    return CTFontCreateWithFontDescriptor(first, points, nil)
}

/// The box of everything in the icon that is not its white ground.
func emblemBox(_ image: CGImage) -> CGRect {
    let w = image.width, h = image.height
    var pixels = [UInt8](repeating: 0, count: w * h * 4)
    let ctx = CGContext(data: &pixels, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
    var minX = w, maxX = 0, minY = h, maxY = 0
    for y in 0..<h {
        for x in 0..<w {
            let i = (y * w + x) * 4
            if pixels[i] < 240 || pixels[i + 1] < 240 || pixels[i + 2] < 240 {
                minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
            }
        }
    }
    return CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1).insetBy(dx: -6, dy: -6)
}

guard CommandLine.arguments.count == 2 else { fatalError("usage: make_play_feature.swift <out.png>") }
guard let source = NSImage(contentsOfFile: icon)?.cgImage(forProposedRect: nil, context: nil, hints: nil),
      let emblem = source.cropping(to: emblemBox(source)) else { fatalError("icon not found: \(icon)") }

let nameFont = font("BebasNeue_400Regular.ttf", nameSize)
let nameText = NSMutableAttributedString()
for (part, rgb) in name {
    nameText.append(NSAttributedString(string: part, attributes: [
        .font: nameFont, .foregroundColor: NSColor(cgColor: color(rgb)) ?? .black, .kern: 2.0,
    ]))
}
let lineText = NSAttributedString(string: line, attributes: [
    .font: font("Inter_500Medium.ttf", lineSize), .foregroundColor: NSColor(cgColor: color(ink)) ?? .black,
])
let nameLine = CTLineCreateWithAttributedString(nameText)
let subLine = CTLineCreateWithAttributedString(lineText)
let nameBounds = CTLineGetBoundsWithOptions(nameLine, .useGlyphPathBounds)
let subBounds = CTLineGetBoundsWithOptions(subLine, .useGlyphPathBounds)

let ctx = CGContext(data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0,
                    space: CGColorSpace(name: CGColorSpace.sRGB)!,
                    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
ctx.fill(CGRect(origin: .zero, size: size))
ctx.interpolationQuality = .high

// The emblem and the text block side by side, centred as one group.
let emblemHeight = emblemWidth * CGFloat(emblem.height) / CGFloat(emblem.width)
let textWidth = max(nameBounds.width, subBounds.width)
let left = (size.width - (emblemWidth + gap + textWidth)) / 2
ctx.draw(emblem, in: CGRect(x: left, y: (size.height - emblemHeight) / 2, width: emblemWidth, height: emblemHeight))

let between: CGFloat = 22
let blockHeight = nameBounds.height + between + subBounds.height
let textLeft = left + emblemWidth + gap
let subBase = (size.height - blockHeight) / 2 - subBounds.minY
let nameBase = (size.height - blockHeight) / 2 + subBounds.height + between - nameBounds.minY
ctx.textPosition = CGPoint(x: textLeft - nameBounds.minX, y: nameBase)
CTLineDraw(nameLine, ctx)
ctx.textPosition = CGPoint(x: textLeft - subBounds.minX + 2, y: subBase)
CTLineDraw(subLine, ctx)

guard let image = ctx.makeImage(),
      let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
    fatalError("could not make the picture")
}
do {
    try png.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
} catch {
    fatalError("could not write \(CommandLine.arguments[1])")
}
print("left margin \(Int(left)), group width \(Int(emblemWidth + gap + textWidth)), name width \(Int(nameBounds.width))")
