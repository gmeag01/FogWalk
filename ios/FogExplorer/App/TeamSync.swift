import SwiftUI
import UserNotifications
import CoreLocation
import CoreMotion
import SwiftData
import Security
import zlib

enum TeamNotice {
    static func enable() {
        UNUserNotificationCenter.current().requestAuthorization(options:[.alert,.sound]) { _,_ in }
    }
    static func send(_ message:String) {
        let content = UNMutableNotificationContent()
        content.title = "FogWalk"
        content.body = message
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier:UUID().uuidString,content:content,trigger:nil)) { _ in }
    }
}

struct Spot: Identifiable, Codable, Equatable {
    let id:String
    let title:String
    let lat,lng:Double
    let tier:Int
    var point:Point { Point(lat:lat,lng:lng) }
}

@MainActor final class Discovery: ObservableObject {
    @Published var spots = (try? JSONDecoder().decode([Spot].self,from:UserDefaults.standard.data(forKey:"discoveries") ?? Data())) ?? []
    @Published var selected:Spot?
    private var district:String?
    private var arrived = Date()
    private var start:Date?
    private var last:Date?
    func stopWalking() { start = nil }
    func reset() { district = nil; start = nil; last = nil }
    func observe(_ p: Point, model:RegionModel, visited:Set<UInt64>,walking:Bool) {
        guard let area = model.district(p) else { reset(); return }
        let now = Date()
        if let last, now.timeIntervalSince(last) > 120 { reset() }
        last = now
        if district != area.id { arrived = now; district = area.id; start = nil }
        if now.timeIntervalSince(arrived) >= 300, model.walked[area.id]?.isEmpty != false,
           !spots.contains(where:{$0.id == area.id}) {
            let spot = Spot(id:area.id,title:area.title,lat:p.lat,lng:p.lng,tier:0)
            spots.append(spot)
            UserDefaults.standard.set(try? JSONEncoder().encode(spots),forKey:"discoveries")
            TeamNotice.send(area.title+"에 처음 왔어요. 탐험을 시작해 보세요.")
            selected = spot
        }
        guard walking, model.walked[area.id]?.isEmpty == false, !visited.contains(p.cell(10)) else { start = nil; return }
        if start == nil { start = now }
        guard let since = start, now.timeIntervalSince(since) >= 180,
              now.timeIntervalSince1970-UserDefaults.standard.double(forKey:"lastWalkNudge") >= 10800 else { return }
        UserDefaults.standard.set(now.timeIntervalSince1970,forKey:"lastWalkNudge")
        TeamNotice.send("안개 속을 걷고 있어요. 탐험을 시작해 보세요.")
        selected = Spot(id:"walk",title:area.title,lat:p.lat,lng:p.lng,tier:0)
        start = nil
    }
}

// Only markers receive touches. Pan, tilt and pinch continue to the map.
@MainActor final class SpotLayer: UIView {
    var project:((Point)->CGPoint)?
    var choose:((Spot)->Void)?
    var items:[Spot] = [] { didSet { if oldValue != items { redraw() } } }
    private var buttons = [UIButton]()
    override func point(inside point: CGPoint,with event:UIEvent?) -> Bool {
        buttons.contains { !$0.isHidden && $0.frame.contains(point) }
    }
    func redraw() {
        guard let project else { return }
        var groups = [(CGPoint,[Spot])]()
        for item in items {
            let p = project(item.point)
            guard bounds.contains(p),p.y < bounds.maxY-44 else { continue }
            if let i = groups.firstIndex(where:{hypot($0.0.x-p.x,$0.0.y-p.y)<42}) { groups[i].1.append(item) }
            else { groups.append((p,[item])) }
        }
        while buttons.count > groups.count { buttons.removeLast().removeFromSuperview() }
        for (i,group) in groups.enumerated() {
            if i == buttons.count {
                let b = UIButton(type:.system)
                b.bounds = CGRect(x:0,y:0,width:40,height:40)
                b.layer.cornerRadius = 20
                b.layer.borderWidth = 2
                b.layer.borderColor = UIColor.white.cgColor
                b.tintColor = .white
                addSubview(b)
                buttons.append(b)
            }
            let b = buttons[i], list = group.1
            b.center = group.0
            if b.accessibilityIdentifier == list.map(\.id).joined(separator:",") { continue }
            b.accessibilityIdentifier = list.map(\.id).joined(separator:",")
            b.backgroundColor = [UIColor(Color.lime),.systemTeal,.systemOrange,.systemRed][list[0].tier]
            b.setTitle(list.count > 1 ? String(list.count) : nil,for:.normal)
            b.setImage(list.count > 1 ? nil : UIImage(systemName:list[0].tier == 0 ? "flag.fill" : "star.fill"),for:.normal)
            b.accessibilityLabel = list.map(\.title).joined(separator:", ")
            b.menu = list.count > 1 ? UIMenu(children:list.map { spot in
                UIAction(title:spot.title) { [weak self] _ in self?.choose?(spot) }
            }) : nil
            b.showsMenuAsPrimaryAction = list.count > 1
            b.addAction(UIAction(identifier:UIAction.Identifier(rawValue:"show")) { [weak self] _ in
                if list.count == 1 { self?.choose?(list[0]) }
            },for:.touchUpInside)
        }
    }
}

