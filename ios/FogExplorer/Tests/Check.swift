import CoreGraphics
import Foundation
import SwiftData

@main struct Check {
    static func checkGroundClip() {
        let area = CGRect(x:0,y:0,width:390,height:600)
        for angle in [0.0,0.6,2.5] {
            for tilt in [0.0,0.002,0.0036] {
                for scale in [0.00000002,0.0000001,0.000001] {
                    func location(_ p: CGPoint) -> Point {
                        let y = p.y-300
                        let k = scale/(1+tilt*y)
                        let east = (p.x-195)*k, north = -y*k
                        let lon = 2.22+east*cos(angle)-north*sin(angle)
                        let lat = 0.71+east*sin(angle)+north*cos(angle)
                        return Point(lat:atan(sinh(lat))*180 / .pi,lng:lon*180 / .pi)
                    }
                    let clip = GroundClip(area,coordinate:location)!
                    func project(_ rect: CGRect) -> [CGPoint] {
                        let corners = [CGPoint(x:rect.minX,y:rect.minY),CGPoint(x:rect.maxX,y:rect.minY),
                                       CGPoint(x:rect.maxX,y:rect.maxY),CGPoint(x:rect.minX,y:rect.maxY)]
                        return clip.polygon(corners.map(location))
                    }
                    let partial = project(CGRect(x:120,y:500,width:95,height:240))
                    precondition(partial.count == 4 && partial.allSatisfy {
                        $0.x > 119.99 && $0.x < 215.01 && $0.y > 499.99 && $0.y < 603.01
                    })
                    precondition(project(CGRect(x:500,y:100,width:50,height:50)).isEmpty)
                    precondition(project(CGRect(x:100,y:-700,width:100,height:30)).isEmpty)
                    let cross = project(CGRect(x:-150,y:210,width:690,height:100))
                    precondition(cross.count == 4 && cross.contains { $0.x < 0 } && cross.contains { $0.x > 390 })
                }
            }
        }
        precondition(GroundClip(area,coordinate:{ _ in Point(0,0) }) == nil)
        print("PASS 27 perspective clipping cases, partial, outside, crossing and degenerate cells")
    }

