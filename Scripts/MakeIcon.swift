// Run from the repository root with: swift Scripts/MakeIcon.swift
import AppKit

let side = 1024
let space = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
                    space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
func rgb(_ hex: Int) -> CGColor {
    CGColor(srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
}
func gradient(_ shades: [Int], start: CGPoint, end: CGPoint) {
    let g = CGGradient(colorsSpace: space, colors: shades.map(rgb) as CFArray, locations: nil)!
    ctx.drawLinearGradient(g, start: start, end: end, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
}
gradient([0x5DAEFF, 0x316DFB, 0x1742DE], start: CGPoint(x: 140, y: 1070), end: CGPoint(x: 860, y: 0))
ctx.setLineCap(.round)
ctx.setLineJoin(.round)
ctx.setLineWidth(90)
ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 22, color: CGColor(srgbRed: 0.03, green: 0.1, blue: 0.55, alpha: 0.22))
ctx.setStrokeColor(rgb(0xFFFFFF))
ctx.addLines(between: [CGPoint(x: 334, y: 684), CGPoint(x: 159, y: 512), CGPoint(x: 334, y: 340)])
ctx.addLines(between: [CGPoint(x: 690, y: 684), CGPoint(x: 865, y: 512), CGPoint(x: 690, y: 340)])
ctx.strokePath()
ctx.setStrokeColor(rgb(0x95F7FF))
ctx.addLines(between: [CGPoint(x: 435, y: 233), CGPoint(x: 589, y: 791)])
ctx.strokePath()
let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
let data = rep.representation(using: .png, properties: [:])!
try data.write(to: URL(fileURLWithPath: "Qingma/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png"))