struct PlaceSheet:View {
    let spot:Spot
    let save:()->Void
    let start:()->Void
    var body:some View {
        VStack(alignment:.leading,spacing:16) {
            Text(spot.tier == 0 ? "발견한 동네" : "추천 장소 · 데모 \(spot.tier)단계").foregroundStyle(Color.lime)
            Text(spot.title).font(.title.bold())
            if let url = URL(string:"https://map.naver.com/p/search/"+(spot.title.addingPercentEncoding(withAllowedCharacters:.urlPathAllowed) ?? "")) {
                Link("네이버 지도에서 보기",destination:url)
            }
            Button("여기에 핀 남기기",action:save).buttonStyle(WalkButton(primary:false))
            Button("탐험 시작",action:start).buttonStyle(WalkButton())
        }.padding(22).presentationDetents([.medium])
    }
}

private enum SyncIssue: LocalizedError {
    case invalid, message(String)
    var errorDescription:String? {
        switch self {
        case .invalid: return "서버 응답이나 백업 형식을 확인해 주세요."
        case .message(let s): return s
        }
    }
}

private enum TeamCodec {
    static func gzip(_ data:Data, unpack:Bool = false) throws -> Data {
        guard !data.isEmpty, data.count <= 64*1024*1024 else { throw SyncIssue.invalid }
        var stream = z_stream()
        let size = Int32(MemoryLayout<z_stream>.size)
        let status = unpack ? inflateInit2_(&stream,31,ZLIB_VERSION,size)
            : deflateInit2_(&stream,Z_DEFAULT_COMPRESSION,Z_DEFLATED,31,8,Z_DEFAULT_STRATEGY,ZLIB_VERSION,size)
        guard status == Z_OK else { throw SyncIssue.invalid }
        defer { if unpack { inflateEnd(&stream) } else { deflateEnd(&stream) } }
        return try data.withUnsafeBytes { (raw:UnsafeRawBufferPointer) -> Data in
            stream.next_in = UnsafeMutablePointer(mutating:raw.bindMemory(to:Bytef.self).baseAddress)
            stream.avail_in = uInt(data.count)
            var result = Data()
            var chunk = [UInt8](repeating:0,count:32768)
            while true {
                let code = chunk.withUnsafeMutableBufferPointer { buf -> Int32 in
                    stream.next_out = buf.baseAddress
                    stream.avail_out = uInt(buf.count)
                    return unpack ? inflate(&stream,Z_NO_FLUSH) : deflate(&stream,Z_FINISH)
                }
                result.append(contentsOf:chunk.prefix(32768-Int(stream.avail_out)))
                guard result.count <= 64*1024*1024 else { throw SyncIssue.invalid }
                if code == Z_STREAM_END { return result }
                guard code == Z_OK else { throw SyncIssue.invalid }
            }
        }
    }

    static func route(_ fixes:[WalkFix]) -> String {
        var bytes = [UInt8]()
        var x = 0, y = 0
        func write(_ delta:Int) {
            var v = delta < 0 ? ~(delta << 1) : delta << 1
            while v >= 32 { bytes.append(UInt8(95+(v & 31))); v >>= 5 }
            bytes.append(UInt8(63+v))
        }
        for f in fixes {
            let a = Int((f.latitude*1e5).rounded()), b = Int((f.longitude*1e5).rounded())
            write(a-x); write(b-y)
            x = a; y = b
        }
        return String(decoding:bytes,as:UTF8.self)
    }
    static func points(_ route:String) throws -> [Point] {
        var bytes = route.utf8.makeIterator()
        func delta(_ first:UInt8?) throws -> Int {
            var v = 0, next = first
            for i in 0...5 {
                guard let b = next, (63...126).contains(b) else { throw SyncIssue.invalid }
                v |= (Int(b-63)&31) << (5*i)
                if b < 95 { return v&1 == 0 ? v>>1 : ~(v>>1) }
                next = bytes.next()
            }
            throw SyncIssue.invalid
        }
        var x = 0, y = 0, result = [Point]()
        while let b = bytes.next() {
            x += try delta(b)
            y += try delta(bytes.next())
            guard abs(x)<=9000000,abs(y)<=18000000,result.count<500000 else { throw SyncIssue.invalid }
            result.append(Point(lat:Double(x)/1e5,lng:Double(y)/1e5))
        }
        return result
    }
}

