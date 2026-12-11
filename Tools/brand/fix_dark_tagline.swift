import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

// Redraws the tagline of the dark-ground logo (9 Dec 2026). In ligowsky-logo-dark.png the line under the wordmark had
// lost most of its letters ("• ANCE • INTEL GENCE"): PRECISION, half of PERFORMANCE and the left rule were gone.
// This clears the tagline band and draws "PRECISION • PERFORMANCE • INTELLIGENCE" again between two orange rules, in
// Inter SemiBold (the app's font), near-white with orange dots, centred where the old line stood and as wide.
//
//   swift Tools/brand/fix_dark_tagline.swift <in.png> <out.png> [rows]
//
// Geometry is for the 711 x 356 dark logo (LigowskyLogo.imageset, app/assets/brand) and scales with the width.
// `rows` moves the band up (negative) or down for a copy cropped differently: the website's logo-ligowsky-dark.png
// (711 x 351) takes -2.
let args = CommandLine.arguments
guard args.count == 3 || args.count == 4 else { print("usage: fix_dark_tagline.swift <in.png> <out.png> [rows]"); exit(2) }
let shift = args.count == 4 ? CGFloat(Double(args[3]) ?? 0) : 0
let here = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
let fontURL = here.appendingPathComponent("../../Packages/TrapDesign/Sources/TrapDesign/Resources/Fonts/Inter_600SemiBold.ttf")

let img = CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithURL(URL(fileURLWithPath: args[1]) as CFURL, nil)!, 0, nil)!
let w = img.width, h = img.height
let k = CGFloat(w) / 711                       // the measurements below are for the 711 px wide logo
let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                    space: CGColorSpace(name: CGColorSpace.sRGB)!,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))

// the band the old line stood in: rows 280-300 from the top (empty above and below it)
let bandTop = 279 * k + shift, bandBottom = 301 * k + shift
let flip = { (y: CGFloat) in CGFloat(h) - y }     // CoreGraphics counts rows from the bottom
ctx.clear(CGRect(x: 0, y: flip(bandBottom), width: CGFloat(w), height: bandBottom - bandTop))

// what the old line measured: caps 285-296, rules 4-5 px high at 289-293, from x 42 to 673 (centre 357)
let capTop = 285 * k + shift, capBottom = 296.5 * k + shift
let left = 42 * k, right = 673 * k
let ruleLength = 59 * k, ruleGap = 14 * k, dotGap = 10 * k, dotSize = 9 * k

guard let descriptors = CTFontManagerCreateFontDescriptorsFromURL(fontURL as CFURL) as? [CTFontDescriptor],
      let descriptor = descriptors.first else { print("Inter SemiBold not found at \(fontURL.path)"); exit(1) }
let probe = CTFontCreateWithFontDescriptor(descriptor, 100, nil)
let size = (capBottom - capTop) / (CTFontGetCapHeight(probe) / 100)
let font = CTFontCreateWithFontDescriptor(descriptor, size, nil)

let ink = CGColor(srgbRed: 0xE8 / 255.0, green: 0xEA / 255.0, blue: 0xEC / 255.0, alpha: 1)
let dotColour = CGColor(srgbRed: 0xF0 / 255.0, green: 0x72 / 255.0, blue: 0x08 / 255.0, alpha: 1)
let ruleEnd = CGColor(srgbRed: 0xF0 / 255.0, green: 0x72 / 255.0, blue: 0x08 / 255.0, alpha: 1)
let ruleMid = CGColor(srgbRed: 0xF1 / 255.0, green: 0xA7 / 255.0, blue: 0x18 / 255.0, alpha: 1)

func line(_ text: String, tracking: CGFloat) -> CTLine {
    let attrs: [NSAttributedString.Key: Any] = [
        NSAttributedString.Key(kCTFontAttributeName as String): font,
        NSAttributedString.Key(kCTForegroundColorAttributeName as String): ink,
        NSAttributedString.Key(kCTKernAttributeName as String): tracking,
    ]
    return CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attrs))
}
func width(_ l: CTLine, tracking: CGFloat) -> CGFloat {
    CGFloat(CTLineGetTypographicBounds(l, nil, nil, nil)) - tracking   // no tracking after the last letter
}

// spread the letters so the whole line is as wide as the old one
let words = ["PRECISION", "PERFORMANCE", "INTELLIGENCE"]
let fixed = 2 * (ruleLength + ruleGap) + 2 * (2 * dotGap + dotSize)
var tracking: CGFloat = 0
for _ in 0..<40 {
    let text = words.map { width(line($0, tracking: tracking), tracking: tracking) }.reduce(0, +)
    let miss = (right - left) - fixed - text
    if abs(miss) < 0.25 { break }
    tracking += miss / CGFloat(words.joined().count - words.count)
}

let baseline = flip(capBottom)
let ruleTop = 289 * k + shift, ruleHeight = 4.5 * k
func rule(at x: CGFloat) {
    let rect = CGRect(x: x, y: flip(ruleTop + ruleHeight), width: ruleLength, height: ruleHeight)
    ctx.saveGState()
    ctx.addPath(CGPath(roundedRect: rect, cornerWidth: ruleHeight / 2, cornerHeight: ruleHeight / 2, transform: nil))
    ctx.clip()
    let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: [ruleEnd, ruleMid, ruleEnd] as CFArray,
                              locations: [0, 0.5, 1])!
    ctx.drawLinearGradient(gradient, start: CGPoint(x: rect.minX, y: 0), end: CGPoint(x: rect.maxX, y: 0), options: [])
    ctx.restoreGState()
}
func dot(at x: CGFloat) {
    let centreY = flip((capTop + capBottom) / 2)
    ctx.setFillColor(dotColour)
    ctx.fillEllipse(in: CGRect(x: x, y: centreY - dotSize / 2, width: dotSize, height: dotSize))
}

var x = left
rule(at: x); x += ruleLength + ruleGap
for (i, word) in words.enumerated() {
    if i > 0 { x += dotGap; dot(at: x); x += dotSize + dotGap }
    let l = line(word, tracking: tracking)
    ctx.textPosition = CGPoint(x: x, y: baseline)
    CTLineDraw(l, ctx)
    x += width(l, tracking: tracking)
}
x += ruleGap
rule(at: x)

let out = CGImageDestinationCreateWithURL(URL(fileURLWithPath: args[2]) as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(out, ctx.makeImage()!, nil)
CGImageDestinationFinalize(out)
print(String(format: "wrote %@ %dx%d, Inter SemiBold %.1f px, tracking %.2f px, line ends at %.1f (target %.1f)",
             args[2], w, h, size, tracking, x + ruleLength, right))
