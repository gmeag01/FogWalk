import CoreGraphics
import Foundation
import SwiftData

// East and north in metres, on a local tangent plane around Hallym.
struct Point: Equatable {
    let x, y: Double
    init(_ x: Double, _ y: Double) { self.x = x; self.y = y }
    static let latitude = 37.885428, longitude = 127.734962
    static let eastScale = 111320 * cos(latitude * .pi / 180)
    init(lat: Double, lng: Double) {
        self.init((lng-Self.longitude)*Self.eastScale, (lat-Self.latitude)*111000)
    }
    var lat: Double { Self.latitude + y / 111000 }
    var lng: Double { Self.longitude + x / Self.eastScale }

    func cell(_ resolution: Int32) -> UInt64 {
        var location = LatLng(lat: lat * .pi / 180, lng: lng * .pi / 180)
        var id: UInt64 = 0
        precondition(latLngToCell(&location, resolution, &id) == 0)
        return id
    }

    static func boundary(_ id: UInt64) -> [Point] {
        var b = CellBoundary()
        guard cellToBoundary(id, &b) == 0 else { return [] }
        let count = Int(b.numVerts)
        return withUnsafeBytes(of: &b.verts) { bytes in
            bytes.bindMemory(to: LatLng.self).prefix(count).map {
                Point(($0.lng * 180 / .pi - longitude) * eastScale,
                      ($0.lat * 180 / .pi - latitude) * 111000)
            }
        }
    }
}

enum Motion: String {
    case walk = "도보", rest = "정지", drive = "차량"
}

struct Sample {
    let time: Int
    let point: Point
    let motion: Motion
    let speed, accuracy: Double
    let steps: Int
}

// GPS fixes arrive at one-second resolution in Tracker. Store walk samples
// immediately but award cells only after the shared vehicle veto window.
struct UnlockEngine {
    private struct Evidence { var count = 0; var length = 0.0 }
    private var evidence = [UInt64:Evidence]()
    private var pending = [UInt64:Int]()
    private var passes = Set<UInt64>()
    mutating func takePasses() -> Set<UInt64> {
        defer { passes.removeAll() }
        return passes
    }
    private mutating func pass(_ s:Sample,from prior:Sample?) {
        if let prior {
            let d = distance(s.point,prior.point)
            let seconds = Double(s.time-prior.time)
            guard seconds > 0, d <= seconds*100 else { return }
            if d <= 2000 && seconds <= 120 {
                let n = max(1,Int(ceil(d/20)))
                for i in 1..<n {
                    let f = Double(i)/Double(n)
                    let mid = Point(prior.point.x+(s.point.x-prior.point.x)*f,prior.point.y+(s.point.y-prior.point.y)*f)
                    passes.insert(mid.cell(9))
                }
            }
        }
        passes.insert(s.point.cell(9))
    }
    private var initial = 2
    private var fixes = [Sample]()
    private var jump = [Point]()
    private var valid = 0
    private var latch: Int?
    private var grace: Int?
    private var segment = UUID()
    private var previousWalk: Int?
    private(set) var confirmed: WalkBatch?
    private(set) var walking = false
    private(set) var still = false
    var vehicle: Bool { latch != nil }
    var pendingCount: Int { pending.count }

