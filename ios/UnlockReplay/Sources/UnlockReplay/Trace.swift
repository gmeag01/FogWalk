import Foundation

enum Activity: String, Decodable {
  case walking = "WALKING"
  case foot = "ON_FOOT"
  case running = "RUNNING"
  case vehicle = "IN_VEHICLE"
  case bike = "ON_BICYCLE"
  case still = "STILL"
}

struct Fix {
  let t: Int
  let lat, lng, acc: Double
  var mock = false

  func distance(to b: Fix) -> Double {
    let r = Double.pi / 180
    let a =
      pow(sin((b.lat - lat) * r / 2), 2) + cos(lat * r) * cos(b.lat * r)
      * pow(sin((b.lng - lng) * r / 2), 2)
    return 12_742_017.6 * asin(sqrt(min(1, max(0, a))))
  }

  func toward(_ b: Fix, _ f: Double) -> Fix {
    Fix(t: b.t, lat: lat + (b.lat - lat) * f, lng: lng + (b.lng - lng) * f, acc: b.acc)
  }
}

enum Event: Decodable {
  case loc(Fix)
  case step(Int, Int)
  case act(Int, Activity)

  enum Key: CodingKey { case type, t, lat, lng, acc, mock, n, kind }
  enum Invalid: Error { case malformed, line(Int) }

  init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: Key.self)
    let t = try c.decode(Int.self, forKey: .t)
    guard t >= 0 else { throw Invalid.malformed }
    switch try c.decode(String.self, forKey: .type) {
    case "loc":
      let p = try Fix(
        t: t, lat: c.decode(Double.self, forKey: .lat),
        lng: c.decode(Double.self, forKey: .lng), acc: c.decode(Double.self, forKey: .acc),
        mock: c.decodeIfPresent(Bool.self, forKey: .mock) ?? false)
      guard abs(p.lat) <= 90, abs(p.lng) <= 180, p.acc >= 0 else { throw Invalid.malformed }
      self = .loc(p)
    case "step":
      let n = try c.decode(Int32.self, forKey: .n)
      guard n >= 0 else { throw Invalid.malformed }
      self = .step(t, Int(n))
    case "act": self = .act(t, try c.decode(Activity.self, forKey: .kind))
    default: throw Invalid.malformed
    }
  }

  static func read(_ input: String) throws -> [Event] {
    let decoder = JSONDecoder()
    var events = [Event]()
    for (i, line) in input.split(omittingEmptySubsequences: false, whereSeparator: { $0.isNewline })
      .enumerated()
    {
      if line.allSatisfy({ $0.isWhitespace }) { continue }
      do { events.append(try decoder.decode(Event.self, from: Data(line.utf8))) } catch {
        throw Invalid.line(i + 1)
      }
    }
    guard !events.isEmpty else { throw Invalid.malformed }
    return events
  }
}

// The team fixture grid is local to 37.5° N, 127° E. It is never written to H3 storage.
struct Cell: Hashable {
  let x, y: Int
  static let north = 6_371_008.8 * Double.pi / 180
  static let east = north * cos(37.5 * Double.pi / 180)
  init(_ p: Fix) {
    x = Int(floor((p.lng - 127) * Self.east / 100))
    y = Int(floor((p.lat - 37.5) * Self.north / 100))
  }
  private init(x: Int, y: Int) {
    self.x = x
    self.y = y
  }
  var parent: Cell { Cell(x: Int(floor(Double(x) / 3)), y: Int(floor(Double(y) / 3))) }
  var center: Fix {
    Fix(
      t: 0, lat: 37.5 + (Double(y) + 0.5) * 100 / Self.north,
      lng: 127 + (Double(x) + 0.5) * 100 / Self.east, acc: 0)
  }
}