private typealias JSONObject = [String:Any]
private struct TeamSession:Codable {
    let base,loginID,accessToken,refreshToken:String
    static var key:[String:Any] {
        [kSecClass as String:kSecClassGenericPassword,kSecAttrService as String:"kr.wonjae.FogExplorer.team",kSecAttrAccount as String:"session"]
    }
    static func read() -> TeamSession? {
        var query = key
        query[kSecReturnData as String] = true
        var result:CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary,&result) == errSecSuccess,let data = result as? Data else { return nil }
        return try? JSONDecoder().decode(Self.self,from:data)
    }
    func save() throws {
        let fields:[String:Any] = [kSecValueData as String:try JSONEncoder().encode(self),
            kSecAttrAccessible as String:kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        var status = SecItemUpdate(Self.key as CFDictionary,fields as CFDictionary)
        if status == errSecItemNotFound {
            status = SecItemAdd(Self.key.merging(fields){a,_ in a} as CFDictionary,nil)
        }
        guard status == errSecSuccess else { throw SyncIssue.message("로그인 정보를 키체인에 저장하지 못했어요.") }
    }
}

private final class NoRedirect:NSObject,URLSessionTaskDelegate {
    func urlSession(_ session:URLSession,task:URLSessionTask,willPerformHTTPRedirection response:HTTPURLResponse,
                    newRequest request:URLRequest,completionHandler:@escaping (URLRequest?)->Void) {
        completionHandler(nil)
    }
}

