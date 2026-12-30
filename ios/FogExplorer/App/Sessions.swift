import Foundation
import SwiftData

struct WalkBatch {
    let segment: UUID
    let samples: [Sample]
    let cell: UInt64
}

@Model final class WalkSession {
    @Attribute(.unique) var key: UUID
    var remoteID: String?
    var gains: [String:Double]?
    var started: Int
    var lastWalk: Int
    var ended: Int?
    var meters: Double
    var walkingSeconds: Int
    var steps: Int
    var newCells: Int
    var fixCount: Int

    init(started: Int) {
        key = UUID()
        self.started = started
        lastWalk = started
        meters = 0
        walkingSeconds = 0
        steps = 0
        newCells = 0
        fixCount = 0
    }
}

@Model final class WalkFix {
    var sessionKey: UUID
    var time: Int
    var latitude: Double
    var longitude: Double
    var startsSegment: Bool

    init(session: UUID, sample: Sample, startsSegment: Bool) {
        sessionKey = session
        time = sample.time
        latitude = sample.point.lat
        longitude = sample.point.lng
        self.startsSegment = startsSegment
    }
}

extension CellStore {
    static let idleSeconds = 90 * 60
    var current: WalkSession? {
        guard let first = sessions.first, first.ended == nil else { return nil }
        return first
    }

    func fixes(for session: WalkSession, after timestamp: Int = -1) throws -> [WalkFix] {
        let key = session.key
        return try context.fetch(FetchDescriptor<WalkFix>(
            predicate:#Predicate { $0.sessionKey == key && $0.time > timestamp }, sortBy:[SortDescriptor(\.time)]))
    }

    @discardableResult
    func finishIfNeeded(at now: Int, force: Bool = false) throws -> Bool {
        guard let session = current,
              force || now - session.lastWalk >= Self.idleSeconds else { return false }
        session.ended = session.lastWalk
        do { try context.save() } catch { context.rollback(); throw error }
        previousFix = nil
        return true
    }

    // Record verified walking now. Cells are settled separately after the vehicle veto window.
    // A fresh process deliberately has no previousFix, even for an open session.
    @discardableResult
    func record(_ batch: WalkBatch) throws -> Bool {
        guard let latest = batch.samples.last, Self.isWalkCell(batch.cell),
              latest.motion == .walk, latest.time > (sessions.first?.lastWalk ?? Int.min)
        else { return false }
        let cutoff = sessions.first?.lastWalk ?? Int.min
        let points = batch.samples.filter {
            $0.time > cutoff && $0.motion == .walk && (0...40).contains($0.accuracy)
                && (0...3.5).contains($0.speed)
        }
        guard let first = points.first else { return false }
        let creating = current == nil
        let session = current ?? WalkSession(started:first.time)
        if creating { context.insert(session) }
        var previous = previousFix
        for sample in points {
            var connected = false
            if let prior = previous, prior.segment == batch.segment {
                let dt = sample.time - prior.sample.time
                var a = LatLng(lat:prior.sample.point.lat * .pi/180, lng:prior.sample.point.lng * .pi/180)
                var b = LatLng(lat:sample.point.lat * .pi/180, lng:sample.point.lng * .pi/180)
                let length = greatCircleDistanceM(&a,&b)
                if (1...60).contains(dt), length <= 300 {
                    connected = true
                    session.walkingSeconds += dt
                    session.meters += length
                }
            }
            context.insert(WalkFix(session:session.key,sample:sample,startsSegment:!connected))
            session.steps += max(0,sample.steps)
            session.lastWalk = sample.time
            session.fixCount += 1
            previous = (batch.segment,sample)
        }
        do { try context.save() } catch { context.rollback(); throw error }
        if creating { sessions.insert(session,at:0) }
        previousFix = previous
        return creating
    }

    func unlock(_ cells:Set<UInt64>,gainsFor:(Set<UInt64>)->[String:Double] = { _ in [:] }) throws -> Int {
        let fresh = cells.subtracting(ids).filter { Self.isWalkCell($0) }
        guard !fresh.isEmpty, let session = current else { return 0 }
        for id in fresh { context.insert(VisitedCell(id)) }
        session.newCells += fresh.count
        var gains = session.gains ?? [:]
        for (code,increase) in gainsFor(fresh) { gains[code,default:0] += increase }
        session.gains = gains
        do { try context.save() } catch { context.rollback(); throw error }
        ids.formUnion(fresh)
        return fresh.count
    }
}