    private func distance(_ a: Point,_ b: Point) -> Double {
        var x = LatLng(lat:a.lat * .pi/180,lng:a.lng * .pi/180)
        var y = LatLng(lat:b.lat * .pi/180,lng:b.lng * .pi/180)
        return greatCircleDistanceM(&x,&y)
    }
    private func length(_ list: [Sample]) -> Double {
        zip(list,list.dropFirst()).reduce(0) { $0 + distance($1.0.point,$1.1.point) }
    }
    private func speed(_ list: [Sample]) -> Double {
        guard let a = list.first, let b = list.last, b.time > a.time else { return 0 }
        return length(list)/Double(b.time-a.time)
    }
    private func compact(_ list: [Sample]) -> Bool {
        guard !list.isEmpty else { return false }
        let n = Double(list.count)
        let mean = Point(list.reduce(0){$0+$1.point.x}/n,list.reduce(0){$0+$1.point.y}/n)
        return list.allSatisfy { distance($0.point,mean) <= 30 }
    }
    mutating func block(_ t: Int) {
        if latch == nil { latch = t }
        walking = false
        still = false
        grace = nil
        for id in pending.keys {
            var parent:UInt64 = 0
            if cellToParent(id,9,&parent) == 0 { passes.insert(parent) }
        }
        evidence.removeAll()
        pending.removeAll()
        previousWalk = nil
        confirmed = nil
    }
    mutating func due(_ t: Int, finish: Bool = false) -> Set<UInt64> {
        if finish && !walking { pending.removeAll() }
        let ready = Set(pending.compactMap { (id,end) in finish || end <= t ? id : nil })
        for id in ready { pending[id] = nil; evidence[id] = nil }
        return ready
    }
    private mutating func consider(_ id:UInt64, at t:Int, fix:Sample?, path:Double, saved:Set<UInt64>) {
        guard !saved.contains(id),pending[id] == nil else { return }
        var record = evidence[id] ?? Evidence()
        record.length += path
        var contained = false
        if let fix {
            record.count += 1
            if let c = Geo.center(of:id) {
                let center = Point(lat:c.lat,lng:c.lng)
                var edge = 0.0
                _ = getHexagonEdgeLengthAvgM(10,&edge)
                let radius = edge * sqrt(3.0)/2
                contained = distance(center,fix.point)+fix.accuracy <= radius
            }
        }
        evidence[id] = record
        if record.count >= 2 || record.length >= 20 || contained {
            pending[id] = t + (initial > 0 ? 30 : 15)
            initial = max(0,initial-1)
        }
    }

    mutating func ingest(_ s:Sample, saved:Set<UInt64>) {
        confirmed = nil
        let t = s.time
        if s.motion == .drive { block(t) }
        guard (0...40).contains(s.accuracy) else { return }
        valid += 1
        guard valid > 2 else { return }
        let prior = fixes.last
        if let p = prior {
            guard t > p.time else { return }
            let velocity = distance(p.point,s.point)/Double(t-p.time)
            if velocity > 100 && (fixes.count < 2 || velocity >= speed(fixes)*3) {
                if let first = jump.first, distance(first,s.point) > 50 { jump.removeAll() }
                jump.append(s.point)
                guard jump.count >= 3 else { return }
                fixes.removeAll()
                previousWalk = nil
            }
        }
        jump.removeAll()
        fixes.append(s)
        fixes.removeAll { $0.time <= t-60 }
        let recent = fixes.filter { $0.time > t-30 }
        let v = speed(recent)
        let steps = recent.reduce(0) { $0+$1.steps }
        let span = t-(recent.first?.time ?? t)
        still = t-(fixes.first?.time ?? t) >= 55 && compact(fixes)
        walking = false
        if s.motion == .drive || speed(fixes) > 7 ||
            (!still && span >= 25 && !compact(recent) && steps == 0 && v >= 3.5) {
            block(t)
            pass(s,from:prior)
            return
        }
        if let locked = latch {
            let count = recent.filter{$0.time > locked}.reduce(0){$0+$1.steps}
            guard (count >= 15 || s.motion == .walk), v <= 3.5 else { pass(s,from:prior); return }
            latch = nil
            initial = 2
        }
        guard !still else { grace = nil; return }
        let spanSteps = recent.dropFirst().reduce(0){$0+$1.steps}
        if steps > 0 {
            grace = nil
            walking = spanSteps > 0 && v <= 3.5 && (0.5...1.2).contains(length(recent)/Double(spanSteps))
        } else if s.motion == .walk && (0.6...2.5).contains(v) {
            if grace == nil { grace = t }
            walking = t-(grace ?? t) <= 45
        } else { grace = nil }
        guard walking else { return }
        let id = s.point.cell(10)
        consider(id,at:t,fix:s,path:0,saved:saved)
        var samples = [Sample]()
        if let p = prior, t-p.time <= 60, distance(p.point,s.point) <= 300 {
            let d = distance(p.point,s.point)
            let parts = max(1,Int(ceil(d/5)))
            for i in 0..<parts {
                let f = (Double(i)+0.5)/Double(parts)
                let mid = Point(p.point.x+(s.point.x-p.point.x)*f,p.point.y+(s.point.y-p.point.y)*f)
                consider(mid.cell(10),at:t,fix:nil,path:d/Double(parts),saved:saved)
            }
            if previousWalk != p.time {
                segment = UUID()
                samples.append(Sample(time:p.time,point:p.point,motion:.walk,speed:v,accuracy:p.accuracy,steps:0))
            }
        } else { segment = UUID() }
        previousWalk = t
        samples.append(Sample(time:t,point:s.point,motion:.walk,speed:v,accuracy:s.accuracy,steps:s.steps))
        confirmed = WalkBatch(segment:segment,samples:samples,cell:id)
    }
    mutating func consume(_ s: Sample) -> UInt64? {
        ingest(s,saved:[])
        return due(s.time).first
    }
}

