import SpriteKit
import SwiftUI

enum Art {
  static let directory = Bundle.main.resourceURL!.appendingPathComponent("assets")
  static func image(_ name: String) -> NSImage {
    NSImage(contentsOf: directory.appendingPathComponent(name + ".png"))!
  }
  static func frame(_ agent: Agent, _ pose: Int) -> CGImage {
    if agent.parent.isEmpty && FileManager.default.fileExists(atPath: directory.appendingPathComponent("claude.png").path) {
      let index = [0, 2, 4, 5, 1, 6][pose]
      let sheet = image("claude").cgImage(forProposedRect: nil, context: nil, hints: nil)!
      return sheet.cropping(
        to: CGRect(x: index % 8 * 32, y: index / 8 * 32, width: 32, height: 32))!
    }
    let seat = agent.seat
    let sheet = image("agent\(seat % 12)").cgImage(forProposedRect: nil, context: nil, hints: nil)!
    return sheet.cropping(to: CGRect(x: (pose > 3 ? 0 : pose) * 24, y: 0, width: 24, height: 26))!
  }
}

struct MapData: Decodable {
  struct Layer: Decodable {
    struct Object: Decodable {
      struct Property: Decodable { let value: Int }
      let name: String
      let x, y: Int
      let properties: [Property]?
    }
    let objects: [Object]?
    let data: [Int]?
  }
  let width: Int
  let layers: [Layer]
  static let office = try! JSONDecoder().decode(
    Self.self, from: Data(contentsOf: Art.directory.appendingPathComponent("office.tmj")))
  var points: [Layer.Object] { layers[3].objects! }
  func cell(_ name: String, _ seat: Int = 0) -> Int {
    let list = points.filter { $0.name == name }
    let p = list[seat % list.count]
    return p.x / 4 + p.y / 4 * width
  }
  func project(_ n: Int) -> CGPoint {
    let x = n % width
    let y = n / width
    return CGPoint(x: 192 + (x - y) * 4, y: 189 - (x + y) * 2)
  }
  func route(from start: Int, to end: Int) -> [Int] {
    let blocks = layers[2].data!
    var open: Set<Int> = [start]
    var cost = [start: 0]
    var parent = [Int: Int]()
    func estimate(_ n: Int) -> Int {
      cost[n]! + abs(n % width - end % width) + abs(n / width - end / width)
    }
    while let n = open.min(by: { (estimate($0), $0) < (estimate($1), $1) }) {
      if n == end {
        var steps = [Int]()
        var pos = n
        while pos != start {
          steps.append(pos)
          pos = parent[pos]!
        }
        return steps.reversed()
      }
      open.remove(n)
      for k in [n - 1, n + 1, n - width, n + width]
      where blocks.indices.contains(k) && blocks[k] == 0 && abs(k % width - n % width) <= 1 {
        let g = cost[n]! + 1
        if g < cost[k, default: Int.max] {
          cost[k] = g
          parent[k] = n
          open.insert(k)
        }
      }
    }
    return []
  }
}

final class Walker {
  let root = SKNode(), body = SKSpriteNode(), badge = SKNode()
  let shadow = SKShapeNode(ellipseOf: CGSize(width: 21, height: 6))
  var rest = 0
  var cell: Int, target: Int, steps = [Int](), leaving = false, waiting = false
  let frames: [SKTexture]
  init(agent: Agent, at start: Int) {
    cell = start
    target = start
    frames = (0..<6).map { pose in
      let texture = SKTexture(cgImage: Art.frame(agent, pose))
      texture.filteringMode = .nearest
      return texture
    }
    root.name = agent.id
    shadow.fillColor = NSColor.black.withAlphaComponent(0.35)
    shadow.lineWidth = 1
    shadow.position.y = 1
    root.addChild(shadow)
    body.size = frames[0].size()
    body.position.y = agent.parent.isEmpty ? -2 : 0
    body.anchorPoint = CGPoint(x: 0.5, y: 0)
    body.texture = frames[0]
    body.zPosition = 0.1
    root.addChild(body)
    badge.zPosition = 90
    root.addChild(badge)
    move(start)
  }
  func move(_ n: Int) {
    cell = n
    root.position = MapData.office.project(n)
    root.zPosition = (189 - root.position.y) / 2 + 0.5
  }
  func display(_ agent: Agent, selected: Bool) {
    shadow.strokeColor = selected ? .systemYellow : .clear
    badge.removeAllChildren()
    waiting = agent.status == "waiting"
    rest = waiting ? 3 : agent.status == "thinking" ? 4 : agent.status == "tool" ? 5 : 0
    body.texture = frames[rest]
    body.xScale = 1
    badge.position.y = agent.parent.isEmpty ? 3 : 0
    func block(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ color: NSColor) {
      let node = SKSpriteNode(color: color, size: CGSize(width: w, height: h))
      node.anchorPoint = .zero
      node.position = CGPoint(x: x, y: y)
      node.zPosition = CGFloat(badge.children.count) * 0.01
      badge.addChild(node)
    }
    let ink = NSColor(hex: 0x33253e)
    if waiting {
      let gold = NSColor(hex: 0xffdb70)
      block(-7, 29, 15, 14, ink)
      block(-6, 30, 13, 12, gold)
      block(-2, 27, 5, 3, gold)
      block(-1, 35, 3, 5, ink)
      block(-1, 32, 3, 2, ink)
    } else if agent.status != "idle" {
      block(-8, 28, 16, 7, ink)
      for x in [-5, -1, 3] { block(x, 30, 2, 2, NSColor(hex: 0x83efd0)) }
    }
  }
}

