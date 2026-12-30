import Foundation

enum Route {
    static let nodes = [Point(-210,-155), Point(-60,-95), Point(-60,-95),
                        Point(45,85), Point(305,175), Point(330,-140), Point(100,-205)]
    static let modes: [Motion] = [.walk,.rest,.walk,.drive,.drive,.walk]
    static let times = [0,112,144,288,322,362,527]
    static let duration = times.last!
    static let rate = 8.0

    static func sample(_ t: Double) -> Sample {
        let time = min(max(0,t),Double(duration))
        let i = times.dropLast().lastIndex(where: { Double($0) <= time })!
        let a = nodes[i], b = nodes[i+1]
        let seconds = Double(times[i+1] - times[i])
        let fraction = (time - Double(times[i])) / seconds
        let point = Point(a.x + (b.x-a.x)*fraction, a.y + (b.y-a.y)*fraction)
        return Sample(time: Int(time), point: point, motion: modes[i],
                      speed: hypot(b.x-a.x,b.y-a.y)/seconds, accuracy: 6,
                      steps: modes[i] == .walk ? 2 : 0)
    }
}