@Model final class VisitedCell {
    @Attribute(.unique) var key: String
    var firstAt: Int?
    init(_ id: UInt64) { key = String(id, radix: 16); firstAt = Int(Date().timeIntervalSince1970*1000) }
}

enum Walker: String, CaseIterable, Identifiable {
    case hachi, rabbit, bear, fox, pikachu
    var id: String { rawValue }
    var title: String {
        switch self {
        case .hachi: "하치와레"
        case .rabbit: "딸기 토끼"
        case .bear: "꿀밤 곰"
        case .fox: "노을 여우"
        case .pikachu: "피카츄"
        }
    }
    var price: Int {
        switch self {
        case .hachi: 0
        case .rabbit: 50
        case .bear: 100
        case .fox: 150
        case .pikachu: 200
        }
    }
}

enum TrailStyle: String, CaseIterable {
    case lime, hearts, bees, sparks
    var title: String {
        switch self {
        case .lime: "기본 연두색"
        case .hearts: "핑크 하트"
        case .bees: "꿀벌"
        case .sparks: "전기 스파크"
        }
    }
    var price: Int { self == .lime ? 0 : 30 }
}

enum ShopItem: Hashable, Identifiable {
    case walker(Walker)
    case trail(TrailStyle)

    // Preserve existing character receipt keys.
    var id: String {
        switch self {
        case .walker(let value): value.rawValue
        case .trail(let value): "trail." + value.rawValue
        }
    }
    var title: String {
        switch self {
        case .walker(let value): value.title
        case .trail(let value): value.title
        }
    }
    var price: Int {
        switch self {
        case .walker(let value): value.price
        case .trail(let value): value.price
        }
    }
    var isTrail: Bool {
        if case .trail = self { return true }
        return false
    }
}

@Model final class WalletCredit {
    @Attribute(.unique) var key: String
    var amount: Int
    init(key: String, amount: Int) {
        self.key = key
        self.amount = amount
    }
}

// Keep the original price paid even if the catalog changes later.
@Model final class WalkerPurchase {
    @Attribute(.unique) var item: String
    var paid: Int
    var equipped: Bool
    init(_ product: ShopItem) {
        item = product.id
        paid = product.price
        equipped = true
    }
}

struct Landmark: Identifiable {
    let id: String
    let title: String
    let reference: String
    let position: Point
    let reward: Int
    var cell: UInt64 { position.cell(10) }

    // © OpenStreetMap contributors, fountain way 956450158.
    static let fountain = Landmark(id:"hallym.library.fountain",title:"일송기념도서관 앞 말 분수",
        reference:"HallymFountain",position:Point(lat:37.88436,lng:127.73780),reward:50)

    // Approximate outdoor shooting points, adjustable on the test phone.
    static let jamsil = [
        Landmark(id:"jamsil.tower",title:"롯데월드타워",reference:"LotteWorldTower",position:Point(lat:37.51117,lng:127.10145),reward:50),
        Landmark(id:"jamsil.castle",title:"롯데월드 매직캐슬",reference:"",position:Point(lat:37.50870,lng:127.10050),reward:50),
        Landmark(id:"jamsil.lake",title:"석촌호수 조형물",reference:"",position:Point(lat:37.51074,lng:127.10355),reward:50),
        Landmark(id:"jamsil.station",title:"잠실역 2번 출구",reference:"",position:Point(lat:37.51300,lng:127.10080),reward:50)
    ]
    static var available: [Landmark] {
        #if LANDMARK_OFFSITE_DEMO
        return jamsil + [fountain]
        #else
        return [fountain]
        #endif
    }