    @MainActor static func main() throws {
        checkGroundClip()
        do {
            let start = Date(timeIntervalSince1970:100)
            var report = BackgroundReport(start:start)
            report.receiveFix(start-1,delivered:start+1)
            report.receiveSteps(start-1)
            report.receiveFix(start+1,delivered:start+2)
            report.receiveFix(start+13,delivered:start+15)
            report.receiveSteps(start+3)
            report.opened(2)
            report.finish(at:start+20)
            report.receiveFix(start+22,delivered:start+23)
            report.receiveSteps(start+23)
            report.opened(1)
            report.finish(at:start+30)
            precondition(report.fixes == 2 && report.stepUpdates == 1 && report.newCells == 2)
            precondition(report.duration(at:start+40) == 20 && report.gap(at:start+40) == 13)
            var empty = BackgroundReport(start:start)
            empty.finish(at:start+1800)
            precondition(empty.fixes == 0 && empty.gap(at:start+1900) == 1800)
            print("PASS background gaps, stale samples, empty interval and frozen totals")
        }
        var index = try DistrictIndex(url:URL(fileURLWithPath:"Korea.districts"))
        let campus = index.lookup(Geo(Point.latitude,Point.longitude))!
        precondition(campus.city == "춘천시")
        precondition(index.lookup(Geo(37.5665,126.978))?.province == "서울특별시")
        precondition(index.lookup(Geo(33.4996,126.5312))?.city == "제주시")
        precondition(index.lookup(Geo(0,0)) == nil)
        let roads = Data(#"{"elements":[{"geometry":[{"lat":37.885428,"lon":127.734962},{"lat":37.881,"lon":127.736}]}]}"#.utf8)
        let cells = try RoadSurvey.cells(from:roads,in:campus)
        precondition(cells.count > 1 && cells.allSatisfy { index.lookup(Geo.center(of:$0)!)?.id == campus.id })
        let walk: Set<UInt64> = [cells.first!]
        precondition(DistrictProgress(walked:walk,paths:nil).ratio == nil)
        precondition(DistrictProgress(walked:walk,paths:cells).total == cells.count)
        precondition(DistrictProgress(walked:cells,paths:walk).ratio == 1)
        precondition((try? RoadSurvey.cells(from:Data(#"{"elements":[]}"#.utf8),in:campus)) == nil)
        print("PASS districts",campus.title,cells.count,"path cells, deduplication and missing data")
        try checkSessions(URL(fileURLWithPath:CommandLine.arguments[1]+".sessions"))
        var grid = WalkGrid()
        for center in [Point(0,0),Point(800,-700),Point(lat:37.5665,lng:126.978)] {
            for scale in [1.0,2.5,0.2] {
                for angle in [0.0,0.7,2.1] {
                    func world(_ x:Double,_ y:Double) -> Point {
                        Point(center.x + scale*(x*cos(angle)-y*sin(angle)),
                              center.y + scale*(y*cos(angle)+x*sin(angle)))
                    }
                    let corners = [world(-240,400),world(240,400),world(120,-180),world(-120,-180)]
                    let rings = grid.visible(center:center,corners:corners)
                    for p in corners + [center,world(80,75),world(-110,-150)] {
                        precondition(rings.contains(Point.boundary(p.cell(10))))
                    }
                }
            }
        }
        precondition(grid.visible(center:Point(0,0),corners:Array(repeating:Point(30000,0),count:4)).isEmpty)
        print("PASS H3 grid matches unlock boundaries across 27 views and distant zoom")
        var camera = MapCameraControl()
        precondition(camera.heading(current:0) == 20)
        let start = Point(0,0), moved = Point(15,10)
        precondition(camera.update(start,wide:false,request:0) == .preset)
        precondition(camera.gesture())
        precondition(!camera.gesture())
        precondition(camera.update(moved,wide:false,request:0) == .unchanged)
        precondition(camera.update(moved,wide:false,request:1) == .follow)
        precondition(camera.update(start,wide:false,request:1) == .follow)
        precondition(camera.gesture())
        precondition(camera.update(start,wide:false,request:2) == .follow)
        precondition(camera.gesture())
        precondition(camera.update(start,wide:true,request:3) == .preset)
        for angle in [0.0, 89.5, 180, 359.9] {
            precondition(camera.gesture())
            precondition(camera.heading(current:angle) == angle)
            precondition(camera.update(moved,wide:true,request:3) == .unchanged)
            precondition(camera.update(start,wide:true,request:4) == .follow)
            precondition(camera.heading(current:angle) == angle)
            precondition(camera.update(moved,wide:true,request:3) == .follow)
        }
        print("PASS heading retention")
        print("PASS browsing, GPS suppression, recenter, zoom retention and preset")
        let url = URL(fileURLWithPath: CommandLine.arguments[1])
        let legacyPass = Point(0,0).cell(9)
        if CommandLine.arguments.count == 2 {
            let config = ModelConfiguration("GPSExploration",url:url,cloudKitDatabase:.none)
            let legacy = try ModelContainer(for:VisitedCell.self,configurations:config)
            legacy.mainContext.insert(VisitedCell(legacyPass))
            legacy.mainContext.insert(VisitedCell(Route.sample(3).point.cell(10)))
            try legacy.mainContext.save()
        }
        let store = try CellStore(url: url)
        precondition(!store.ids.contains(legacyPass))
        precondition(store.ids.contains(Route.sample(3).point.cell(10)))
        try store.add(Point(500,500).cell(9))
        precondition(!store.ids.contains(Point(500,500).cell(9)))
        var engine = UnlockEngine()
        var expected = Set<UInt64>()
        for t in 0...Route.duration {
            let s = Route.sample(Double(t))
            if let id = engine.consume(s) {
                precondition(s.motion == .walk && getResolution(id) == 10)
                precondition(Point.boundary(id).count == 6)
                if expected.insert(id).inserted { print(t, s.motion.rawValue, String(id,radix:16)) }
                if CommandLine.arguments.count == 2 { try store.add(id) }
            }
        }
        precondition(expected == store.ids)
        precondition(expected.filter { getResolution($0) == 10 }.count == 10)
        precondition(expected.count == 10)
        var commute = UnlockEngine()
        for t in 0...2 {
            precondition(commute.consume(Sample(time:t,point:Point(Double(t),0),motion:.walk,speed:1,accuracy:5,steps:3)) == nil)
        }
        for t in 3...40 {
            let s = Sample(time:t,point:Point(Double(t),0),motion:.drive,speed:t < 30 ? 1.0 : 12.0,accuracy:4,steps:8)
            precondition(commute.consume(s) == nil)
        }
        for t in 41...43 {
            precondition(commute.consume(Sample(time:t,point:Point(Double(t),0),motion:.walk,speed:1,accuracy:5,steps:2)) == nil)
        }
        precondition(commute.consume(Sample(time:44,point:Point(44,0),motion:.walk,speed:1,accuracy:5,steps:2)) != nil)
        print("PASS slow/fast vehicle blocked, legacy passes excluded, walking resumes with fresh evidence")
        for (accuracy,steps) in [(40.0,2),(6.0,0)] {
            var bad = UnlockEngine()
            for t in 0...100 {
                let s = Sample(time:t,point:Point(Double(t),0),motion:.walk,speed:1,accuracy:accuracy,steps:steps)
                precondition(bad.consume(s) == nil)
            }
        }
        func reading(_ t: Int, _ x: Double, _ mode: Motion = .walk) -> Sample {
            Sample(time:t,point:Point(x,0),motion:mode,speed:1.3,accuracy:5,steps:3)
        }
        for speed in [-1.0,0.0,1.3] {
            var display = GPSFollow()
            var locked = UnlockEngine()
            for t in 0...20 {
                let p = Point(Double(t),0)
                _ = display.update(p,time:Double(t),accuracy:5,speed:speed)
                let s = Sample(time:t,point:p,motion:.rest,speed:speed,accuracy:5,steps:0)
                precondition(locked.consume(s) == nil)
            }
            precondition(display.trail.last!.x >= 18 && display.camera!.x >= 10)
            precondition(display.camera!.x < display.trail.last!.x)
            precondition(!display.update(Point(900,0),time:21,accuracy:5,speed:speed))
            precondition(display.update(Point(200,0),time:45,accuracy:5,speed:speed))
            precondition(display.trail.count == 1 && display.camera == Point(200,0))
        }
        var still = GPSFollow()
        for t in 0...30 {
            _ = still.update(Point(Double(t%3),0),time:Double(t),accuracy:6,speed:0)
        }
        precondition(still.trail.count == 1)
        precondition(still.update(Point(12,0),time:31,accuracy:42,speed:1.3))
        print("PASS camera and marker without steps, missing speed, jitter, jump, reacquisition, poor accuracy")
        var live = UnlockEngine()
        precondition(live.consume(reading(0,0)) == nil)
        precondition(live.consume(reading(2,2)) == nil)
        precondition(live.consume(reading(5,6)) == Point(6,0).cell(10))
        precondition(live.consume(reading(5,6)) == nil)
        precondition(live.consume(reading(6,900)) == nil)
        precondition(live.consume(reading(35,950)) == nil)
        precondition(live.consume(reading(36,951)) == nil)
        precondition(live.consume(reading(37,952,.rest)) == nil)
        for t in 38...65 {
            precondition(live.consume(reading(t,952+Double(t%2))) == nil)
        }
        let seoul = Point(lat:37.5665,lng:126.9780)
        precondition(abs(seoul.lat-37.5665)<1e-8 && abs(seoul.lng-126.9780)<1e-8)
        precondition(seoul.cell(10) != Point(0,0).cell(10))
        print("PASS irregular GPS, duplicate, jump, outage, rest, jitter, coordinates")
        if CommandLine.arguments.count > 2 {
            try store.reset()
            let empty = try CellStore(url:url)
            precondition(empty.ids.isEmpty)
        }
        print("PASS", expected.count)
    }

    @MainActor static func checkSessions(_ url: URL) throws {
        func play(_ db: CellStore, _ engine: inout UnlockEngine, _ time: Int, _ x: Int, _ mode: Motion = .walk) throws {
            let input = Sample(time:time,point:Point(Double(x),0),motion:mode,speed:1,accuracy:5,steps:2)
            _ = engine.consume(input)
            if let batch = engine.confirmed { try db.record(batch) }
        }
        var engine = UnlockEngine()
        if CommandLine.arguments.count == 2 {
            let db = try CellStore(url:url)
            try play(db,&engine,1,0,.drive)
            try play(db,&engine,2,1,.rest)
            for t in 10...12 { try play(db,&engine,t,t) }
            precondition(db.sessions.isEmpty)
            for t in 13...20 { try play(db,&engine,t,t) }
            let a = db.current!
            precondition(a.started == 10 && a.lastWalk == 20 && a.steps == 22 && a.fixCount == 11)
            precondition(a.walkingSeconds == 10 && abs(a.meters-10) < 0.2)
            let duplicate = engine.confirmed!
            try db.record(duplicate)
            precondition(a.steps == 22 && a.fixCount == 11)
            for t in 21...24 { try play(db,&engine,t,t,.drive) }
            for t in 25...29 { try play(db,&engine,t,1000+t) }
            for t in 90...95 { try play(db,&engine,t,2000+t) }
            let route = try db.fixes(for:a)
            precondition(route.filter(\.startsSegment).count == 3 && route.count == 22)
            precondition(a.walkingSeconds == 19 && abs(a.meters-19)<0.3)
            precondition(a.newCells == db.ids.count && a.steps == 44)
            let early = try db.finishIfNeeded(at:694)
            precondition(!early && db.current != nil)
        } else {
            let db = try CellStore(url:url)
            let a = db.current!
            precondition(a.steps == 44 && a.started == 10 && a.lastWalk == 95)
            for t in 96...100 { try play(db,&engine,t,2000+t) }
            let delta = try db.fixes(for:a,after:95)
            precondition(delta.count == 5 && delta.first?.startsSegment == true)
            let restored = try db.fixes(for:a)
            precondition(restored.filter(\.startsSegment).count == 4 && a.walkingSeconds == 23)
            let ended = try db.finishIfNeeded(at:700)
            precondition(ended && a.ended == 100 && db.current == nil)
            for t in 710...720 { try play(db,&engine,t,t-700) }
            precondition(db.sessions.count == 2 && db.current!.newCells == 0)
            let reopened = try CellStore(url:url)
            try reopened.finishIfNeeded(at:2000)
            precondition(reopened.current == nil && reopened.sessions.first?.ended == 720)
        }
        print("PASS walking sessions, deduplication, distance, route breaks, 10-minute timeout and restoration")
    }
}
