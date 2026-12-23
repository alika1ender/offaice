#if TESTING
  import AppKit
  import SpriteKit

  // Free agents sit in the lounge. Working and waiting agents sit at their own computers.
  func loungeTest() {
    precondition(!NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
    let map = MapData.office
    var clock = CACurrentMediaTime()
    func run(_ scene: OfficeScene, _ beats: Int, _ each: () -> Void = {}) {
      for _ in 0..<beats {
        clock += 0.05
        scene.update(clock)
        each()
      }
    }
    func crew(_ status: String, _ tool: String = "") -> [Agent] {
      (0..<6).map { i in
        Agent(
          id: "crew-\(i)", seat: i, cwd: "~/crew", status: status, tool: tool, start: 0, input: 0,
          output: 0, cost: 0, prompt: "", message: "", parent: "", branch: "", model: "",
          context: 0, window: 0, done: 0, todo: 0)
      }
    }
    let seats = map.points.filter { $0.name == "lounge" }
    precondition(seats.count == 6 && Set((0..<6).map { map.cell("lounge", $0) }).count == 6)

    let scene = OfficeScene()
    scene.sync(crew("idle"), selected: nil, floor: 0, reset: true)
    run(scene, 60)
    let all = (0..<6).map { scene.walkers["crew-\($0)"]! }
    precondition(all.allSatisfy { $0.seated && $0.place == "lounge" && (18...23).contains($0.pose) })
    precondition(Set(all.map { "\($0.root.position)" }).count == 6)

    // Breaks have a purpose, never share a spot, and end back in the same seat.
    var trips = Set<String>(), returned = Set<String>(), activities = Set<Int>()
    run(scene, 2300) {
      let away = all.filter { $0.atBreak }
      precondition(Set(away.map { $0.target }).count == away.count)
      for w in all {
        if w.atBreak {
          trips.insert(w.name)
          activities.insert(w.activity)
        } else if trips.contains(w.name) && w.seated {
          returned.insert(w.name)
        }
      }
    }
    precondition(trips.count == 6 && returned.count == 6 && activities == [0, 1, 2])

    // A selected agent stays put, and a long rest turns into a nap.
    let still = OfficeScene()
    still.sync(crew("idle"), selected: "crew-2", floor: 0, reset: true)
    run(still, 2300) { precondition(!still.walkers["crew-2"]!.atBreak) }
    run(still, 2500)
    let sleeper = still.walkers["crew-0"]!
    precondition(sleeper.dozing && sleeper.seated && sleeper.pose == 19)

    // Every kind of work happens in the desk chair, whatever the agent was doing before.
    for (status, tool) in [
      ("thinking", ""), ("tool", "Read"), ("tool", "Grep"), ("tool", "Bash"), ("tool", "Edit"),
      ("waiting", "Bash"),
    ] {
      for warmup in [3, 60, 700] {
        let s = OfficeScene()
        s.sync(crew("idle"), selected: nil, floor: 0, reset: true)
        run(s, warmup)
        s.sync(crew(status, tool), selected: nil, floor: 0)
        run(s, 200)
        for i in 0..<6 {
          let w = s.walkers["crew-\(i)"]!
          precondition(w.seated && w.place == "desk" && w.cell == map.cell("desk", i))
          precondition(!w.atBreak && !w.dozing)
          precondition(status == "waiting" ? w.pose == 18 || w.pose == 19 : [13, 14].contains(w.pose))
        }
      }
    }
    still.sync(crew("thinking"), selected: nil, floor: 0)
    run(still, 200)
    precondition(!sleeper.dozing && sleeper.place == "desk" && sleeper.seated)

    // Leaving from a seat walks out and removes the character.
    scene.sync([], selected: nil, floor: 0)
    run(scene, 200)
    precondition(scene.walkers.isEmpty)

    // Reduced motion places everyone directly.
    let calm = OfficeScene()
    calm.motion = false
    calm.sync(crew("idle"), selected: nil, floor: 0, reset: true)
    precondition(calm.walkers.values.allSatisfy { $0.seated && $0.settle == 1 })
    calm.sync(crew("thinking"), selected: nil, floor: 0)
    precondition(calm.walkers.values.allSatisfy { $0.seated && $0.place == "desk" })
    print("Lounge and seating OK")
  }
#endif