    func at(_ point: Point) -> Landmark {
        Landmark(id:id,title:title,reference:reference,position:point,reward:reward)
    }

    func distance(from point: Point) -> Double {
        hypot(point.x-position.x,point.y-position.y)
    }

    var framing: String {
        switch id {
        case "jamsil.tower": return "야경 사진처럼 타워를 가운데 두고 꼭대기부터 아래 건물까지 세로로 담아 주세요. 낮에는 판정이 달라질 수 있어요."
        case "jamsil.castle": return "호숫가에서 성의 지붕과 탑을 가운데에 맞춰 주세요."
        case "jamsil.lake": return "호숫가 조형물 하나를 고르고 같은 방향에서 전체 모습을 담아 주세요."
        case "jamsil.station": return "2번 출구 번호와 잠실역 표지판을 함께 담아 주세요."
        default: return "도서관을 배경으로 말 조각상과 분수 전체를 가로로 담아 주세요."
        }
    }

}

@Model final class LandmarkClaim {
    @Attribute(.unique) var landmarkID: String
    var gold: Int
    var date: Date
    init(_ site: Landmark) {
        landmarkID = site.id
        gold = site.reward
        date = Date()
    }
}

struct WalkWallet {
    var claimed = Set<String>()
    static let perCell = 10
    var balance = 0
    var owned: Set<Walker> = [.hachi]
    var equipped: Walker = .hachi
    var trails: Set<TrailStyle> = [.lime]
    var trail: TrailStyle = .lime

    func owns(_ product: ShopItem) -> Bool {
        switch product {
        case .walker(let value): owned.contains(value)
        case .trail(let value): trails.contains(value)
        }
    }

    func wearing(_ product: ShopItem) -> Bool {
        product == .walker(equipped) || product == .trail(trail)
    }
}

@MainActor final class CellStore {
    private var claims: [LandmarkClaim] = []

    #if LANDMARK_OFFSITE_DEMO
    func resetClaims(_ ids: Set<String>) throws -> Bool {
        let selected = claims.filter { ids.contains($0.landmarkID) }
        guard !selected.isEmpty, wallet.balance >= selected.reduce(0, { $0 + $1.gold }) else { return false }
        for claim in selected { context.delete(claim) }
        do { try context.save() }
        catch { context.rollback(); throw error }
        claims.removeAll { ids.contains($0.landmarkID) }
        return true
    }
    #endif

    func claim(_ site: Landmark) throws -> Bool {
        guard !claims.contains(where:{ $0.landmarkID == site.id }) else { return false }
        let claim = LandmarkClaim(site)
        context.insert(claim)
        do { try context.save() }
        catch { context.rollback(); throw error }
        claims.append(claim)
        return true
    }

    private var purchases: [WalkerPurchase] = []

    private var credits: [WalletCredit] = []
    var wallet: WalkWallet {
        var result = WalkWallet()
        result.balance = ids.count * WalkWallet.perCell + credits.reduce(0) { $0 + $1.amount }
        for claim in claims where result.claimed.insert(claim.landmarkID).inserted {
            result.balance += claim.gold
        }
        for receipt in purchases {
            result.balance -= receipt.paid
            if receipt.item.hasPrefix("trail.") {
                if let trail = TrailStyle(rawValue:String(receipt.item.dropFirst(6))) {
                    result.trails.insert(trail)
                    if receipt.equipped { result.trail = trail }
                }
                continue
            }
            guard let item = Walker(rawValue:receipt.item) else { continue }
            result.owned.insert(item)
            if receipt.equipped { result.equipped = item }
        }
        return result
    }

    func equip(_ product: ShopItem, purchasing: Bool) throws {
        let state = wallet
        guard !state.wearing(product) else { return }
        let isNew = !state.owns(product)
        guard !isNew || (purchasing && state.balance >= product.price) else { return }
        for receipt in purchases where receipt.item.hasPrefix("trail.") == product.isTrail {
            receipt.equipped = receipt.item == product.id
        }
        let receipt = isNew ? WalkerPurchase(product) : nil
        if let receipt { context.insert(receipt) }
        do {
            try context.save()
            if let receipt { purchases.append(receipt) }
        } catch { context.rollback(); throw error }
    }

