import Foundation

enum Mode: String, Decodable { case unknown, walking, vehicle, still }
struct Summary: Decodable, Equatable {
  let unlocked, passed: Int
  let modes: [Mode]
}

private struct Evidence {
  var hits = 0
  var meters = 0.0
  var last = 0
}

private struct Window {
  var fixes = [Fix]()
  var steps = [(time: Int, count: Int)]()
  var jumps = [Fix]()
  var skipped = 0
  var previous: Fix?
  var lockedAt: Int?
  var evidence = [Cell: Evidence]()
  var pending = [Cell: Int]()

  static func distance(_ points: [Fix]) -> Double {
    zip(points, points.dropFirst()).reduce(0) { $0 + $1.0.distance(to: $1.1) }
  }
  static func span(_ points: [Fix]) -> Int {
    guard let a = points.first, let b = points.last else { return 0 }
    return b.t - a.t
  }
  static func speed(_ points: [Fix]) -> Double {
    distance(points) * 1000 / Double(max(1, span(points)))
  }
  mutating func prune(_ t: Int) {
    fixes.removeAll { $0.t <= t - 60000 }
    steps.removeAll { $0.time <= t - 30000 }
    evidence = evidence.filter { $0.value.last >= t - 60000 }
  }

  mutating func accept(_ p: Fix) -> Bool {
    guard !p.mock, (0...30).contains(p.acc) else { return false }
    if skipped < 2 {
      skipped += 1
      return false
    }
    if let a = previous {
      guard p.t > a.t else { return false }
      let speed = a.distance(to: p) * 1000 / Double(p.t - a.t)
      if speed > 100 && speed >= 3 * Self.speed(fixes) {
        if jumps.contains(where: { $0.distance(to: p) > 50 }) { jumps.removeAll() }
        jumps.append(p)
        guard jumps.count == 3 else { return false }
        previous = nil
        fixes.removeAll()
        steps.removeAll()
        evidence.removeAll()
      }
    }
    jumps.removeAll()
    fixes.append(p)
    return true
  }

  mutating func classify(_ t: Int, activity: Activity?) -> Mode {
    let recent = fixes.filter { $0.t > t - 30000 && $0.t <= t }
    let count = steps.filter { $0.time > t - 30000 && $0.time <= t }.reduce(0) { $0 + $1.count }
    let speed = Self.speed(recent)
    let full = fixes.first.map { $0.t <= t - 30000 } ?? false
    if activity == .vehicle || activity == .bike || Self.speed(fixes) > 7
      || (full && count == 0 && speed >= 2.5)
    {
      if lockedAt == nil || activity == .vehicle || activity == .bike { lockedAt = t }
      return .vehicle
    }
    if let lock = lockedAt {
      let fresh = steps.filter { $0.time > lock && $0.time <= t }.reduce(0) { $0 + $1.count }
      guard speed <= 2.5, fresh >= 20 || activity == .walking || activity == .foot else {
        return .vehicle
      }
      // Never interpolate the ride into the first walking fix after release.
      previous = nil
      lockedAt = nil
    }
    let points = fixes.filter { $0.t <= t }
    if let first = points.first, t - first.t >= 55000 {
      let n = Double(points.count)
      let mean = Fix(
        t: t, lat: points.reduce(0) { $0 + $1.lat } / n, lng: points.reduce(0) { $0 + $1.lng } / n,
        acc: 0)
      if points.allSatisfy({ $0.distance(to: mean) <= 30 }) { return .still }
    }
    guard count > 0, speed <= 2.5, (0.5...1.2).contains(Self.distance(recent) / Double(count))
    else { return .unknown }
    return .walking
  }
}

struct Replay {
  private var window = Window()
  private var time = 0
  private var mode = Mode.unknown
  private var modes = [Mode]()
  private var unlocked = Set<Cell>()
  private var passed = Set<Cell>()
  var pendingCount: Int { window.pending.count }
  var summary: Summary { Summary(unlocked: unlocked.count, passed: passed.count, modes: modes) }

  mutating func add(_ e: Event) {
    let t: Int
    switch e {
    case .loc(let p): t = p.t
    case .step(let ms, _), .act(let ms, _): t = ms
    }
    if time - t > 1000 {
      window = Window()
      mode = .unknown
    }
    time = t
    window.prune(t)
    var activity: Activity?
    var fix: Fix?
    defer { tick(t) }
    switch e {
    case .step(_, let n): window.steps.append((t, n))
    case .act(_, let a): activity = a
    case .loc(let p):
      guard window.accept(p) else { return }
      fix = p
    }
    let next = window.classify(t, activity: activity)
    if next != mode {
      mode = next
      modes.append(mode)
      if mode == .vehicle {
        for cell in window.pending.keys { passed.insert(cell.parent) }
        window.pending.removeAll()
        window.evidence.removeAll()
      }
    }
    guard let p = fix else { return }
    defer { window.previous = p }
    guard mode == .walking || mode == .vehicle else { return }
    let a = window.previous ?? p
    let d = a.distance(to: p)
    let dt = t - a.t
    if mode == .vehicle {
      guard d * 1000 <= Double(dt) * 100 else { return }
      if d <= 2000 && dt <= 120000 {
        for i in stride(from: 20.0, to: d, by: 20) {
          passed.insert(Cell(a.toward(p, i / d)).parent)
        }
      }
      passed.insert(Cell(p).parent)
      return
    }
    if d <= 300 && dt <= 60000 {
      for i in stride(from: 0.0, to: d, by: 5) {
        let length = min(5, d - i)
        let cell = Cell(a.toward(p, (i + length / 2) / d))
        record(cell, t: t, length: length, fix: nil)
      }
    }
    record(Cell(p), t: t, length: 0, fix: p)
  }

  private mutating func record(_ cell: Cell, t: Int, length: Double, fix: Fix?) {
    guard !unlocked.contains(cell), window.pending[cell] == nil else { return }
    var evidence = window.evidence[cell] ?? Evidence()
    evidence.last = t
    evidence.meters += length
    if fix != nil { evidence.hits += 1 }
    let inside = fix.map { $0.distance(to: cell.center) + $0.acc <= 50 } ?? false
    if inside || evidence.hits >= 2 || evidence.meters >= 30 {
      window.pending[cell] = t
      window.evidence[cell] = nil
    } else {
      window.evidence[cell] = evidence
    }
  }

  mutating func tick(_ t: Int) {
    guard mode != .vehicle else { return }
    for (cell, since) in window.pending where t - since >= 60000 {
      unlocked.insert(cell)
      window.pending[cell] = nil
    }
  }

  mutating func finish() -> Summary {
    if mode == .walking { unlocked.formUnion(window.pending.keys) }
    window.pending.removeAll()
    return summary
  }
}