@MainActor final class TeamAccount:ObservableObject {
    @Published private var session = TeamSession.read()
    @Published var busy = false
    @Published var message = ""
    @Published var backups:[String] = []
    @Published var automatic = false
    var loginID:String? { session?.loginID }
    var server:String { session?.base ?? UserDefaults.standard.string(forKey:"teamServer") ?? "" }
    private var scope:String { server + "|" + (loginID ?? "") }
    private let defaults = UserDefaults.standard
    private let client = URLSession(configuration:.ephemeral,delegate:NoRedirect(),delegateQueue:nil)
    init() { automatic = session != nil && defaults.string(forKey:"backupAllowed") == scope }
    func allow(_ value:Bool) {
        automatic = value
        defaults.set(value ? scope : nil,forKey:"backupAllowed")
        if !value { defaults.removeObject(forKey:"backupDue") }
    }
    func run(_ job:@escaping @MainActor () async throws -> String) {
        guard !busy else { return }
        busy = true
        message = ""
        Task {
            defer { busy = false }
            do { message = try await job() }
            catch { message = error.localizedDescription }
        }
    }
    private func json(_ data:Data) throws -> JSONObject {
        guard let obj = try JSONSerialization.jsonObject(with:data) as? JSONObject else { throw SyncIssue.invalid }
        return obj
    }
    private func request(_ path:String,_ method:String = "GET",body:JSONObject? = nil,file:Data? = nil,
                         auth:Bool = true,retry:Bool = true,base:String? = nil) async throws -> Data {
        guard let url = URL(string:(base ?? server)+"/api/"+path), url.scheme == "https",url.host != nil else {
            throw SyncIssue.message("팀 서버의 HTTPS 주소가 필요해요.")
        }
        var req = URLRequest(url:url,timeoutInterval:15)
        req.httpMethod = method
        if auth {
            guard let session else { throw SyncIssue.message("다시 로그인해 주세요.") }
            req.setValue("Bearer "+session.accessToken,forHTTPHeaderField:"Authorization")
        }
        if let body {
            req.httpBody = try JSONSerialization.data(withJSONObject:body)
            req.setValue("application/json",forHTTPHeaderField:"Content-Type")
        } else if let file {
            req.httpBody = file
            req.setValue("application/gzip",forHTTPHeaderField:"Content-Type")
        }
        let (data,response) = try await client.data(for:req)
        guard let http = response as? HTTPURLResponse else { throw SyncIssue.invalid }
        if http.statusCode == 401, auth, retry, let session {
            let renewed = try await request("auth/refresh","POST",body:["refreshToken":session.refreshToken],auth:false)
            try storeSession(renewed,base:session.base,login:session.loginID)
            return try await request(path,method,body:body,file:file,retry:false)
        }
        guard (200...299).contains(http.statusCode) else {
            if http.statusCode == 401 && path == "auth/refresh" { clear() }
            let reason = (try? json(data))?["message"] as? String
            throw SyncIssue.message(reason ?? "팀 서버 오류 (\(http.statusCode))")
        }
        return data
    }
    private func storeSession(_ data:Data,base:String,login:String) throws {
        let result = try json(data)
        guard let access = result["accessToken"] as? String, let refresh = result["refreshToken"] as? String else { throw SyncIssue.invalid }
        let user = (result["user"] as? JSONObject)?["loginId"] as? String ?? login
        let next = TeamSession(base:base,loginID:user,accessToken:access,refreshToken:refresh)
        try next.save()
        session = next
        defaults.set(base,forKey:"teamServer")
        automatic = defaults.string(forKey:"backupAllowed") == scope
    }
    func login(_ address:String,_ login:String,_ password:String,signup:Bool) async throws -> String {
        let base = address.trimmingCharacters(in:.whitespacesAndNewlines).trimmingCharacters(in:CharacterSet(charactersIn:"/"))
        guard let url = URL(string:base),url.scheme == "https",url.user == nil,url.password == nil,
              url.host != nil,url.query == nil,url.fragment == nil else { throw SyncIssue.message("팀 API 서버의 HTTPS 주소를 입력해 주세요.") }
        let body = ["loginId":login,"password":password]
        if signup { _ = try await request("auth/signup","POST",body:body,auth:false,base:base) }
        let data = try await request("auth/login","POST",body:body,auth:false,base:base)
        try storeSession(data,base:base,login:login)
        return "로그인했어요."
    }
    private func clear() {
        SecItemDelete(TeamSession.key as CFDictionary)
        session = nil
        backups = []
        automatic = false
    }
    func logout() async throws -> String {
        if let session { _ = try? await request("auth/logout","POST",body:["refreshToken":session.refreshToken],auth:false) }
        clear()
        return "로그아웃했어요."
    }
    func removeRemote(account:Bool) async throws -> String {
        _ = try await request(account ? "me" : "backups","DELETE")
        allow(false)
        backups = []
        if account { clear() }
        return account ? "회원 탈퇴가 완료됐어요." : "서버 백업을 삭제했어요."
    }
    func list() async throws -> String {
        let data = try await request("backups")
        guard let items = try json(data)["items"] as? [JSONObject] else { throw SyncIssue.invalid }
        backups = items.compactMap { $0["id"] as? String }
        return backups.isEmpty ? "저장된 백업이 없어요." : "최근 백업부터 표시해요."
    }
    func schedule(_ store:CellStore,_ journal:PinJournal,_ regions:RegionModel,retry:Bool = false) {
        guard automatic, session != nil else { return }
        if !retry { defaults.set(scope,forKey:"backupDue") }
        guard defaults.string(forKey:"backupDue") == scope else { return }
        run { try await self.upload(store,journal,regions) }
    }
    func upload(_ store:CellStore,_ journal:PinJournal,_ regions:RegionModel) async throws -> String {
        guard journal.failure == nil else { throw SyncIssue.invalid }
        let now = Int(Date().timeIntervalSince1970*1000)
        var visited = [[Any]](), passed = [[Any]]()
        for cell in try store.context.fetch(FetchDescriptor<VisitedCell>()) {
            guard let id = UInt64(cell.key,radix:16), isValidCell(id) != 0 else { continue }
            let item:[Any] = [cell.key,cell.firstAt ?? now]
            if getResolution(id) == 10 { visited.append(item) }
            if getResolution(id) == 9 { passed.append(item) }
        }
        let pins:[JSONObject] = journal.pins.map { p in
            let time = Int(p.date.timeIntervalSince1970*1000)
            return ["id":p.remoteID ?? p.id.uuidString,"createdAt":time,"updatedAt":p.updatedAt ?? time,
                "lat":p.lat,"lng":p.lng,"placeName":p.name,"memo":p.memo,"deleted":p.deleted ?? false,
                "accuracyM":NSNull(),"fixedAt":time,"adjusted":p.adjusted ?? false,"pickMethod":p.method ?? "MY_LOCATION"]
        }
        var walks = [JSONObject]()
        for s in store.sessions {
            guard let end = s.ended else { continue }
            let fixes = try store.fixes(for:s)
            let count = journal.pins.filter { $0.deleted != true && $0.date >= s.startDate && $0.date <= s.lastDate }.count
            let item:JSONObject = ["id":s.remoteID ?? s.key.uuidString,"startedAt":s.started*1000,"endedAt":end*1000,
                "walkDistanceM":s.meters,"walkDurationS":s.walkingSeconds,"steps":s.steps,"newCells":s.newCells,
                "pinCount":count,"dongGains":s.gains ?? [:],"route":TeamCodec.route(fixes)]
            walks.append(item)
        }
        let payload:JSONObject = ["formatVersion":1,"createdAt":now,"app":["platform":"ios","version":"1.0"],
            "conquestDbVersion":regions.catalog?.version ?? "unknown","visitedCells":visited,
            "passedCells":passed,"pins":pins,"sessions":walks]
        let data = try JSONSerialization.data(withJSONObject:payload)
        let file = try await Task.detached { try TeamCodec.gzip(data) }.value
        _ = try await request("backups","POST",file:file)
        defaults.removeObject(forKey:"backupDue")
        return "백업 완료 · \(visited.count)칸, 핀 \(pins.count)개, 탐험 \(walks.count)회"
    }