    let context: ModelContext
    var sessions: [WalkSession] = []
    var previousFix: (segment: UUID, sample: Sample)?
    var passedIDs = Set<UInt64>()
    func recordPasses(_ incoming:Set<UInt64>) throws {
        let fresh = incoming.subtracting(passedIDs).filter { isValidCell($0) != 0 && getResolution($0) == 9 }
        guard !fresh.isEmpty else { return }
        for id in fresh { context.insert(VisitedCell(id)) }
        do { try context.save(); passedIDs.formUnion(fresh) }
        catch { context.rollback(); throw error }
    }
    var ids = Set<UInt64>()
    init(url: URL? = nil) throws {
        let config = url.map { ModelConfiguration("GPSExploration", url: $0, cloudKitDatabase: .none) }
            ?? ModelConfiguration("GPSExploration", cloudKitDatabase: .none)
        let container = try ModelContainer(for: VisitedCell.self, WalkSession.self, WalkFix.self, WalkerPurchase.self, LandmarkClaim.self, WalletCredit.self, configurations: config)
        context = ModelContext(container)
        context.autosaveEnabled = false
        credits = try context.fetch(FetchDescriptor<WalletCredit>())
        #if FOGWALK_LOCAL_GOLD
        let grantKey = "local.2026-12-18.shop"
        if url == nil && !credits.contains(where:{ $0.key == grantKey }) {
            let grant = WalletCredit(key:grantKey,amount:500)
            context.insert(grant)
            do { try context.save(); credits.append(grant) }
            catch { context.rollback(); throw error }
        }
        #endif
        claims = try context.fetch(FetchDescriptor<LandmarkClaim>())
        purchases = try context.fetch(FetchDescriptor<WalkerPurchase>())
        sessions = try context.fetch(FetchDescriptor<WalkSession>(sortBy:[SortDescriptor(\.started,order:.reverse)]))
        // H3 res 9 is transit only. Never include it in the wallet or fog mask.
        for row in try context.fetch(FetchDescriptor<VisitedCell>()) {
            guard let id = UInt64(row.key,radix:16),isValidCell(id) != 0 else { continue }
            if getResolution(id) == 9 { passedIDs.insert(id) }
            if Self.isWalkCell(id) { ids.insert(id) }
        }
    }
    static func isWalkCell(_ id: UInt64) -> Bool {
        isValidCell(id) != 0 && getResolution(id) == 10
    }
    func add(_ id: UInt64) throws {
        guard Self.isWalkCell(id), !ids.contains(id) else { return }
        context.insert(VisitedCell(id))
        do { try context.save(); ids.insert(id) }
        catch { context.rollback(); throw error }
    }
    func reset() throws {
        do {
            for item in try context.fetch(FetchDescriptor<VisitedCell>()) { context.delete(item) }
            for receipt in purchases { context.delete(receipt) }
            try context.save()
            purchases.removeAll()
            ids.removeAll()
            passedIDs.removeAll()
        } catch { context.rollback(); throw error }
    }
}

// Display follows location even when motion classification or pedometer data lags.
// This short trail stays in memory and is never used to award cells.
struct GPSFollow {
    private(set) var trail: [Point] = []
    private(set) var camera: Point?
    private(set) var moving = false
    private var lastTime: Double?
    private var lastMovement = -Double.infinity
    private var previousAccuracy = Double.infinity
    private var pendingJump: Point?

    mutating func update(_ point: Point, time: Double, accuracy: Double, speed: Double) -> Bool {
        guard time.isFinite, time > (lastTime ?? -.infinity), (0...100).contains(accuracy) else { return false }
        let elapsed = time - (lastTime ?? time)
        lastTime = time
        moving = time - lastMovement < 4
        func distance(_ a: Point, _ b: Point) -> Double { hypot(a.x-b.x,a.y-b.y) }
        func snap() {
            trail = [point]
            camera = point
            previousAccuracy = accuracy
            pendingJump = nil
            moving = false
            lastMovement = -.infinity
        }
        guard let old = trail.last, let focus = camera, elapsed <= 10 else {
            snap()
            return true
        }
        let d = distance(old,point)
        if previousAccuracy > max(accuracy * 2, 15) { snap(); return true }
        if d > max(30, (max(0,speed)+4)*elapsed + 10) {
            if let pendingJump, distance(pendingJump,point) < max(10,accuracy) {
                snap()
                return true
            }
            pendingJump = point
            return false
        }
        pendingJump = nil
        let threshold = speed >= 0.35 ? max(0.8,min(5,accuracy*0.12)) : max(3,min(12,accuracy*0.6))
        guard d >= threshold else { return false }
        previousAccuracy = accuracy
        lastMovement = time
        moving = true
        trail.append(point)
        if trail.count > 32 { trail.removeFirst() }
        // Allow the marker to move ahead of the camera, capped at 8 metres.
        let fraction = min(0.8, 8 / max(1, distance(point,focus)))
        camera = Point(point.x+(focus.x-point.x)*fraction,point.y+(focus.y-point.y)*fraction)
        return true
    }
}

