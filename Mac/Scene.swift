import SpriteKit
import SwiftUI

enum Art {
  static let directory = Bundle.main.resourceURL!.appendingPathComponent("assets")
  static func image(_ name: String) -> NSImage {
    NSImage(contentsOf: directory.appendingPathComponent(name + ".png"))!
  }
  static let matrix = image("studio").cgImage(forProposedRect: nil, context: nil, hints: nil)!
  static let portraits = (0..<16).map { index in
    matrix.cropping(to: CGRect(x: 2, y: index * 76 + 2, width: 43, height: 43))!
  }
  static func portrait(_ index: Int) -> CGImage { portraits[max(0, index) % portraits.count] }
  static let poses = (0..<16).map { index in
    (0..<24).map { pose in
      matrix.cropping(to: CGRect(x: pose * 48, y: index * 76, width: 48, height: 76))!
    }
  }
  static func frame(_ agent: Agent, _ pose: Int) -> CGImage {
    poses[max(0, agent.appearance) % 16][pose]
  }
  static var cache = [Int: [SKTexture]]()
  static func textures(_ agent: Agent) -> [SKTexture] {
    if let t = cache[agent.appearance] { return t }
    let frames = (0..<24).map { n -> SKTexture in
      let t = SKTexture(cgImage: frame(agent, n))
      t.filteringMode = .nearest
      return t
    }
    cache[agent.appearance] = frames
    return frames
  }
}
struct MapData: Decodable {
  struct Layer: Decodable {
    struct Object: Decodable {
      struct Property: Decodable {
        let name: String
        let value: Int
      }
      let name: String
      let x, y: Int
      let properties: [Property]?
      func value(_ key: String) -> Int { properties?.first { $0.name == key }?.value ?? 0 }
    }
    let objects: [Object]?
    let data: [Int]?
  }
  let width: Int
  let layers: [Layer]
  static let office = try! JSONDecoder().decode(
    Self.self, from: Data(contentsOf: Art.directory.appendingPathComponent("office.tmj")))
  var points: [Layer.Object] { layers[3].objects! }
  func spot(_ name: String, _ seat: Int = 0) -> Layer.Object {
    let list = points.filter { $0.name == name }
    return list[seat % list.count]
  }
  func cell(_ p: Layer.Object) -> Int { p.x / 4 + p.y / 4 * width }
  func cell(_ name: String, _ seat: Int = 0) -> Int { cell(spot(name, seat)) }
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
  let root = SKNode(), body = SKSpriteNode(), badge = SKNode(), tag = SKNode()
  let label = SKLabelNode(fontNamed: "HelveticaNeue-Bold")
  let shadow = SKShapeNode(ellipseOf: CGSize(width: 17, height: 5))
  var rest = 0, appearance: Int
  var cell: Int, target: Int, steps = [Int](), leaving = false, waiting = false
  var frames: [SKTexture]
  var idle = false, atBreak = false, dozing = false
  var seat = 0, idleSince = 0, freeSince = 0
  // Break spot index, what happens there (0 coffee, 1 books, 2 window) and trips so far.
  var spot = 0, activity = 0, trips = 0
  // 0 on the walkable cell, 1 once settled on the seat beside it.
  var settle: CGFloat = 0
  var company = false
  private(set) var pose = 0
  var place = "", status = ""
  let name: String
  init(agent: Agent, at start: Int) {
    name = agent.id
    cell = start
    target = start
    appearance = agent.appearance
    frames = Art.textures(agent)
    root.name = name
    shadow.fillColor = NSColor(hex: 0x301e27).withAlphaComponent(0.33)
    shadow.lineWidth = 1
    shadow.position.y = 1
    root.addChild(shadow)
    body.size = CGSize(width: 24, height: 38)
    body.position.y = -1
    body.anchorPoint = CGPoint(x: 0.5, y: 0)
    body.texture = frames[0]
    body.zPosition = 0.1
    root.addChild(body)
    badge.zPosition = 110
    root.addChild(badge)
    root.addChild(tag)
    tag.zPosition = 130
    label.fontSize = 26
    label.setScale(0.25)
    label.verticalAlignmentMode = .center
    label.horizontalAlignmentMode = .center
    label.fontColor = NSColor(hex: 0xfffbef)
    move(start)
  }
  var seated: Bool {
    steps.isEmpty && !leaving && (place == "desk" || (place == "lounge" && settle > 0))
  }
  func move(_ n: Int) {
    cell = n
    settle = 0
    root.position = MapData.office.project(n)
    root.zPosition = (189 - root.position.y) / 2 + 0.5
  }
  func sit(_ amount: CGFloat) {
    guard place == "lounge", steps.isEmpty, !leaving, settle < 1 else { return }
    settle = min(1, settle + amount)
    let map = MapData.office
    let from = map.project(cell)
    let chair = map.spot("lounge", seat)
    let to = CGPoint(
      x: CGFloat(chair.value("sx")) / 2, y: 240 - CGFloat(chair.value("sy")) / 2)
    root.position = CGPoint(
      x: from.x + (to.x - from.x) * settle, y: from.y + (to.y - from.y) * settle)
    root.zPosition = (189 - root.position.y) / 2 + 0.5
  }
  func paintTag(_ title: String) {
    let title = title.count <= 15 ? title : String(title.prefix(14)) + "…"
    guard title != label.text else { return }
    tag.removeAllChildren()
    label.text = title
    let size = CGSize(width: ceil(label.frame.width) + 8, height: 11)
    let back = SKShapeNode(rectOf: size, cornerRadius: 3)
    back.strokeColor = NSColor(white: 1, alpha: 0.25)
    back.lineWidth = 0.5
    back.fillColor = NSColor(hex: 0x292633).withAlphaComponent(0.94)
    tag.addChild(back)
    label.zPosition = 1
    tag.addChild(label)
  }
  func display(_ agent: Agent, selected: Bool, beat: Int) {
    let refresh = agent.status != status || appearance != agent.appearance || seat != agent.seat % 6
    if appearance != agent.appearance {
      frames = Art.textures(agent)
      appearance = agent.appearance
    }
    seat = agent.seat % 6
    paintTag(agent.title)
    shadow.strokeColor = selected ? .systemYellow : .clear
    guard refresh else { return }
    status = agent.status
    waiting = status == "waiting"
    idle = status == "idle"
    idleSince = beat
    freeSince = beat
    atBreak = false
    dozing = false
    rest = agent.pose
    badge.removeAllChildren()
    func block(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ color: NSColor) {
      let node = SKSpriteNode(color: color, size: CGSize(width: w, height: h))
      node.anchorPoint = .zero
      node.position = CGPoint(x: x, y: y)
      node.zPosition = CGFloat(badge.children.count) * 0.01
      badge.addChild(node)
    }
    let ink = NSColor(hex: 0x292633)
    if waiting {
      let gold = NSColor(hex: 0xffdb70)
      block(-7, 1, 14, 12, ink)
      block(-6, 0, 12, 14, ink)
      block(-2, -2, 4, 3, ink)
      block(-6, 2, 12, 10, gold)
      block(-5, 1, 10, 12, gold)
      block(-1, -1, 2, 3, gold)
      block(-1, 6, 2, 5, ink)
      block(-1, 3, 2, 2, ink)
    } else if !idle {
      block(-8, 1, 16, 6, ink)
      block(-7, 0, 14, 8, ink)
      for x in [-5, -1, 3] { block(x, 3, 2, 2, NSColor(hex: 0x92eec5)) }
    }
  }
  func doze() {
    guard !dozing else { return }
    dozing = true
    for (x, y, size) in [(6, 0, 18.0), (10, 5, 24.0)] {
      let z = SKLabelNode(fontNamed: "HelveticaNeue-Bold")
      z.text = "z"
      z.fontSize = size
      z.setScale(0.25)
      z.fontColor = NSColor(hex: 0x292633)
      z.position = CGPoint(x: x, y: y)
      badge.addChild(z)
    }
  }
  func render(_ beat: Int, reduced: Bool, heading: CGPoint? = nil) {
    let phase = reduced ? 0 : beat + seat * 49 + appearance * 7
    let blink = phase % 97 >= 93
    let moving = heading != nil && !steps.isEmpty
    let atDesk = seated && place == "desk"
    let resting = seated && place == "lounge"
    let chair = resting ? MapData.office.spot("lounge", seat) : nil
    pose = rest
    var mirror: CGFloat = seat % 3 == 2 ? -1 : 1
    if let h = heading, moving {
      let index = (phase / 2) % 4
      pose = (h.y > 0 ? [10, 12, 11, 12] : [1, 6, 2, 6])[index]
      mirror = h.x < 0 ? -1 : 1
    } else if atDesk {
      // Waiting agents turn around in the chair to face the user.
      pose = waiting ? (blink ? 19 : 18) : (phase / 4) % 2 == 0 ? 13 : 14
      mirror = 1
    } else if let chair {
      mirror = CGFloat(chair.value("face"))
      if dozing {
        pose = 19
      } else if company && !reduced && (beat / 160) % 3 == 1 {
        // Neighbours take turns talking.
        pose = (beat / 40) % 2 == seat % 2 ? 23 : blink ? 19 : 18
      } else if seat % 3 == 1 {
        pose = 22
      } else if seat % 3 == 2 {
        pose = phase % 148 >= 126 ? 21 : 20
      } else {
        pose = blink ? 19 : 18
      }
    } else if atBreak && steps.isEmpty {
      mirror = 1
      switch activity {
      case 0: pose = phase % 148 >= 126 ? 16 : blink ? 15 : 4
      case 1: pose = blink ? 9 : 5
      default: pose = 12
      }
    } else if waiting {
      pose = blink ? 8 : 3
    } else if idle {
      pose = blink ? 7 : 0
    }
    if body.texture !== frames[pose] { body.texture = frames[pose] }
    body.xScale = mirror
    let lift = settle * CGFloat(chair?.value("lift") ?? 0) / 2
    body.position = atDesk ? CGPoint(x: -2.5, y: 1.5) : CGPoint(x: 0, y: lift - 1)
    shadow.position = CGPoint(x: body.position.x, y: atDesk ? 3 : 1)
    badge.position = CGPoint(
      x: body.position.x, y: 37 + (waiting && !reduced && phase % 34 < 12 ? 1 : 0))
    tag.position = CGPoint(x: body.position.x, y: idle ? 42 + lift : waiting ? 59 : 51)
    if !idle && !waiting {
      for (i, dot) in badge.children.dropFirst(2).enumerated() {
        dot.alpha = reduced || (phase / 6) % 3 == i ? 1 : 0.55
      }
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
    // Room keeps the view at the scene ratio, so nothing is cropped or letterboxed in black.
    scaleMode = .aspectFill
    backgroundColor = .clear
    addChild(lens)
    camera = lens
    lens.position = CGPoint(x: 192, y: 120)
    func add(_ name: String, _ x: Int, _ y: Int, _ z: Int, width: Int? = nil, order: Int = 0) {
      let t = SKTexture(image: Art.image(name))
      t.filteringMode = .nearest
      let sprite = SKSpriteNode(texture: t)
      sprite.setScale(0.5)
      sprite.anchorPoint = CGPoint(x: 0, y: 1)
      sprite.position = CGPoint(x: x, y: 240 - y)
      sprite.zPosition = CGFloat(z)
      if let width {
        sprite.anchorPoint = CGPoint(x: 0.5, y: 0)
        sprite.setScale(CGFloat(width) / (2 * t.size().width))
        sprite.zPosition += 0.01 + CGFloat(order) * 0.001
      }
      if name == "floor" { sprite.name = "platform" }
      if name.hasPrefix("desk") { sprite.zPosition += 0.22 }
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
    fixtures()
    for (index, item) in map.layers[1].objects!.enumerated() {
      add(
        item.name, item.x, item.y, item.properties![0].value,
        width: item.properties!.dropFirst().first?.value, order: index)
    }
  }
  required init?(coder: NSCoder) { fatalError() }
  private var reduced: Bool {
    !motion || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
  }
  var motion = true
  private var hoverID: String?
  var namesVisible = false { didSet { highlight(hoverID) } }
  var dark = false {
    didSet {
      guard oldValue != dark else { return }
      if let base = childNode(withName: "platform") as? SKSpriteNode {
        let t = SKTexture(image: Art.image(dark ? "floor-night" : "floor"))
        t.filteringMode = .nearest
        base.texture = t
      }
      for case let node as SKSpriteNode in children
      where node.name != "platform" && node.name != "daylight" {
        node.color = NSColor(hex: 0x746e98)
        node.colorBlendFactor = dark ? 0.21 : 0
      }
      wake()
    }
  }
  private var nextAmbient = 0.0
  func navigate(_ w: Walker, _ place: String) {
    let destination = map.cell(place, place == "break" ? w.spot : w.seat)
    w.place = place
    if destination != w.target {
      w.target = destination
      w.steps = map.route(from: w.cell, to: destination)
    }
    if reduced && !w.steps.isEmpty {
      w.steps = []
      w.move(destination)
    }
    if reduced { w.sit(1) }
    w.render(beat, reduced: reduced)
  }
  // Picks the next break spot nobody else is using or walking to.
  func takeBreak(_ w: Walker) {
    let spots = map.points.filter { $0.name == "break" }
    let taken = Set(walkers.values.filter { $0.atBreak }.map { $0.spot })
    let order = (0..<spots.count).map { ($0 + w.seat + w.trips) % spots.count }
    guard let free = order.first(where: { !taken.contains($0) }) else { return }
    w.spot = free
    w.activity = spots[free].value("activity")
    w.trips += 1
    w.atBreak = true
    navigate(w, "break")
  }
  // Seats close enough to chat across: the sofa and the two armchairs.
  private static let neighbours = [0: [1], 1: [0, 4], 4: [1], 2: [3], 3: [2]]
  func sync(_ agents: [Agent], selected: String?, floor: Int, reset: Bool = false) {
    selectedID = selected
    if reset || currentFloor != floor {
      for w in walkers.values { w.root.removeFromParent() }
      walkers.removeAll()
      currentFloor = floor
      hoverID = nil
    }
    let visible = agents.filter { $0.seat / 6 == floor }
    let populated = walkers.isEmpty
    for a in visible where walkers[a.id] == nil {
      let start = populated ? map.cell("lounge", a.seat % 6) : map.cell("door")
      let w = Walker(agent: a, at: start)
      walkers[a.id] = w
      addChild(w.root)
    }
    for (id, w) in walkers {
      guard let agent = visible.first(where: { $0.id == id }) else {
        w.leaving = true
        w.waiting = false
        w.idle = false
        w.badge.removeAllChildren()
        navigate(w, "door")
        continue
      }
      w.leaving = false
      w.display(agent, selected: id == selected, beat: beat)
      navigate(w, !w.idle ? "desk" : w.atBreak ? "break" : "lounge")
    }
    highlight(hoverID)
  }
  func wake() { dirty = 3 }
  func view(_ view: SKView, shouldRenderAtTime time: TimeInterval) -> Bool {
    #if !TESTING
      guard let window = view.window, window.occlusionState.contains(.visible) else { return false }
    #endif
    if dirty > 0 || walkers.values.contains(where: { !$0.steps.isEmpty }) { return true }
    if !reduced && time >= nextAmbient {
      nextAmbient = time + (walkers.isEmpty ? 0.6 : 0.15)
      return true
    }
    return false
  }
  override func update(_ time: TimeInterval) {
    if dirty > 0 { dirty -= 1 }
    if lastStep == 0 || time - lastStep > 0.7 { lastStep = time - 0.05 }
    let count = min(13, max(0, Int((time - lastStep + 0.001) / 0.05)))
    guard count > 0 || walkers.values.contains(where: { $0.leaving && $0.steps.isEmpty }) else {
      return
    }
    if count > 0 {
      lastStep += Double(count) * 0.05
      beat += count
    }
    let staticDisplay = reduced
    for (id, w) in walkers {
      if staticDisplay && !w.steps.isEmpty {
        w.steps = []
        w.move(w.target)
      }
      if !staticDisplay && w.idle && !w.leaving && w.steps.isEmpty && id != selectedID
        && id != hoverID
      {
        let stay = w.atBreak ? 170 + w.seat * 21 : 420 + ((w.seat * 133 + 97) % 470)
        if !w.atBreak && beat - w.freeSince > 3600 + w.seat * 170 {
          w.doze()
        } else if beat - w.idleSince > stay {
          w.idleSince = beat
          if w.atBreak {
            w.atBreak = false
            navigate(w, "lounge")
          } else {
            takeBreak(w)
          }
        }
      }
      var heading: CGPoint?
      if !w.steps.isEmpty && count > 0 {
        let before = w.root.position
        for _ in 0..<min(count, w.steps.count) { w.move(w.steps.removeFirst()) }
        heading = CGPoint(x: w.root.position.x - before.x, y: w.root.position.y - before.y)
        dirty = 2
      } else if w.place == "lounge" && w.settle < 1 && !w.leaving && count > 0 {
        w.sit(CGFloat(count) * 0.2)
        dirty = 2
      }
      w.company = (Self.neighbours[w.seat] ?? []).contains { seat in
        walkers.values.contains {
          $0.seat == seat && $0.seated && $0.place == "lounge" && !$0.dozing
        }
      }
      if w.steps.isEmpty && w.leaving {
        w.root.removeFromParent()
        walkers.removeValue(forKey: id)
      } else {
        w.render(beat, reduced: staticDisplay, heading: heading)
      }
    }
    if !staticDisplay { animateRoom() }
  }
  private var selectedID: String?
  func highlight(_ id: String?) {
    hoverID = id
    let active = id.flatMap { walkers[$0] } != nil
    for (key, w) in walkers {
      let emphasis = key == id || key == selectedID
      w.shadow.strokeColor = emphasis ? NSColor(hex: 0xffee89) : .clear
      w.shadow.lineWidth = key == id ? 2 : 1
      w.body.alpha = active && id != key ? 0.72 : 1
      w.tag.isHidden = w.leaving || (!emphasis && !namesVisible)
    }
    wake()
  }
  private var signals = [(SKSpriteNode, CGPoint, Int)]()
  private func fixtures() {
    func dot(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ z: CGFloat, _ type: Int, _ color: Int) {
      let node = SKSpriteNode(
        color: NSColor(hex: color), size: CGSize(width: CGFloat(w) / 2, height: CGFloat(h) / 2))
      node.anchorPoint = .zero
      node.position = CGPoint(x: CGFloat(x) / 2, y: 240 - CGFloat(y) / 2)
      node.zPosition = z
      node.name = "daylight"
      addChild(node)
      signals.append((node, node.position, type))
    }
    // Rack lamps, projected with the same isometric grid as Tools/loft.cjs.
    for x in [8.0, 21] {
      for t in [x - 3, x] {
        for j in 0..<5 {
          let lamp = t + (j % 2 == 0 ? 1.875 : 2.25)
          dot(
            Int(384 + 8 * (lamp - 4)), Int(98 + 4 * (lamp + 4)) - 5 - j * 6, 1, 2,
            CGFloat(x) + 3.2, 3, 0x7deeda)
        }
      }
    }
  }
  private func animateRoom() {
    for (i, (node, base, type)) in signals.enumerated() {
      switch type {
      case 1:
        let age = (beat + i * 15) % 45
        node.position = CGPoint(
          x: base.x + CGFloat((age / 8) % 3) - 1, y: base.y + CGFloat(age / 4))
        node.alpha = 0.68 * (1 - CGFloat(age) / 45)
      case 2:
        let age = (beat * 2 + i * 23) % 108
        node.position = CGPoint(
          x: base.x + CGFloat((age / 10) % 3) - 1, y: base.y + CGFloat(age / 4))
        node.alpha = age > 99 ? 0 : 0.75
      default: node.alpha = (beat / 6 + i * 7) % 11 < 4 ? 0.95 : 0
      }
    }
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
    guard let press else { return }
    let dx = event.locationInWindow.x - press.x
    let dy = event.locationInWindow.y - press.y
    if abs(dx) + abs(dy) > 3 { dragged = true }
    guard dragged, let view, lens.xScale < 1 else { return }
    let scale = lens.xScale / min(view.bounds.width / 384, view.bounds.height / 240)
    pan(CGPoint(x: origin.x - dx * scale, y: origin.y - dy * scale))
  }
  override func mouseUp(with event: NSEvent) {
    defer { press = nil }
    guard !dragged, press != nil else { return }
    let p = event.location(in: self)
    for w in walkers.values.sorted(by: { $0.root.zPosition > $1.root.zPosition }) where !w.leaving {
      let loc = w.root.convert(p, from: self)
      if abs(loc.x) <= 12 && loc.y >= 0 && loc.y <= 53 {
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
