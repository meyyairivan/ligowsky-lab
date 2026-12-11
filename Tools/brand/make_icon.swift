import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// Makes the 1024 px app icon (opaque, white) from the LIGOWSKY logo: crops the symbol and centres it.
// usage: swift make_icon.swift <logo.jpeg> <out.png> <cropX> <cropY> <cropW> <cropH> <contentWidth>
// AppIcon as shipped: swift Tools/brand/make_icon.swift logo.jpeg \
//   LIGOWSKY/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png 225 40 1160 438 900
let a = CommandLine.arguments
let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: a[1]) as CFURL, nil)!
let logo = CGImageSourceCreateImageAtIndex(src, 0, nil)!
let crop = CGRect(x: Double(a[3])!, y: Double(a[4])!, width: Double(a[5])!, height: Double(a[6])!)
let part = logo.cropping(to: crop)!
let side = 1024.0
let w = Double(a[7])!
let h = w * crop.height / crop.width
let ctx = CGContext(data: nil, width: Int(side), height: Int(side), bitsPerComponent: 8, bytesPerRow: 0,
                    space: CGColorSpace(name: CGColorSpace.sRGB)!,
                    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
// the logo's own ground colour (top-left corner), so the crop has no visible edge
var px = [UInt8](repeating: 0, count: 4)
let probe = CGContext(data: &px, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
probe.draw(logo.cropping(to: CGRect(x: 8, y: 8, width: 1, height: 1))!, in: CGRect(x: 0, y: 0, width: 1, height: 1))
print("ground rgb \(px[0]) \(px[1]) \(px[2])")
ctx.setFillColor(CGColor(red: CGFloat(px[0]) / 255, green: CGFloat(px[1]) / 255, blue: CGFloat(px[2]) / 255, alpha: 1))
ctx.fill(CGRect(x: 0, y: 0, width: side, height: side))
ctx.interpolationQuality = .high
ctx.draw(part, in: CGRect(x: (side - w) / 2, y: (side - h) / 2, width: w, height: h))
// JPEG ground is near-white, not white: snap near-white to white so the crop has no visible box
let buf = ctx.data!.assumingMemoryBound(to: UInt8.self)
for i in stride(from: 0, to: ctx.bytesPerRow * ctx.height, by: 4) {
    let m = min(buf[i], buf[i + 1], buf[i + 2])
    if m >= 236 { buf[i] = 255; buf[i + 1] = 255; buf[i + 2] = 255 }
    else if m >= 224 {   // soft ramp, no hard ring
        let t = Double(m - 224) / 12
        for c in 0..<3 { buf[i + c] = UInt8(Double(buf[i + c]) + (255 - Double(buf[i + c])) * t) }
    }
}
let out = CGImageDestinationCreateWithURL(URL(fileURLWithPath: a[2]) as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(out, ctx.makeImage()!, nil)
CGImageDestinationFinalize(out)
print("wrote \(a[2]) content \(Int(w))x\(Int(h))")