// GPS keeps recording during browsing. Only explicit commands resume tracking.
struct MapCameraControl {
    private(set) var browsing = false
    private var target: Point?
    private var lastRequest = 0
    private var wide = false

    enum Change: Equatable { case unchanged, follow, preset }

    func heading(current: Double) -> Double {
        target == nil ? 20 : current
    }

    mutating func gesture() -> Bool {
        guard !browsing else { return false }
        browsing = true
        return true
    }

    mutating func update(_ point: Point, wide: Bool, request: Int) -> Change {
        let preset = target == nil || self.wide != wide
        let resume = lastRequest != request
        if preset || resume { browsing = false }
        guard !browsing, preset || resume || target != point else { return .unchanged }
        target = point
        self.wide = wide
        lastRequest = request
        return preset ? .preset : .follow
    }
}

// Cache only geographic boundaries. Screen positions change at every camera frame.
struct WalkGrid {
    private var origin: UInt64 = 0
    private var radius = 0
    private var tiles: [(bounds: CGRect, ring: [Point])] = []

    mutating func visible(center: Point, corners: [Point]) -> [[Point]] {
        guard corners.count == 4, (corners + [center]).allSatisfy({
            (-90...90).contains($0.lat) && (-180...180).contains($0.lng)
        }) else { return [] }
        let id = center.cell(10)
        var needed: Int64 = 1
        var viewport = CGRect(x:center.x,y:center.y,width:0,height:0)
        for corner in corners {
            var distance: Int64 = 0
            guard gridDistance(id,corner.cell(10),&distance) == 0 else { return [] }
            needed = max(needed,distance+1)
            viewport = viewport.union(CGRect(x:corner.x,y:corner.y,width:0,height:0))
        }
        // Avoid drawing thousands of indistinguishable cells at city-wide zoom.
        guard needed <= 28 else { return [] }
        if id != origin || needed > radius || radius > Int(needed)*2+2 {
            let k = Int32(needed+1)
            var count: Int64 = 0
            guard maxGridDiskSize(k,&count) == 0 else { return [] }
            var neighbors = [UInt64](repeating:0,count:Int(count))
            guard gridDisk(id,k,&neighbors) == 0 else { return [] }
            tiles = neighbors.compactMap { neighbor in
                guard neighbor != 0 else { return nil }
                let ring = Point.boundary(neighbor)
                let box = ring.reduce(CGRect.null) { box, vertex in
                    box.union(CGRect(x:vertex.x,y:vertex.y,width:0,height:0))
                }
                return (box,ring)
            }
            origin = id
            radius = Int(k)
        }
        return tiles.compactMap { $0.bounds.intersects(viewport) ? $0.ring : nil }
    }
}

// One in-memory background interval. Count deliveries, never retain coordinates.
struct BackgroundReport {
    let start: Date
    private(set) var end: Date?
    private(set) var fixes = 0
    private(set) var stepUpdates = 0
    private(set) var newCells = 0
    private var lastFix: Date?
    private var longest: TimeInterval = 0

    func duration(at now: Date) -> Int { max(0, Int((end ?? now).timeIntervalSince(start))) }
    func gap(at now: Date) -> Int {
        Int(max(longest, (end ?? now).timeIntervalSince(lastFix ?? start)))
    }
    init(start: Date) { self.start = start }

