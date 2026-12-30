import Foundation

@main struct JamsilTest {
    static func main() {
        var reference: Set<UInt64>?
        for rate in [1,5,10,20] {
            var walk = JamsilWalk()
            precondition(walk.cells.isEmpty && walk.position == JamsilWalk.path.first)
            for _ in 0..<30000 {
                if walk.finished { break }
                walk.advance(seconds:0.05*Double(rate))
            }
            precondition(walk.finished && walk.cells.count > 3)
            precondition(walk.position == JamsilWalk.path.first)
            precondition(reference == nil || reference == walk.cells)
            reference = walk.cells
            print("PASS",rate,"x",walk.distance,"m",walk.cells.count,"cells")
        }
        precondition(JamsilWalk().cells.isEmpty)
    }
}
