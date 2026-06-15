import AppKit
import CoreGraphics
import Foundation

// Tegner et app-ikon (stemmegaffel med grønne tupper) til en 1024x1024 PNG.
// Bruk: makeicon <utfil.png>

let px = 1024
let S = CGFloat(px)
let cs = CGColorSpaceCreateDeviceRGB()
guard let ctx = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8,
                          bytesPerRow: 0, space: cs,
                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
    fatalError("Kunne ikke lage CGContext")
}

// Topp-ned koordinathjelper (CGContext har origo nederst til venstre).
func rectTD(_ x: CGFloat, _ yTop: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
    CGRect(x: x, y: S - yTop - h, width: w, height: h)
}
func roundRect(_ r: CGRect, _ rad: CGFloat) {
    ctx.addPath(CGPath(roundedRect: r, cornerWidth: rad, cornerHeight: rad, transform: nil))
    ctx.fillPath()
}

ctx.clear(CGRect(x: 0, y: 0, width: S, height: S))

// Bakgrunn: avrundet «squircle» med vertikal gradient
let margin: CGFloat = 76
let bg = CGRect(x: margin, y: margin, width: S - 2*margin, height: S - 2*margin)
ctx.saveGState()
ctx.addPath(CGPath(roundedRect: bg, cornerWidth: 200, cornerHeight: 200, transform: nil))
ctx.clip()
let grad = CGGradient(colorsSpace: cs,
                      colors: [CGColor(red: 0.13, green: 0.16, blue: 0.21, alpha: 1),
                               CGColor(red: 0.06, green: 0.08, blue: 0.11, alpha: 1)] as CFArray,
                      locations: [0, 1])!
ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: S), end: CGPoint(x: 0, y: 0), options: [])
ctx.restoreGState()

// Stemmegaffel i lyst sølv, med myk slagskygge
let light = CGColor(red: 0.91, green: 0.93, blue: 0.96, alpha: 1)
ctx.setFillColor(light)
ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 30,
              color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.45))

roundRect(rectTD(366, 290, 86, 270), 43)   // venstre arm
roundRect(rectTD(572, 290, 86, 270), 43)   // høyre arm
roundRect(rectTD(366, 525, 292, 86), 43)   // åk
roundRect(rectTD(469, 590, 86, 145), 30)   // stilk
ctx.fillEllipse(in: rectTD(448, 681, 128, 128)) // fot

// Grønne tupper med glød (= «i stem»)
ctx.setShadow(offset: .zero, blur: 34,
              color: CGColor(red: 0.15, green: 0.82, blue: 0.48, alpha: 0.9))
ctx.setFillColor(CGColor(red: 0.16, green: 0.84, blue: 0.50, alpha: 1))
ctx.fillEllipse(in: rectTD(366, 248, 86, 86))
ctx.fillEllipse(in: rectTD(572, 248, 86, 86))

guard let image = ctx.makeImage() else { fatalError("makeImage feilet") }
let rep = NSBitmapImageRep(cgImage: image)
guard let png = rep.representation(using: .png, properties: [:]) else { fatalError("PNG feilet") }
let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon_1024.png"
try png.write(to: URL(fileURLWithPath: out))
print("Skrev \(out)")
