// Makes the Google Play store icon (512 x 512, 32-bit PNG) from the app icon. Not shipped in either app.
//   swift Tools/brand/make_play_icon.swift LIGOWSKY/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png "build/store/play/02 Icon/icon-512.png"
// See docs/android/play-store.md, section 4.
import AppKit
let a = CommandLine.arguments
let src = NSImage(contentsOfFile: a[1])!
let cg = src.cgImage(forProposedRect: nil, context: nil, hints: nil)!
let ctx = CGContext(data: nil, width: 512, height: 512, bitsPerComponent: 8, bytesPerRow: 0,
                    space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
ctx.interpolationQuality = .high
ctx.draw(cg, in: CGRect(x: 0, y: 0, width: 512, height: 512))
let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: a[2]))
