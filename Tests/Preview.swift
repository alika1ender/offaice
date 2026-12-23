#if TESTING
  import AppKit
  import ImageIO
  import SpriteKit
  import UniformTypeIdentifiers

  // Reproducible, fully local demo. Uses the same animated nodes as the app. No provider calls.
  func officePreview(_ office: Office) {
    guard ProcessInfo.processInfo.environment["OFFICE_PREVIEW"] == "1",
      let view = office.scene.view
    else { return }
    let scene = office.scene
    let target = URL(fileURLWithPath: "build/office-motion.gif")
    let count = 108
    let out = CGImageDestinationCreateWithURL(
      target as CFURL, UTType.gif.identifier as CFString, count, nil)!
    CGImageDestinationSetProperties(
      out, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
    let attributes =
      [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: 0.1]] as CFDictionary
    let size = CGRect(x: 0, y: 0, width: 768, height: 480)
    let start = CACurrentMediaTime() + 8
    var staff = office.agents
    func change(_ i: Int, _ status: String, _ tool: String = "") {
      staff[i].status = status
      staff[i].tool = tool
      scene.sync(staff, selected: nil, floor: 0)
    }
    for i in 0..<count {
      autoreleasepool {
        switch i {
        case 4: change(0, "tool", "Read")
        case 11: change(1, "tool", "Edit")
        case 18: change(2, "tool", "Bash")
        case 27: change(4, "thinking")
        case 36: change(3, "waiting")
        case 42: change(0, "tool", "Edit")
        case 52: change(2, "thinking")
        case 58: change(3, "tool", "Edit")
        case 63: change(1, "idle")
        case 68: change(4, "idle")
        case 75: change(0, "idle")
        case 81: change(2, "idle")
        case 91: change(3, "idle")
        default: break
        }
        scene.update(start + Double(i) * 0.1)
        let copy = SKNode()
        for n in scene.children where !(n is SKCameraNode) {
          copy.addChild(n.copy() as! SKNode)
        }
        copy.setScale(2)
        let picture = view.texture(from: copy, crop: size)!.cgImage()
        let context = CGContext(
          data: nil, width: 768, height: 480, bitsPerComponent: 8, bytesPerRow: 0,
          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        context.setFillColor(NSColor(hex: 0xf1f0eb).cgColor)
        context.fill(size)
        context.interpolationQuality = .none
        context.draw(picture, in: size)
        let frame = context.makeImage()!
        CGImageDestinationAddImage(out, frame, attributes)
      }
    }
    precondition(CGImageDestinationFinalize(out))
    let source = CGImageSourceCreateWithURL(target as CFURL, nil)!
    precondition(CGImageSourceGetCount(source) == count)
    for i in [0, 29, 43, 61, 103] {
      let img = CGImageSourceCreateImageAtIndex(source, i, nil)!
      precondition(img.width == 768 && img.height == 480)
      let bitmap = NSBitmapImageRep(cgImage: img)
      try! bitmap.representation(using: .png, properties: [:])!.write(
        to: URL(fileURLWithPath: "build/motion-\(i).png"))
    }
    print("SpriteKit preview ·", count, "frames OK")
  }
#endif