    mutating func receiveFix(_ timestamp: Date, delivered: Date) {
        guard end == nil, timestamp >= start, delivered >= (lastFix ?? start) else { return }
        longest = max(longest, delivered.timeIntervalSince(lastFix ?? start))
        lastFix = delivered
        fixes += 1
    }
    mutating func receiveSteps(_ timestamp: Date) {
        if end == nil && timestamp >= start { stepUpdates += 1 }
    }
    mutating func opened(_ count: Int) {
        if end == nil { newCells += max(0, count) }
    }
    mutating func finish(at now: Date) {
        if end == nil { end = now }
    }
}

// A fixed walking fixture around Lotte World Tower, based on Mapbox walking
// directions with out-and-back stops removed. Never passed to the GPS tracker.
struct JamsilWalk {
    static let path: [Point] = [
        Point(lat:37.512731,lng:127.101293),
        Point(lat:37.512609,lng:127.101372),
        Point(lat:37.51248,lng:127.101423),
        Point(lat:37.512369,lng:127.101278),
        Point(lat:37.511947,lng:127.10158),
        Point(lat:37.511917,lng:127.101602),
        Point(lat:37.511873,lng:127.101726),
        Point(lat:37.511472,lng:127.102),
        Point(lat:37.511372,lng:127.10183),
        Point(lat:37.511233,lng:127.101578),
        Point(lat:37.511167,lng:127.101446),
        Point(lat:37.511157,lng:127.101424),
        Point(lat:37.511223,lng:127.101423),
        Point(lat:37.511297,lng:127.101413),
        Point(lat:37.511223,lng:127.101423),
        Point(lat:37.511157,lng:127.101424),
        Point(lat:37.511167,lng:127.101446),
        Point(lat:37.511072,lng:127.101511),
        Point(lat:37.510985,lng:127.101573),
        Point(lat:37.510857,lng:127.101668),
        Point(lat:37.510927,lng:127.101822),
        Point(lat:37.511051,lng:127.102111),
        Point(lat:37.511093,lng:127.102205),
        Point(lat:37.511197,lng:127.102235),
        Point(lat:37.511279,lng:127.102173),
        Point(lat:37.511343,lng:127.102111),
        Point(lat:37.511387,lng:127.102201),
        Point(lat:37.511436,lng:127.102238),
        Point(lat:37.51153,lng:127.102416),
        Point(lat:37.511757,lng:127.102779),
        Point(lat:37.5118,lng:127.102785),
        Point(lat:37.511809,lng:127.102805),
        Point(lat:37.512054,lng:127.103337),
        Point(lat:37.512068,lng:127.103389),
        Point(lat:37.512084,lng:127.103445),
        Point(lat:37.512156,lng:127.103588),
        Point(lat:37.512313,lng:127.103956),
        Point(lat:37.512366,lng:127.104091),
        Point(lat:37.512406,lng:127.104174),
        Point(lat:37.512974,lng:127.103876),
        Point(lat:37.513064,lng:127.103845),
        Point(lat:37.513138,lng:127.103788),
        Point(lat:37.513193,lng:127.103738),
        Point(lat:37.513252,lng:127.103679),
        Point(lat:37.513306,lng:127.10359),
        Point(lat:37.513354,lng:127.103461),
        Point(lat:37.513378,lng:127.103339),
        Point(lat:37.513386,lng:127.103211),
        Point(lat:37.513383,lng:127.10308),
        Point(lat:37.513354,lng:127.102946),
        Point(lat:37.513319,lng:127.102829),
        Point(lat:37.51325,lng:127.102864),
        Point(lat:37.513319,lng:127.102829),
        Point(lat:37.513794,lng:127.102568),
        Point(lat:37.513388,lng:127.101394),
        Point(lat:37.513302,lng:127.101336),
        Point(lat:37.513207,lng:127.101292),
        Point(lat:37.513135,lng:127.101263),
        Point(lat:37.513094,lng:127.101247),
        Point(lat:37.513027,lng:127.101226),
        Point(lat:37.512931,lng:127.101236),
        Point(lat:37.512854,lng:127.101248),
        Point(lat:37.512785,lng:127.101271),
        Point(lat:37.512731,lng:127.101293)
    ]
    static let speed = 1.4
    static let distances: [Double] = {
        var result = [0.0]
        for (a,b) in zip(path,path.dropFirst()) {
            result.append(result.last! + hypot(a.x-b.x,a.y-b.y))
        }
        return result
    }()
    static let length = distances.last!
    private(set) var elapsed = 0.0
    private(set) var cells = Set<UInt64>()
    private(set) var trail = [path[0]]
    private var nextSecond = 0
    private var engine = UnlockEngine()
    var distance: Double { min(Self.length,elapsed * Self.speed) }
    var finished: Bool { distance >= Self.length }
    var position: Point { Self.point(at:distance) }

