// Renders the app icon (an original raised-hand drawing) to a 1024x1024 PNG.
// Usage: swift scripts/make-icon.swift <output.png>
import AppKit

let size: CGFloat = 1024
let out = CommandLine.arguments.dropFirst().first ?? "icon_1024.png"

let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size),
                           bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                           colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let ctx = NSGraphicsContext.current!.cgContext

// Work in top-left coordinates.
ctx.translateBy(x: 0, y: size)
ctx.scaleBy(x: 1, y: -1)

func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: a)
}
let space = CGColorSpaceCreateDeviceRGB()

// MARK: Background: macOS-style rounded square with a soft blue-violet gradient
let bgRect = CGRect(x: 100, y: 100, width: 824, height: 824)
let bgPath = CGPath(roundedRect: bgRect, cornerWidth: 185, cornerHeight: 185, transform: nil)

ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: 12), blur: 28, color: rgb(0x000000, 0.35))
ctx.addPath(bgPath); ctx.setFillColor(rgb(0x4B5BEA)); ctx.fillPath()
ctx.restoreGState()

ctx.saveGState()
ctx.addPath(bgPath); ctx.clip()
let bgGradient = CGGradient(colorsSpace: space, colors: [rgb(0x6C7BFF), rgb(0x3B2FA8)] as CFArray, locations: [0, 1])!
ctx.drawLinearGradient(bgGradient, start: CGPoint(x: 512, y: 100), end: CGPoint(x: 512, y: 924), options: [])
// subtle top glow
let glow = CGGradient(colorsSpace: space, colors: [rgb(0xFFFFFF, 0.18), rgb(0xFFFFFF, 0)] as CFArray, locations: [0, 1])!
ctx.drawRadialGradient(glow, startCenter: CGPoint(x: 512, y: 180), startRadius: 0,
                       endCenter: CGPoint(x: 512, y: 180), endRadius: 520, options: [])
ctx.restoreGState()

// MARK: Hand shapes (palm + 4 splayed fingers + thumb)
func capsule(from base: CGPoint, length: CGFloat, width: CGFloat, angleDeg: CGFloat) -> CGPath {
    // A finger growing upward from `base`, rotated by angle (positive = leaning right).
    var t = CGAffineTransform(translationX: base.x, y: base.y).rotated(by: angleDeg * .pi / 180)
    let rect = CGRect(x: -width / 2, y: -length, width: width, height: length + width / 2)
    return CGPath(roundedRect: rect, cornerWidth: width / 2, cornerHeight: width / 2, transform: &t)
}

let fingerW: CGFloat = 84
var shapes: [CGPath] = []
// palm
shapes.append(CGPath(roundedRect: CGRect(x: 350, y: 480, width: 330, height: 300),
                     cornerWidth: 130, cornerHeight: 130, transform: nil))
// fingers: index, middle, ring, pinky (bases inside the palm, tips spread)
shapes.append(capsule(from: CGPoint(x: 398, y: 560), length: 300, width: fingerW, angleDeg: -11))
shapes.append(capsule(from: CGPoint(x: 482, y: 545), length: 340, width: fingerW, angleDeg: -3))
shapes.append(capsule(from: CGPoint(x: 565, y: 550), length: 315, width: fingerW, angleDeg: 5))
shapes.append(capsule(from: CGPoint(x: 638, y: 580), length: 245, width: 78, angleDeg: 14))
// thumb, angled out to the left
shapes.append(capsule(from: CGPoint(x: 425, y: 680), length: 275, width: 96, angleDeg: -52))

let handPath = CGMutablePath()
shapes.forEach { handPath.addPath($0) }

// Drop shadow under the whole hand
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: 18), blur: 30, color: rgb(0x14105A, 0.45))
ctx.setFillColor(rgb(0xE59A1C))
for s in shapes { ctx.addPath(s); ctx.fillPath() }
ctx.restoreGState()

// Outline: stroke every piece thickly, then fill on top, leaving only the outer silhouette outlined
ctx.setStrokeColor(rgb(0xC9780E))
ctx.setLineWidth(26)
ctx.setLineJoin(.round)
for s in shapes { ctx.addPath(s); ctx.strokePath() }

// Fill with emoji-yellow gradient
ctx.saveGState()
for s in shapes { ctx.addPath(s) }
ctx.clip()
let skin = CGGradient(colorsSpace: space, colors: [rgb(0xFFE36E), rgb(0xFFC93C), rgb(0xF7A928)] as CFArray,
                      locations: [0, 0.55, 1])!
ctx.drawLinearGradient(skin, start: CGPoint(x: 512, y: 190), end: CGPoint(x: 512, y: 800), options: [])
// soft highlight on the upper-left
let shine = CGGradient(colorsSpace: space, colors: [rgb(0xFFFFFF, 0.35), rgb(0xFFFFFF, 0)] as CFArray, locations: [0, 1])!
ctx.drawRadialGradient(shine, startCenter: CGPoint(x: 440, y: 420), startRadius: 0,
                       endCenter: CGPoint(x: 440, y: 420), endRadius: 260, options: [])
ctx.restoreGState()

// Palm crease for a bit of character
ctx.setStrokeColor(rgb(0xD98A16, 0.7))
ctx.setLineWidth(12)
ctx.setLineCap(.round)
ctx.move(to: CGPoint(x: 455, y: 690))
ctx.addQuadCurve(to: CGPoint(x: 600, y: 650), control: CGPoint(x: 530, y: 705))
ctx.strokePath()

NSGraphicsContext.current = nil
let data = rep.representation(using: .png, properties: [:])!
try! data.write(to: URL(fileURLWithPath: out))
print("wrote \(out)")
