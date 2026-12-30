import Foundation

struct Geo: Hashable, Sendable {
    let lat: Double
    let lng: Double
    init(_ lat: Double,_ lng: Double) { self.lat = lat; self.lng = lng }

    static func center(of cell: UInt64) -> Geo? {
        var ll = LatLng()
        guard cellToLatLng(cell,&ll) == 0 else { return nil }
        return Geo(ll.lat * 180 / .pi,ll.lng * 180 / .pi)
    }
}

// Coordinates use millionths of a degree, with signed deltas in 5-bit chunks.
struct District: Identifiable, Sendable {
    let id, province, city, name: String
    let west, south, east, north: Double
    let encoded: String
    var title: String { "\(city) \(name)" }

    init?(_ line: Substring) {
        let f = line.split(separator:"\t")
        guard f.count == 9, let x0 = Double(f[4]), let y0 = Double(f[5]),
              let x1 = Double(f[6]), let y1 = Double(f[7]) else { return nil }
        id = String(f[0]); province = String(f[1]); city = String(f[2]); name = String(f[3])
        west = x0/1e6; south = y0/1e6; east = x1/1e6; north = y1/1e6
        encoded = String(f[8])
    }
    func overlaps(_ p: Geo) -> Bool {
        west <= p.lng && p.lng <= east && south <= p.lat && p.lat <= north
    }
    func polygons() -> [[[Geo]]] {
        encoded.split(separator:";").map { polygon in
            polygon.split(separator:",").map { ring in
                var points = [Geo]()
                var x = 0, y = 0, n = 0, shift = 0
                var longitude = true
                for byte in ring.utf8 {
                    let b = Int(byte)-63
                    n |= (b & 31) << shift
                    if b >= 32 { shift += 5; continue }
                    let delta = (n >> 1) ^ -(n & 1)
                    if longitude { x += delta } else {
                        y += delta
                        points.append(Geo(Double(y)/1e6,Double(x)/1e6))
                    }
                    longitude.toggle()
                    shift = 0; n = 0
                }
                return points
            }
        }
    }
}

// Index polygon edges by latitude for repeated H3 center tests. Even-odd
// crossings exclude interior holes and handle disconnected islands.
struct DistrictShape: Sendable {
    private var rows = [Int:[(Geo,Geo)]]()
    init(_ district: District) {
        for polygon in district.polygons() {
            for ring in polygon {
                guard var a = ring.last else { continue }
                for b in ring {
                    if a.lat != b.lat {
                        let first = Int(min(a.lat,b.lat)*500)
                        let last = Int(max(a.lat,b.lat)*500)
                        for row in first...last { rows[row,default:[]].append((a,b)) }
                    }
                    a = b
                }
            }
        }
    }
    func contains(_ p: Geo) -> Bool {
        var inside = false
        for (a,b) in rows[Int(p.lat*500)] ?? [] where (a.lat > p.lat) != (b.lat > p.lat) {
            if p.lng < (b.lng-a.lng)*(p.lat-a.lat)/(b.lat-a.lat)+a.lng { inside.toggle() }
        }
        return inside
    }
}

struct DistrictIndex {
    let areas: [District]
    private var shapes = [String:DistrictShape]()
    init(url: URL) throws {
        let data = try String(contentsOf:url,encoding:.utf8)
        areas = data.split(separator:"\n").compactMap(District.init)
        guard areas.count == 3559 else { throw CocoaError(.fileReadCorruptFile) }
    }
    mutating func lookup(_ coordinate: Geo) -> District? {
        for area in areas where area.overlaps(coordinate) {
            if shapes[area.id] == nil { shapes[area.id] = DistrictShape(area) }
            if shapes[area.id]?.contains(coordinate) == true { return area }
        }
        return nil
    }
}

struct DistrictProgress {
    let walked: Set<UInt64>
    let paths: Set<UInt64>?
    var reachable: Int? = nil
    var total: Int? {
        if let reachable { return reachable > 0 ? reachable : nil }
        guard let paths, !paths.isEmpty else { return nil }
        // A confirmed walk is evidence of access even if OSM missed a path.
        return paths.union(walked).count
    }
    var ratio: Double? { total.map { min(1,Double(walked.count)/Double($0)) } }
    var percentage: String {
        guard let ratio else { return "자료 필요" }
        if ratio > 0 && ratio < 0.001 { return "0.1% 미만" }
        if ratio < 1 && ratio > 0.999 { return "99.9% 초과" }
        return String(format:"%.1f%%",ratio*100)
    }
}