    static func point(at meters: Double) -> Point {
        guard let i = distances.firstIndex(where:{ $0 > meters }), i > 0 else { return path.last! }
        let a = path[i-1], b = path[i]
        let t = (meters-distances[i-1])/(distances[i]-distances[i-1])
        return Point(a.x+(b.x-a.x)*t,a.y+(b.y-a.y)*t)
    }

    mutating func advance(seconds: Double) {
        guard !finished, seconds > 0, seconds.isFinite else { return }
        elapsed = min(elapsed+seconds,ceil(Self.length/Self.speed))
        // Speed controls affect playback only. The engine sees one real walking sample per second.
        while nextSecond <= Int(elapsed) {
            let p = Self.point(at:Double(nextSecond)*Self.speed)
            let sample = Sample(time:nextSecond,point:p,motion:.walk,speed:Self.speed,accuracy:4,steps:2)
            if let id = engine.consume(sample) { cells.insert(id) }
            if nextSecond > 0 { trail.append(p) }
            nextSecond += 1
        }
    }
}

// Recover the perspective transform of the flat Mercator ground from four
// interior samples. Mapbox can substitute (-1,-1) for off-screen projections.
import simd
struct GroundClip {
    private typealias V = SIMD3<Double>
    private let transform: simd_double3x3
    private let origin: V
    private let edges: [V]

    private static func ground(_ p: Point) -> V {
        let lat = min(85.051129,max(-85.051129,p.lat)) * .pi / 180
        return V(p.lng * .pi / 180,asinh(tan(lat)),1)
    }

    init?(_ rect: CGRect, coordinate: (CGPoint) -> Point?) {
        guard rect.width > 4, rect.height > 4 else { return nil }
        let sample = rect.insetBy(dx:rect.width*0.2,dy:rect.height*0.2)
        let pixels = [CGPoint(x:sample.minX,y:sample.minY),CGPoint(x:sample.maxX,y:sample.minY),
                      CGPoint(x:sample.minX,y:sample.maxY),CGPoint(x:sample.maxX,y:sample.maxY)]
        let world = pixels.compactMap(coordinate).map(Self.ground)
        guard world.count == 4 else { return nil }
        let offset = V(world[0].x,world[0].y,0)
        origin = offset
        // Map the first three corners to a projective basis using the fourth.
        func basis(_ v: [V]) -> simd_double3x3 {
            let m = simd_double3x3(columns:(v[0],v[1],v[2]))
            return m * simd_double3x3(diagonal:m.inverse * v[3])
        }
        let screen = pixels.map { V($0.x,$0.y,1) }
        let matrix = basis(screen) * basis(world.map { $0-offset }).inverse
        guard world.allSatisfy({ p in
            let q = matrix * (p-offset)
            return q.z > 0 && q.x.isFinite && q.y.isFinite && q.z.isFinite
        }) else { return nil }
        transform = matrix
        // Extra margin keeps synthetic clip edges outside the visible stroke.
        let r = rect.insetBy(dx:-3,dy:-3)
        edges = [V(1,0,-r.minX),V(-1,0,r.maxX),V(0,1,-r.minY),V(0,-1,r.maxY)]
    }

    func polygon(_ ring: [Point]) -> [CGPoint] {
        var vertices = ring.map { transform * (Self.ground($0)-origin) }
        // Clip before dividing by depth, including cells behind the camera.
        for edge in edges {
            guard var a = vertices.last else { return [] }
            var da = simd_dot(a,edge)
            var next = [V]()
            for b in vertices {
                let db = simd_dot(b,edge)
                if (da >= 0) != (db >= 0) {
                    next.append(a + (b-a)*(da/(da-db)))
                }
                if db >= 0 { next.append(b) }
                a = b
                da = db
            }
            vertices = next
        }
        guard vertices.count >= 3, vertices.allSatisfy({ $0.z > 0 }) else { return [] }
        return vertices.map { CGPoint(x:$0.x/$0.z,y:$0.y/$0.z) }
    }
}