    func restore(_ identifier:String,_ tracker:Tracker,_ journal:PinJournal) async throws -> String {
        guard backups.contains(identifier),identifier.range(of:"^[a-zA-Z0-9_-]+$",options:.regularExpression) != nil else { throw SyncIssue.invalid }
        let packed = try await request("backups/"+identifier)
        let data = try await Task.detached { try TeamCodec.gzip(packed,unpack:true) }.value
        let obj = try json(data)
        guard let db = tracker.store, tracker.canRestore, journal.failure == nil,
              obj["formatVersion"] as? Int == 1,let visits = obj["visitedCells"] as? [[Any]],
              let passed = obj["passedCells"] as? [[Any]],let pins = obj["pins"] as? [JSONObject],
              let sessions = obj["sessions"] as? [JSONObject] else { throw SyncIssue.invalid }
        var local = journal.pins
        for pin in pins {
            guard let id = pin["id"] as? String,let updated = pin["updatedAt"] as? Int,
                  let time = pin["createdAt"] as? Int,let lat = pin["lat"] as? Double,let lng = pin["lng"] as? Double,
                  abs(lat)<=90, abs(lng)<=180 else { throw SyncIssue.invalid }
            let old = local.firstIndex { ($0.remoteID ?? $0.id.uuidString) == id }
            if let old, (local[old].updatedAt ?? Int(local[old].date.timeIntervalSince1970*1000)) >= updated { continue }
            if pin["deleted"] as? Bool == true {
                if let old { local[old].deleted = true; local[old].updatedAt = updated }
                continue
            }
            var p = JournalPin(lat:lat,lng:lng,name:pin["placeName"] as? String ?? "저장한 핀")
            p.remoteID = id
            p.date = Date(timeIntervalSince1970:Double(time)/1000)
            p.updatedAt = updated
            p.adjusted = pin["adjusted"] as? Bool
            p.method = pin["pickMethod"] as? String
            p.memo = pin["memo"] as? String ?? ""
            if let old { p.id = local[old].id; p.photo = local[old].photo; local[old] = p }
            else { local.append(p) }
        }
        let previous = journal.pins
        var savedPins = false
        do {
            var cells = [String:VisitedCell]()
            for c in try db.context.fetch(FetchDescriptor<VisitedCell>()) { cells[c.key] = c }
            for (pairs,resolution) in [(visits,Int32(10)),(passed,Int32(9))] {
                for pair in pairs {
                    guard pair.count == 2,let key = pair[0] as? String,let id = UInt64(key,radix:16),
                          let time = pair[1] as? Int,isValidCell(id) != 0,getResolution(id) == resolution else { throw SyncIssue.invalid }
                    let canonical = String(id,radix:16)
                    if let existing = cells[canonical] { existing.firstAt = min(existing.firstAt ?? time,time) }
                    else {
                        let cell = VisitedCell(id)
                        cell.firstAt = time
                        db.context.insert(cell)
                        cells[canonical] = cell
                    }
                }
            }
            var keys = Set(db.sessions.map { $0.remoteID ?? $0.key.uuidString })
            var imported = [WalkSession]()
            for walk in sessions {
                guard let id = walk["id"] as? String,let start = walk["startedAt"] as? Int,
                      let end = walk["endedAt"] as? Int,end >= start,start >= 0,end < 4102444800000,
                      keys.insert(id).inserted else { continue }
                let s = WalkSession(started:start/1000)
                s.remoteID = id
                s.lastWalk = end/1000
                s.ended = end/1000
                s.meters = walk["walkDistanceM"] as? Double ?? 0
                s.walkingSeconds = walk["walkDurationS"] as? Int ?? 0
                s.steps = walk["steps"] as? Int ?? 0
                s.newCells = walk["newCells"] as? Int ?? 0
                s.gains = walk["dongGains"] as? [String:Double]
                guard (0...1e9).contains(s.meters),(0...10000000).contains(s.newCells) else { throw SyncIssue.invalid }
                let points = try TeamCodec.points(walk["route"] as? String ?? "")
                s.fixCount = points.count
                db.context.insert(s)
                for (i,point) in points.enumerated() {
                    let t = s.started + (s.lastWalk-s.started)*i/max(1,points.count-1)
                    let sample = Sample(time:t,point:point,motion:.walk,speed:0,accuracy:0,steps:0)
                    let split = i == 0 || hypot(point.x-points[i-1].x,point.y-points[i-1].y)>300
                    db.context.insert(WalkFix(session:s.key,sample:sample,startsSegment:split))
                }
                imported.append(s)
            }
            try journal.replace(local.sorted{$0.date > $1.date})
            savedPins = true
            try db.context.save()
            db.ids.formUnion(cells.keys.compactMap { UInt64($0,radix:16) }.filter { CellStore.isWalkCell($0) })
            db.passedIDs.formUnion(cells.keys.compactMap { UInt64($0,radix:16) }.filter { getResolution($0) == 9 })
            db.sessions = (db.sessions+imported).sorted { $0.started > $1.started }
            tracker.reloadAfterMerge()
            return "복원 완료 · 탐험 \(imported.count)회 추가"
        } catch {
            db.context.rollback()
            if savedPins { try journal.replace(previous) }
            throw error
        }
    }
}

