#if TESTING
  import Foundation
  import AppKit
  import SpriteKit

  func testNative(_ app: AppDelegate) {
    let office = app.office
    let out = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent(
      "build")
    func capture(_ file: String) {
      let container = app.window.contentView!
      let bitmap = container.bitmapImageRepForCachingDisplay(in: container.bounds)!
      container.cacheDisplay(in: container.bounds, to: bitmap)
      try! bitmap.representation(using: .png, properties: [:])!.write(
        to: out.appendingPathComponent(file + ".png"))
      let view = office.scene.view!
      let artwork = SKNode()
      for node in office.scene.children where !(node is SKCameraNode) {
        artwork.addChild(node.copy() as! SKNode)
      }
      artwork.setScale(2)
      if let texture = view.texture(
        from: artwork, crop: CGRect(x: 0, y: 0, width: 768, height: 480))
      {
        let rep = NSBitmapImageRep(cgImage: texture.cgImage())
        // Metal layers are outside the AppKit bitmap cache. Include the same scene in the preview.
        let rect = view.convert(view.bounds, to: container)
        precondition(rect.width > 300 && rect.height > 230)
        print(file, rect, container.isFlipped)
        let scale = min(rect.width / 384, rect.height / 240)
        let mid = container.isFlipped ? container.bounds.height - rect.midY : rect.midY
        let target = NSRect(
          x: rect.midX - 192 * scale, y: mid - 120 * scale, width: 384 * scale, height: 240 * scale)
        NSGraphicsContext.saveGraphicsState()
        let ctx = NSGraphicsContext(bitmapImageRep: bitmap)!
        NSGraphicsContext.current = ctx
        ctx.cgContext.interpolationQuality = .none
        ctx.cgContext.draw(rep.cgImage!, in: target)
        NSGraphicsContext.restoreGraphicsState()
        try! bitmap.representation(using: .png, properties: [:])!.write(
          to: out.appendingPathComponent(file + ".png"))
        try! rep.representation(using: .png, properties: [:])!.write(
          to: out.appendingPathComponent(file + "-scene.png"))
      }
    }
    let map = MapData.office
    let points = map.points.map { $0.x / 4 + $0.y / 4 * map.width }
    for a in points {
      for b in points where a != b {
        let path = map.route(from: a, to: b)
        precondition(path.last == b && path.allSatisfy { map.layers[2].data![$0] == 0 })
      }
    }
    print("Routes OK")
    loungeTest()
    setbuf(stdout, nil)
    office.dark = false
    office.toggleDemo()
    office.demoTimer?.invalidate()
    // Advance a deterministic clock even if another app covers the test window.
    let startTime = CACurrentMediaTime()
    for tick in 0...80 { office.scene.update(startTime + Double(tick) * 0.05) }
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
      let scene = office.scene
      print(
        "Walker count", scene.walkers.count, "steps", scene.walkers.values.map { $0.steps.count })
      capture("office")
      precondition(scene.walkers.count == 5 && scene.walkers.values.allSatisfy { $0.steps.isEmpty })
      precondition(scene.walkers["demo-1"]!.waiting)
      office.dark = true
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) {
        capture("dark")
        office.dark = false
        office.sidebar = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
          capture("focus")
          office.zoom = 150
          precondition(abs(scene.camera!.xScale - 2.0 / 3.0) < 0.01)
          let regularSize = app.window.frame.size
          app.toggleMini()
          precondition(office.zoom == 100)
          DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) {
            precondition(app.window.level == .floating)
            capture("mini")
            let chatWindow = Chats.shared.window
            precondition(chatWindow?.isVisible != true)
            office.activateAgent("demo-1")
            precondition(Chats.shared.window === chatWindow && chatWindow?.isVisible != true)
            precondition(app.window.level == .normal && app.window.frame.size == regularSize)
            precondition(office.sidebar && office.selected == "demo-1")
            precondition(!office.mini && office.current?.status == "waiting")
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
              capture("detail")
              office.toggleDemo()
              precondition(!office.demo && office.selected == nil && office.floor == 0)
              precondition(office.demoTimer?.isValid != true && office.real.isEmpty)
              print("Mini mode, detail and demo OK")
              if ProcessInfo.processInfo.environment["OFFICE_TEST_ROOT"] != nil {
                office_start(receiveCore)
                office_configure(true)
                DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                  capture("live")
                  print("Core", office.installed, office.real.count, office.logs.map(\.label))
                  let sessions = office.real.filter { $0.id == "test" }
                  precondition(sessions.count == 1)
                  let session = sessions[0]
                  precondition(
                    session.tool == "Read" && session.input == 23 && session.output == 10)
                  office.toggleDemo()
                  precondition(!office.agents.contains { $0.id == session.id })
                  office.toggleDemo()
                  precondition(office.agents.filter { $0.id == session.id }.count == 1)
                  precondition(office.installed)
                  print("Core bridge OK")
                  toolsTest(capture) {
                    office_configure(false)
                    approvalTest { chatTest { studioTest(app, capture) { NSApp.terminate(nil) } } }
                  }
                }
              } else {
                NSApp.terminate(nil)
              }
            }
          }
        }
      }
    }
  }
#endif
