import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// Removes the white ground of the LIGOWSKY logo ("colour to alpha" against white), so it can sit on any background.
// A pixel composited back over white looks exactly as before; pure white and JPEG near-white become fully clear.
// With `--dark`, the dark-grey parts (tagline, reticle) become light grey, for the dark appearance.
// usage (both files of the LigowskyLogo image set):
//   I=Packages/TrapApp/Sources/TrapApp/Resources/Brand.xcassets/LigowskyLogo.imageset
//   swift Tools/brand/make_transparent.swift logo.jpeg $I/ligowsky-logo.png
//   swift Tools/brand/make_transparent.swift logo.jpeg $I/ligowsky-logo-dark.png --dark
let a = CommandLine.arguments
let dark = a.contains("--dark")
let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: a[1]) as CFURL, nil)!
let img = CGImageSourceCreateImageAtIndex(src, 0, nil)!
let w = img.width, h = img.height
let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                    space: CGColorSpace(name: CGColorSpace.sRGB)!,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
let p = ctx.data!.assumingMemoryBound(to: UInt8.self)
let noise = 12.0          // JPEG speckle on the white ground: treated as white
for i in stride(from: 0, to: w * h * 4, by: 4) {
    let c = (0..<3).map { Double(p[i + $0]) }
    // how far the darkest channel is from white, after the noise floor
    let raw = (255 - c.min()!)
    let alpha = max(0, min(1, (raw - noise) / (255 - noise)))
    if alpha <= 0 { p[i] = 0; p[i + 1] = 0; p[i + 2] = 0; p[i + 3] = 0; continue }
    // un-mix white: colour such that colour·α + white·(1−α) = original; stored premultiplied
    var straight = (0..<3).map { max(0, min(255, (c[$0] - 255 * (1 - alpha)) / alpha)) }
    // dark appearance: the grey parts (tagline, reticle) are drawn dark for a white ground; turn them light grey
    let x = (i / 4) % w, y = (i / 4) / w      // rows run top-down in the bitmap
    let inReticle = x >= 960 * w / 1600 && x <= 1390 * w / 1600 && y >= 40 * h / 800 && y <= 425 * h / 800
    let inTagline = y >= 645 * h / 800 && y <= 715 * h / 800
    if dark && (inReticle || inTagline) && straight.max()! - straight.min()! < 40 {
        let v = 255 - straight.reduce(0, +) / 3
        straight = [v, v, v].map { max(170, $0) }
    }
    for k in 0..<3 { p[i + k] = UInt8((straight[k] * alpha).rounded()) }
    p[i + 3] = UInt8((alpha * 255).rounded())
}
let out = CGImageDestinationCreateWithURL(URL(fileURLWithPath: a[2]) as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(out, ctx.makeImage()!, nil)
CGImageDestinationFinalize(out)
print("wrote \(a[2]) \(w)x\(h)")