enum RoadSurvey {
    struct Response: Decodable {
        let remark: String?
        let elements: [Way]
        struct Way: Decodable { let geometry: [Vertex?]? }
        struct Vertex: Decodable { let lat, lon: Double }
    }

    static func query(_ d: District) -> String {
        let area = "\(d.south-0.001),\(d.west-0.001),\(d.north+0.001),\(d.east+0.001)"
        return """
        [out:json][timeout:45];
        way["highway"~"^(footway|path|pedestrian|steps|living_street|residential|unclassified|service|track|tertiary|secondary|primary|tertiary_link|secondary_link)$"]["area"!="yes"]["foot"!~"^(no|private|use_sidepath)$"]["access"!~"^(no|private|customers|military|permit)$"]["motorroad"!="yes"](\(area));
        out geom(\(area));
        """
    }

    static func cells(from data: Data, in d: District) throws -> Set<UInt64> {
        let response = try JSONDecoder().decode(Response.self,from:data)
        guard response.remark == nil else { throw URLError(.badServerResponse) }
        let shape = DistrictShape(d)
        var checked = Set<UInt64>(), valid = Set<UInt64>()
        func include(_ p: Geo) {
            guard d.overlaps(p) else { return }
            let id = Point(lat:p.lat,lng:p.lng).cell(10)
            if checked.insert(id).inserted, let center = Geo.center(of:id), shape.contains(center) {
                valid.insert(id)
            }
        }
        for way in response.elements {
            try Task.checkCancellation()
            var prior: Geo?
            for v in way.geometry ?? [] {
                guard let v, (32...40).contains(v.lat), (123...133).contains(v.lon) else {
                    prior = nil; continue
                }
                let p = Geo(v.lat,v.lon)
                include(p)
                if let a = prior {
                    let length = hypot((p.lat-a.lat)*111000,(p.lng-a.lng)*90000)
                    let count = min(2000,max(1,Int(ceil(length/10))))
                    for i in 1..<count {
                        let t = Double(i)/Double(count)
                        include(Geo(a.lat+(p.lat-a.lat)*t,a.lng+(p.lng-a.lng)*t))
                    }
                }
                prior = p
            }
        }
        guard !valid.isEmpty else { throw URLError(.zeroByteResource) }
        return valid
    }
}

import SQLite3

// Read the same offline dataset as the Android client. Never write to the bundle.
final class ConquestCatalog {
    private var db: OpaquePointer?
    private var excluded: OpaquePointer?
    private(set) var totals = [String:Int]()
    private(set) var version = "unknown"
    init?() {
        guard let url = Bundle.main.url(forResource:"conquest",withExtension:"db"),
              sqlite3_open_v2(url.path,&db,SQLITE_OPEN_READONLY,nil) == SQLITE_OK else { return nil }
        var stmt: OpaquePointer?
        defer { sqlite3_finalize(stmt) }
        guard sqlite3_prepare_v2(db,"SELECT dong_code, reachable_cells FROM dong UNION ALL SELECT 'version',value FROM meta WHERE key='version'",-1,&stmt,nil) == SQLITE_OK,
              sqlite3_prepare_v2(db,"SELECT 1 FROM excluded_cell WHERE cell IN (?,?,?,?,?,?) LIMIT 1",-1,&excluded,nil) == SQLITE_OK else { return nil }
        while sqlite3_step(stmt) == SQLITE_ROW {
            let code = String(cString:sqlite3_column_text(stmt,0))
            if code == "version" { version = String(cString:sqlite3_column_text(stmt,1)) }
            else { totals[code] = Int(sqlite3_column_int(stmt,1)) }
        }
    }
    deinit { sqlite3_finalize(excluded); sqlite3_close(db) }
    func reachable(_ id:UInt64) -> Bool {
        sqlite3_reset(excluded)
        for level:Int32 in 5...10 {
            var parent:UInt64 = 0
            guard cellToParent(id,level,&parent) == 0 else { return false }
            sqlite3_bind_int64(excluded,level-4,Int64(bitPattern:parent))
        }
        return sqlite3_step(excluded) == SQLITE_DONE
    }
}