struct AccountPanel:View {
    @ObservedObject var account:TeamAccount
    @ObservedObject var tracker:Tracker
    @ObservedObject var journal:PinJournal
    @ObservedObject var regions:RegionModel
    let recording:Bool
    @State private var address = ""
    @State private var user = ""
    @State private var password = ""
    @State private var selected:String?
    @State private var removal = false
    @State private var deletingAccount = false
    var body:some View {
        Form {
            if let id = account.loginID {
                Section(id) {
                    Text(account.server).font(.caption)
                    Toggle("탐험 종료 후 자동 백업",isOn:Binding(get:{account.automatic},set:account.allow))
                    Button("지금 백업") {
                        if let db = tracker.store { account.run { try await account.upload(db,journal,regions) } }
                    }.disabled(recording)
                    Button("백업 목록 불러오기") { account.run { try await account.list() } }
                    Button("로그아웃") { account.run { try await account.logout() } }
                }
                if !account.backups.isEmpty {
                    Section("복원할 백업") {
                        ForEach(account.backups,id:\.self) { id in
                            Button("복원 · "+id) { selected = id }.disabled(recording)
                        }
                    }
                }
                Section("서버 데이터 관리") {
                    Button("서버 백업 전체 삭제",role:.destructive) { deletingAccount = false; removal = true }
                    Button("회원 탈퇴",role:.destructive) { deletingAccount = true; removal = true }
                }.disabled(recording)
                Text("탐험을 종료한 뒤 백업·복원할 수 있어요. 이 기기의 해금 칸, 차량 통과 구역, 핀 위치·메모, 탐험 경로를 계정에 병합해요. 사진·구매 내역은 기기에 남아요.").font(.footnote)
            } else {
                Section("팀 API 서버") {
                    TextField("https://…",text:$address).keyboardType(.URL)
                    TextField("아이디",text:$user)
                    SecureField("비밀번호",text:$password)
                }.textInputAutocapitalization(.never).autocorrectionDisabled()
                Section {
                    Button("로그인") { submit(false) }
                    Button("회원가입 후 로그인") { submit(true) }
                }.disabled(user.isEmpty || password.isEmpty || address.isEmpty)
            }
            if account.busy { ProgressView() }
            if !account.message.isEmpty { Text(account.message) }
        }.navigationTitle("계정 및 백업").onAppear { address = account.server }
            .disabled(account.busy)
            .confirmationDialog(deletingAccount ? "회원 탈퇴하고 모든 서버 기록을 삭제할까요?" : "모든 서버 백업을 삭제할까요?",
                                isPresented:$removal,titleVisibility:.visible) {
                Button(deletingAccount ? "회원 탈퇴" : "백업 삭제",role:.destructive) {
                    account.run { try await account.removeRemote(account:deletingAccount) }
                }
                Button("취소",role:.cancel) {}
            } message: { Text("취소할 수 없어요. 기기의 탐험 기록은 유지돼요.") }
            .confirmationDialog("기존 탐험 기록과 병합할까요? 같은 핀은 최신 내용을 사용해요.",isPresented:Binding(get:{selected != nil},set:{ if !$0 { selected = nil } }),titleVisibility:.visible) {
                if let id = selected {
                    Button("복원") { account.run { try await account.restore(id,tracker,journal) } }
                }
            }
    }
    private func submit(_ signup:Bool) {
        account.run {
            let result = try await account.login(address,user,password,signup:signup)
            if !recording, let store = tracker.store, account.automatic {
                Task { @MainActor in
                    await Task.yield()
                    account.schedule(store,journal,regions,retry:true)
                }
            }
            password = ""
            return result
        }
    }
}

