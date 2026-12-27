import AppKit

let path = CommandLine.arguments[1]
for d in [16, 32, 128, 256, 512] {
  for scale in [1, 2] {
    let n = d * scale
    let rep = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: n, pixelsHigh: n, bitsPerSample: 8, samplesPerPixel: 4,
      hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let ctx = NSGraphicsContext.current!.cgContext
    ctx.scaleBy(x: CGFloat(n) / 1024, y: CGFloat(n) / 1024)
    let frame = NSRect(x: 92, y: 92, width: 840, height: 840)
    let bg = NSBezierPath(roundedRect: frame, xRadius: 188, yRadius: 188)
    ctx.saveGState()
    ctx.setShadow(
      offset: .init(width: 0, height: -16), blur: 24,
      color: NSColor.black.withAlphaComponent(0.32).cgColor)
    NSColor.systemIndigo.setFill()
    bg.fill()
    ctx.restoreGState()
    NSGradient(
      starting: NSColor(srgbRed: 0.18, green: 0.22, blue: 0.65, alpha: 1),
      ending: NSColor(srgbRed: 0.45, green: 0.44, blue: 1, alpha: 1))!.draw(in: bg, angle: 70)
    func shape(_ points: [(Int, Int)], _ color: NSColor) {
      let p = NSBezierPath()
      for (i, x) in points.enumerated() {
        let v = NSPoint(x: x.0, y: x.1)
        if i == 0 { p.move(to: v) } else { p.line(to: v) }
      }
      p.close()
      p.lineJoinStyle = .round
      p.lineWidth = 24
      color.set()
      p.fill()
      p.stroke()
    }
    shape([(224, 528), (787, 772), (563, 224), (487, 452), (691, 685), (440, 461)], .white)
    shape(
      [(245, 244), (324, 394), (398, 407), (382, 326)],
      NSColor(srgbRed: 0.41, green: 0.98, blue: 0.86, alpha: 1))
    NSGraphicsContext.restoreGraphicsState()
    let name = "icon_\(d)x\(d)" + (scale == 2 ? "@2x" : "") + ".png"
    try rep.representation(using: .png, properties: [:])!.write(
      to: URL(fileURLWithPath: path + "/" + name))
  }
}

func be(_ n: Int) -> Data {
  var u = UInt32(n).bigEndian
  return withUnsafeBytes(of: &u) { Data($0) }
}
var chunks = Data()
for (type, name) in [
  ("icp4", "16x16"), ("ic11", "16x16@2x"), ("icp5", "32x32"), ("ic12", "32x32@2x"),
  ("ic07", "128x128"), ("ic13", "128x128@2x"), ("ic08", "256x256"), ("ic14", "256x256@2x"),
  ("ic09", "512x512"), ("ic10", "512x512@2x"),
] {
  let image = try Data(contentsOf: URL(fileURLWithPath: path + "/icon_" + name + ".png"))
  chunks.append(Data(type.utf8) + be(8 + image.count) + image)
}
try (Data("icns".utf8) + be(8 + chunks.count) + chunks).write(
  to: URL(fileURLWithPath: CommandLine.arguments[2]))
