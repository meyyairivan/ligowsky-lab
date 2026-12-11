import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// Makes the launcher icon's foreground for a dark ground: Android's dark launch screen (Android 12 and later with the
// app's Dark theme on, ADR-029). The crosshair is drawn dark grey for a white ground and disappears on black, so its
// grey pixels become light grey, as `make_transparent.swift --dark` does for the logo of Sign in. Nothing else changes.
//
// Reads  ligowsky_flutter/app/android/app/src/main/res/mipmap-<density>/ic_launcher_foreground.png
// writes ligowsky_flutter/app/android/app/src/main/res/mipmap-<density>/ic_launcher_foreground_dark.png
// Run it from the repository root after Scripts/android-icons.py has made the foregrounds:
//   swift Tools/brand/make_launch_icon_dark.swift [preview folder]
// With a preview folder it also writes the xxxhdpi result on black there (not shipped).
let res = "ligowsky_flutter/app/android/app/src/main/res"
let preview = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : nil

func write(_ image: CGImage, _ path: String) {
    let out = CGImageDestinationCreateWithURL(URL(fileURLWithPath: path) as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(out, image, nil)
    CGImageDestinationFinalize(out)
}

for density in ["mdpi", "hdpi", "xhdpi", "xxhdpi", "xxxhdpi"] {
    let folder = "\(res)/mipmap-\(density)"
    guard let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: "\(folder)/ic_launcher_foreground.png") as CFURL, nil),
          let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else { fatalError("no foreground in \(folder)") }
    let w = img.width, h = img.height
    let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
    let p = ctx.data!.assumingMemoryBound(to: UInt8.self)
    // the crosshair's box in the 108 dp layer (the logo is 56 % of the layer wide, centred): right of the middle,
    // around the clay. Rows run top-down in the bitmap.
    // (the bottom arc reaches 0.57 of the height and the left arc starts at 0.59 of the width)
    let box = (x0: 0.585, x1: 0.80, y0: 0.38, y1: 0.578)
    var changed = 0
    for y in Int(box.y0 * Double(h))...Int(box.y1 * Double(h)) {
        for x in Int(box.x0 * Double(w))...Int(box.x1 * Double(w)) {
            let i = (y * w + x) * 4
            let alpha = Double(p[i + 3]) / 255
            if alpha <= 0 { continue }
            let c = (0..<3).map { Double(p[i + $0]) / alpha }          // straight colour
            // grey and dark: the crosshair's ink (the clay and the ribbon are orange, the chips too)
            // and, where the arc runs into the ribbon's shadow at the bottom left, its darker, slightly brown end
            let spread = c.max()! - c.min()!, level = c.reduce(0, +) / 3
            guard (spread < 40 && level < 150) || (spread < 70 && level < 90) else { continue }
            let v = max(170, 255 - c.reduce(0, +) / 3)
            for k in 0..<3 { p[i + k] = UInt8((v * alpha).rounded()) }
            changed += 1
        }
    }
    write(ctx.makeImage()!, "\(folder)/ic_launcher_foreground_dark.png")
    print("\(folder)/ic_launcher_foreground_dark.png \(w)x\(h), \(changed) pixels lightened")
    if let preview, density == "xxxhdpi" {
        try? FileManager.default.createDirectory(atPath: preview, withIntermediateDirectories: true)
        let on = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                           space: CGColorSpace(name: CGColorSpace.sRGB)!,
                           bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        on.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
        on.fill(CGRect(x: 0, y: 0, width: w, height: h))
        on.draw(ctx.makeImage()!, in: CGRect(x: 0, y: 0, width: w, height: h))
        write(on.makeImage()!, "\(preview)/launch-icon-dark-on-black.png")
        on.fill(CGRect(x: 0, y: 0, width: w, height: h))
        on.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
        write(on.makeImage()!, "\(preview)/launch-icon-before-on-black.png")
    }
}