extension Spot {
    static let samples = [
        Spot(id:"demo_rec_seoul_forest_alley",title:"서울숲 작은 골목 벤치",lat:37.5458,lng:127.0439,tier:1),
        Spot(id:"demo_rec_ttukseom_rooftop",title:"뚝섬역 조용한 전망 쉼터",lat:37.5478,lng:127.0482,tier:1),
        Spot(id:"demo_rec_yeonmujang_book",title:"연무장길 독립서점",lat:37.5432,lng:127.0534,tier:2),
        Spot(id:"demo_rec_seongsu_roastery",title:"성수동 골목 로스터리",lat:37.5469,lng:127.0576,tier:2),
        Spot(id:"demo_rec_yeonmujang_cafe",title:"성수역 앞 카페 거리",lat:37.5446,lng:127.0557,tier:3),
        Spot(id:"demo_rec_seoul_forest_plaza",title:"서울숲 중앙 잔디 광장",lat:37.5443,lng:127.0462,tier:3),
        Spot(id:"demo_rec_songjeong_walk",title:"송정동 뚝방길 산책로",lat:37.5486,lng:127.0615,tier:1),
    ]
}

private struct DemoTrace {
    struct Event:Decodable {
        let type:String
        let t:Int
        let n:Int?
        let kind:String?
        let lat,lng,acc:Double?
        let mock:Bool?
    }
    var events = [Event]()
    var index = 0
    var time = 0.0
    var steps = 0
    var kind = Motion.rest
    var engine = UnlockEngine()
    var fog = Fog()
    var point = Point(lat:37.5446,lng:127.0557)
    var path = [Point]()
    var finished:Bool { index == events.count }
    mutating func advance(_ dt:Double) {
        time += dt
        var ids = fog.unlocked
        while index < events.count, Double(events[index].t) <= time {
            let e = events[index]
            index += 1
            switch e.type {
            case "act":
                kind = ["IN_VEHICLE","ON_BICYCLE"].contains(e.kind ?? "") ? .drive :
                       ["ON_FOOT","WALKING"].contains(e.kind ?? "") ? .walk : .rest
                if kind == .drive { engine.block(e.t/1000); path.removeAll(); steps = 0 }
            case "step": steps += e.n ?? 0
            case "loc":
                guard let lat = e.lat,let lng = e.lng,e.mock != true else { continue }
                point = Point(lat:lat,lng:lng)
                let sample = Sample(time:e.t/1000,point:point,motion:kind,speed:0,accuracy:e.acc ?? 41,steps:steps)
                engine.ingest(sample,saved:ids)
                steps = 0
                if engine.vehicle { path.removeAll() }
                path.append(point)
                if path.count > 180 { path.removeFirst() }
            default: break
            }
            ids.formUnion(engine.due(e.t/1000))
        }
        ids.formUnion(engine.due(Int(time/1000),finish:finished))
        if ids != fog.unlocked { fog = Fog(ids) }
    }
}