final class OfficeScene: SKScene, SKViewDelegate {
  let map = MapData.office
  var walkers = [String: Walker]()
  var onClick: ((String) -> Void)?
  private var dirty = 3, lastStep = 0.0, beat = 0
  private var currentFloor = 0
  override init() {
    super.init(size: CGSize(width: 384, height: 240))
    scaleMode = .aspectFit
    backgroundColor = .clear
    addChild(lens)
    camera = lens
    lens.position = CGPoint(x: 192, y: 120)
    func add(_ name: String, _ x: Int, _ y: Int, _ z: Int, width: Int? = nil, order:Int=0) {
      let t = SKTexture(image: Art.image(name))
      t.filteringMode = .nearest
      let sprite = SKSpriteNode(texture: t)
      sprite.setScale(0.5)
      sprite.anchorPoint = CGPoint(x: 0, y: 1)
      sprite.position = CGPoint(x: x, y: 240 - y)
      sprite.zPosition = CGFloat(z)
      if let width {
        sprite.anchorPoint = CGPoint(x:0.5,y:0)
        sprite.setScale(CGFloat(width)/(2*t.size().width))
        sprite.zPosition += 0.01 + CGFloat(order)*0.001
        t.filteringMode = .linear
      }
      addChild(sprite)
    }
    // A short contact shadow follows the footprint of the isometric platform.
    for i in 1...7 {
      let d = CGFloat(i)
      let outline = CGMutablePath()
      outline.move(to: CGPoint(x: 16 - d, y: 96))
      outline.addLine(to: CGPoint(x: 192, y: 180))
      outline.addLine(to: CGPoint(x: 368 + d, y: 96))
      outline.addLine(to: CGPoint(x: 192, y: 7 - d))
      outline.closeSubpath()
      let shadow = SKShapeNode(path: outline)
      shadow.strokeColor = .clear
      shadow.fillColor = NSColor(hex: 0x3c241b).withAlphaComponent(0.032)
      shadow.zPosition = -2
      addChild(shadow)
    }
    add("floor", 0, 0, -1)
    for (index,item) in map.layers[1].objects!.enumerated() {
      add(item.name,item.x,item.y,item.properties![0].value,width:item.properties!.dropFirst().first?.value,order:index)
    }
  }
  required init?(coder: NSCoder) { fatalError() }
  func sync(_ agents: [Agent], selected: String?, floor: Int, reset: Bool = false) {
    selectedID = selected
    if reset || floor != currentFloor {
      for w in walkers.values { w.root.removeFromParent() }
      walkers.removeAll()
      currentFloor = floor
    }
    let visible = agents.filter { $0.seat / 6 == floor }
    for a in visible where walkers[a.id] == nil {
      let walker = Walker(agent: a, at: map.cell("door"))
      walkers[a.id] = walker
      addChild(walker.root)
    }
    for (id, w) in walkers {
      let agent = visible.first { $0.id == id }
      w.leaving = agent == nil
      var dest = map.cell("door")
      if let a = agent {
        w.display(a, selected: id == selected)
        var place = a.status == "idle" ? "lounge" : "desk"
        if a.status == "tool" {
          if ["Read", "Glob", "Grep", "Search"].contains(where: a.tool.contains) {
            place = "books"
          }
          if ["Bash", "Shell"].contains(where: a.tool.contains) { place = "server" }
        }
        dest = map.cell(place, a.seat % 6)
      } else {
        w.badge.removeAllChildren()
        w.waiting = false
      }
      if dest != w.target {
        w.target = dest
        w.steps = map.route(from: w.cell, to: dest)
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
          w.steps = []
          w.move(dest)
        }
      }
    }
    highlight(nil)
  }
  func wake() { dirty = 3 }
  func view(_ view: SKView, shouldRenderAtTime time: TimeInterval) -> Bool {
    #if !TESTING
      guard let window = view.window, window.occlusionState.contains(.visible) else { return false }
    #endif
    return dirty > 0 || walkers.values.contains { !$0.steps.isEmpty }
  }
  override func update(_ time: TimeInterval) {
    if dirty > 0 { dirty -= 1 }
    // Carry fractional time across frames, including on low-refresh displays.
    if lastStep == 0 || time - lastStep > 0.5 { lastStep = time - 0.05 }
    let count = min(10, Int((time - lastStep + 0.001) / 0.05))
    guard count > 0 || walkers.values.contains(where: { $0.leaving && $0.steps.isEmpty }) else {
      return
    }
    if count > 0 {
      lastStep += Double(count) * 0.05
      beat += count
    }
    for (id, w) in walkers {
      if !w.steps.isEmpty && count > 0 {
        let previousX = w.root.position.x
        for _ in 0..<min(count, w.steps.count) { w.move(w.steps.removeFirst()) }
        w.body.xScale = !w.steps.isEmpty && w.root.position.x < previousX ? -1 : 1
        w.body.texture = w.frames[w.waiting ? 3 : w.steps.isEmpty ? w.rest : 1 + (beat / 2) % 2]
        dirty = 2
      }
      if w.steps.isEmpty && w.leaving {
        w.root.removeFromParent()
        walkers.removeValue(forKey: id)
      }
    }
  }
  private var selectedID: String?
  func highlight(_ id: String?) {
    let active = id.flatMap { walkers[$0] } != nil
    for (key, w) in walkers {
      w.shadow.strokeColor = key == id || key == selectedID ? NSColor(hex: 0xffee89) : .clear
      w.shadow.lineWidth = key == id ? 2 : 1
      w.body.alpha = active && id != key ? 0.65 : 1
    }
    wake()
  }
  private let lens = SKCameraNode()
  private var press: CGPoint?
  private var origin = CGPoint.zero
  private var dragged = false
  func zoomTo(_ percent: Int) {
    lens.setScale(100 / CGFloat(percent))
    pan(lens.position)
  }
  private func pan(_ p: CGPoint) {
    let d = max(0, 1 - lens.xScale)
    lens.position = CGPoint(
      x: 192 + min(192 * d, max(-192 * d, p.x - 192)),
      y: 120 + min(120 * d, max(-120 * d, p.y - 120)))
    wake()
  }
  override func mouseDown(with event: NSEvent) {
    press = event.locationInWindow
    origin = lens.position
    dragged = false
  }
  override func mouseDragged(with event: NSEvent) {
    guard let press, let view, lens.xScale < 1 else { return }
    let scale = lens.xScale / min(view.bounds.width / 384, view.bounds.height / 240)
    let dx = event.locationInWindow.x - press.x
    let dy = event.locationInWindow.y - press.y
    if abs(dx) + abs(dy) > 3 { dragged = true }
    if dragged { pan(CGPoint(x: origin.x - dx * scale, y: origin.y - dy * scale)) }
  }
  override func mouseUp(with event: NSEvent) {
    defer { press = nil }
    guard !dragged, press != nil else { return }
    let p = event.location(in: self)
    for w in walkers.values.sorted(by: { $0.root.zPosition > $1.root.zPosition }) where !w.leaving {
      let loc = w.root.convert(p, from: self)
      if abs(loc.x) <= 12 && loc.y >= 0 && loc.y <= 47 {
        if let id = w.root.name { onClick?(id) }
        return
      }
    }
  }
}

struct Room: NSViewRepresentable {
  let scene: OfficeScene
  func makeNSView(context: Context) -> SKView {
    let v = SKView()
    v.allowsTransparency = true
    v.preferredFramesPerSecond = 30
    v.delegate = scene
    v.presentScene(scene)
    return v
  }
  func updateNSView(_ v: SKView, context: Context) { scene.wake() }
}