struct TeamDemo:View {
    let walker:Walker?
    let trailStyle:TrailStyle
    let boxToken:String?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @State private var play = DemoTrace()
    @State private var paused = false
    @State private var rate = 10
    @State private var showSpots = true
    @State private var discoveries = [Spot]()
    @State private var selected:Spot?
    @State private var request = 0
    @State private var failed = false
    @State private var status = ""
    private var markers:[Spot] { discoveries + (showSpots ? Spot.samples : []) }
    private var moving:Bool { !paused && play.engine.walking && !play.finished }
    private func select(_ item:Spot) { selected = item }
    @ViewBuilder private var map:some View {
        #if canImport(MapboxMaps)
        if let boxToken, !failed {
            MapboxSurface(spots:markers,choose:select,walker:walker,trailStyle:trailStyle,token:boxToken,
                         center:play.point,fog:play.fog,wide:true,trail:play.path,walking:moving,request:request,place:nil,
                         details:MapDetails(light:.day,trees:true,facades:true,landmarks:true,labels:true),
                         flat:true,raised:false,failed:$failed)
        } else { basic }
        #else
        basic
        #endif
    }
    @ViewBuilder private var basic:some View {
        #if canImport(NMapsMap)
        if NaverConfig.ready {
            NaverMap(spots:markers,choose:select,walker:walker,trailStyle:trailStyle,center:play.point,fog:play.fog,
                     wide:true,trail:play.path,walking:moving,request:request,
                     appearance:MapAppearance(look:.standard,styleID:"",height:1,tilt:0,attempt:0),status:$status)
        } else { grid }
        #else
        grid
        #endif
    }
    private var grid:some View {
        LocalGrid(walker:walker,trailStyle:trailStyle,center:play.point,fog:play.fog,wide:true,trail:play.path,walking:moving)
    }
    var body:some View {
        VStack {
            HStack {
                Text("성수동 · 시연 기록은 저장되지 않아요").font(.subheadline.bold())
                Spacer()
                Button("종료") { dismiss() }
            }.padding(.horizontal)
            map.clipped()
            VStack(spacing:12) {
                HStack {
                    Text(play.engine.vehicle ? "차량 · 해금 차단" : play.engine.walking ? "걷는 중" : "도보 확인 중")
                    Spacer()
                    Text("대기 \(play.engine.pendingCount) · 해금 \(play.fog.cells.count)칸")
                }.font(.subheadline.bold())
                ProgressView(value:min(play.time,Double(play.events.last?.t ?? 1)),total:Double(play.events.last?.t ?? 1))
                Picker("배속",selection:$rate) {
                    ForEach([1,5,10,20,50],id:\.self) { Text("\($0)×").tag($0) }
                }.pickerStyle(.segmented)
                HStack {
                    Toggle("추천 보기",isOn:$showSpots)
                    Spacer()
                    Button("발견 체험") {
                        let item = Spot(id:"demo",title:"새 동네 발견",lat:play.point.lat,lng:play.point.lng,tier:0)
                        discoveries = [item]
                        selected = item
                    }
                }
                HStack {
                    Button(play.finished ? "재생 완료" : paused ? "다시 시작" : "일시정지") { paused.toggle() }
                        .buttonStyle(WalkButton()).disabled(play.finished)
                    Button("처음부터") {
                        let events = play.events
                        play = DemoTrace(events:events)
                        discoveries = []; paused = false; request += 1
                    }.buttonStyle(WalkButton(primary:false))
                }
                if play.events.isEmpty { Text(status).font(.caption) }
            }.padding()
        }.padding(.top,8).tint(Color.lime)
            .sheet(item:$selected) { spot in
                VStack(spacing:18) {
                    Text(["발견한 동네","나만 아는 히든스팟","핫플 되기 전 스팟","이 동네 핫플"][spot.tier]).foregroundStyle(Color.lime)
                    Text(spot.title).font(.title2.bold())
                    Text("시연용 장소 · 실제 탐험에는 반영되지 않아요.").font(.caption)
                    Button("닫기") { selected = nil }
                }.presentationDetents([.medium])
            }
            .task {
                do {
                    guard let url = Bundle.main.url(forResource:"seongsu_walk_bus_walk",withExtension:"jsonl") else { throw SyncIssue.invalid }
                    let text = try String(contentsOf:url,encoding:.utf8)
                    let decoder = JSONDecoder()
                    play.events = try text.split(separator:"\n").map { try decoder.decode(DemoTrace.Event.self,from:Data($0.utf8)) }
                } catch { status = "시연 파일을 읽지 못했어요."; return }
                var last = ProcessInfo.processInfo.systemUptime
                while !Task.isCancelled {
                    do { try await Task.sleep(for:.milliseconds(100)) } catch { return }
                    let now = ProcessInfo.processInfo.systemUptime
                    if !paused && !play.finished && phase == .active && selected == nil {
                        play.advance(min(0.3,now-last)*Double(rate)*1000)
                    }
                    last = now
                }
            }
    }
}

// Foreground actions work even when the user opens the app from the lock screen.
final class WalkNotifications:NSObject,UNUserNotificationCenterDelegate {
    static let shared = WalkNotifications()
    static let action = Notification.Name("FogWalk.notification.action")
    static let identifier = "walk.active"
    func install() {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        let stop = UNNotificationAction(identifier:"finish",title:"탐험 종료",options:[.foreground,.destructive])
        let categories = ["pause","resume"].map { mode -> UNNotificationCategory in
            let button = UNNotificationAction(identifier:mode,title:mode == "pause" ? "일시정지" : "다시 시작",options:.foreground)
            return UNNotificationCategory(identifier:"walk."+mode,actions:[button,stop],intentIdentifiers:[],options:[])
        }
        center.setNotificationCategories(Set(categories))
    }
    func summary(paused:Bool,description:String) {
        let content = UNMutableNotificationContent()
        content.title = paused ? "탐험 일시정지" : "탐험 중"
        content.body = description
        content.categoryIdentifier = paused ? "walk.resume" : "walk.pause"
        content.interruptionLevel = .passive
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier:Self.identifier,content:content,trigger:nil)) { _ in }
    }
    func clear() {
        let center = UNUserNotificationCenter.current()
        center.removeDeliveredNotifications(withIdentifiers:[Self.identifier])
        center.removePendingNotificationRequests(withIdentifiers:[Self.identifier])
    }
    func userNotificationCenter(_ center:UNUserNotificationCenter,didReceive response:UNNotificationResponse,
                                withCompletionHandler completionHandler:@escaping ()->Void) {
        let id = response.actionIdentifier
        DispatchQueue.main.async {
            NotificationCenter.default.post(name:Self.action,object:id)
            completionHandler()
        }
    }
}
