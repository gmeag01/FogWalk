import SwiftUI

@MainActor final class RegionModel: ObservableObject {
    struct Coverage: Codable, Sendable {
        let cells: Set<UInt64>
        let date: Date
    }
    let catalog = ConquestCatalog()
    @Published var banner: String?
    private var initialized = false
    private var index: DistrictIndex?
    private var counted = Set<UInt64>()
    @Published var areas: [District] = []
    @Published var here: District?
    @Published var walked = [String:Set<UInt64>]()
    @Published var coverage = [String:Coverage]()
    @Published var busy: String?
    @Published var failed: String?
    @Published var unavailable = false
    private let folder = URL.applicationSupportDirectory.appending(path:"Paths-20261001-v1")

    func load() async {
        guard index == nil else { return }
        do {
            guard let url = Bundle.main.url(forResource:"Korea",withExtension:"districts") else {
                throw CocoaError(.fileNoSuchFile)
            }
            let dir = folder
            let result = try await Task.detached(priority:.userInitiated) {
                let index = try DistrictIndex(url:url)
                var saved = [String:Coverage]()
                for file in (try? FileManager.default.contentsOfDirectory(at:dir,includingPropertiesForKeys:nil)) ?? [] {
                    if let data = try? Data(contentsOf:file), let value = try? JSONDecoder().decode(Coverage.self,from:data) {
                        saved[file.lastPathComponent] = value
                    }
                }
                return (index,saved)
            }.value
            index = result.0
            areas = result.0.areas
            coverage = result.1
        } catch { unavailable = true }
    }

    func district(_ p:Point) -> District? { index?.lookup(Geo(p.lat,p.lng)) }
    func name(lat:Double,lng:Double) -> String? {
        index?.lookup(Geo(lat,lng))?.name
    }

    func locate(_ point: Point?) {
        let next = point.flatMap { index?.lookup(Geo($0.lat,$0.lng)) }
        if next?.id != here?.id { here = next }
    }

    func update(_ ids: Set<UInt64>) {
        guard index != nil else { return }
        if !counted.isSubset(of:ids) { counted = []; walked = [:] }
        var groups = walked
        for id in ids.subtracting(counted) {
            if catalog?.reachable(id) != false, let center = Geo.center(of:id), let d = index?.lookup(center) {
                groups[d.id,default:[]].insert(id)
            }
        }
        if initialized {
            for (code,cells) in groups where cells.count > (walked[code]?.count ?? 0) {
                guard let total = catalog?.totals[code], total > 0,
                      let area = areas.first(where:{$0.id == code}) else { continue }
                let before = walked[code]?.count ?? 0
                if let tier = targets.last(where:{ before*100 < $0*total && cells.count*100 >= $0*total }) {
                    banner = "\(area.name) 정복률 \(tier)% 달성!"
                }
            }
        }
        initialized = true
        walked = groups
        counted = ids
    }

    func gains(for cells:Set<UInt64>) -> [String:Double] {
        guard let catalog else { return [:] }
        var result = [String:Double]()
        for id in cells where catalog.reachable(id) {
            guard let c = Geo.center(of:id), let d = index?.lookup(c),
                  let total = catalog.totals[d.id], total > 0 else { continue }
            result[d.id,default:0] += 100.0 / Double(total)
        }
        return result
    }
    func progress(_ d: District) -> DistrictProgress {
        DistrictProgress(walked:walked[d.id] ?? [],paths:coverage[d.id]?.cells,reachable:catalog?.totals[d.id])
    }

    func download(_ area: District) async {
        guard busy == nil else { return }
        busy = area.id
        failed = nil
        defer { busy = nil }
        do {
            var request = URLRequest(url:URL(string:"https://overpass-api.de/api/interpreter")!,timeoutInterval:75)
            request.httpMethod = "POST"
            request.setValue("FogExplorer/1.0 (iOS)",forHTTPHeaderField:"User-Agent")
            request.setValue("application/x-www-form-urlencoded",forHTTPHeaderField:"Content-Type")
            var form = URLComponents()
            form.queryItems = [URLQueryItem(name:"data",value:RoadSurvey.query(area))]
            request.httpBody = form.percentEncodedQuery?.replacingOccurrences(of:"+",with:"%2B").data(using:.utf8)
            let (data,response) = try await URLSession.shared.data(for:request)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
            let dir = folder
            coverage[area.id] = try await Task.detached(priority:.utility) {
                let value = Coverage(cells:try RoadSurvey.cells(from:data,in:area),date:Date())
                try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
                try JSONEncoder().encode(value).write(to:dir.appending(path:area.id),options:.atomic)
                return value
            }.value
        } catch { failed = area.id }
    }
}

private let targets = [25,50,75,90,100]

private extension DistrictProgress {
    var goal: String {
        guard let total else { return "보행로 불러오기" }
        guard let n = targets.first(where:{ $0 * total > walked.count * 100 }) else { return "정복 완료" }
        return "\(n)%까지 \((total * n + 99) / 100 - walked.count)칸"
    }
}

struct RegionBar: View {
    @ObservedObject var model: RegionModel
    let count: Int
    let hasFix: Bool
    var body: some View {
        let progress = model.here.map { model.progress($0) }
        VStack(alignment:.leading,spacing:4) {
            HStack(spacing:5) {
                Text(model.here?.title ?? (hasFix ? "지역 확인 중" : "저장된 탐험 지역"))
                Image(systemName:"chevron.right").font(.caption)
            }.font(.subheadline.bold())
            if let p = progress, let ratio = p.ratio {
                Text(p.percentage).font(.walkNumber(54)).foregroundStyle(Color.lime)
                ProgressView(value:ratio).tint(Color.lime)
                Text(p.goal).font(.caption.bold())
            } else {
                Text("\(progress?.walked.count ?? count)칸").font(.walkNumber(42))
                Text(hasFix ? "지역 정복률 보기" : "전체 누적").font(.caption.bold())
            }
        }.lineLimit(1).minimumScaleFactor(0.65).frame(width:156,alignment:.leading).contentShape(Rectangle())
    }
}

private struct DistrictMosaic: View {
    let area: District
    let progress: DistrictProgress
    var body: some View {
        Canvas { g,size in
            let latitude = (area.north + area.south)/2
            let aspect = cos(latitude * .pi / 180)
            let scale = min(Double(size.width-12)/max(0.000001,(area.east-area.west)*aspect),
                            Double(size.height-12)/max(0.000001,area.north-area.south))
            func point(_ lat:Double,_ lng:Double) -> CGPoint {
                CGPoint(x:size.width/2 + (lng-(area.west+area.east)/2)*aspect*scale,
                        y:size.height/2 - (lat-latitude)*scale)
            }
            var shape = Path()
            for polygon in area.polygons() {
                for ring in polygon where !ring.isEmpty {
                    shape.addLines(ring.map { point($0.lat,$0.lng) })
                    shape.closeSubpath()
                }
            }
            let rule = FillStyle(eoFill:true)
            g.fill(shape,with:.color(.raised),style:rule)
            g.stroke(shape,with:.color(.edge),lineWidth:1.5)
            g.clip(to:shape,style:rule)
            func tiles(_ ids:Set<UInt64>) -> Path {
                var path = Path()
                for id in ids {
                    let ring = Point.boundary(id)
                    guard !ring.isEmpty else { continue }
                    path.addLines(ring.map { point($0.lat,$0.lng) })
                    path.closeSubpath()
                }
                return path
            }
            if let paths = progress.paths, paths.count <= 5000 {
                let roads = tiles(paths)
                g.fill(roads,with:.color(.edge))
                g.stroke(roads,with:.color(.white),lineWidth:0.7)
            }
            let open = tiles(progress.walked)
            g.fill(open,with:.color(.lime))
            g.stroke(open,with:.color(.white),lineWidth:0.6)
        }.frame(height:218).accessibilityLabel("\(area.name) 해금 지도, \(progress.walked.count)칸")
    }
}

struct RegionSheet: View {
    @ObservedObject var model: RegionModel
    @Environment(\.dismiss) private var dismiss
    var embedded = false
    @State private var selected: District?
    @State private var search = ""

    private var list: [District] {
        if search.isEmpty {
            return model.areas.filter { model.walked[$0.id] != nil || model.coverage[$0.id] != nil }
                .sorted { (model.walked[$0.id]?.count ?? 0) > (model.walked[$1.id]?.count ?? 0) }
        }
        return model.areas.filter { ($0.province+" "+$0.title).contains(search) }
    }

    var body: some View {
        Group {
            if embedded { content }
            else {
                NavigationStack {
                    content.navigationTitle("지역 정복률")
                        .toolbar { Button("완료") { dismiss() } }
                }
            }
        }.preferredColorScheme(.light).tint(Color.lime)
    }

    private var content: some View {
            List {
                if search.isEmpty {
                    if let d = selected ?? model.here {
                        detail(d)
                    } else {
                        Text(model.unavailable ? "행정동 경계를 열지 못했어요." : "현재 지역을 확인할 수 없어요. 시·군·구 또는 읍·면·동을 검색해 보세요.")
                    }
                }
                Section(search.isEmpty ? "걸어 본 동네" : "검색 결과") {
                    ForEach(list) { d in
                        Button {
                            selected = d
                            search = ""
                        } label: {
                            let p = model.progress(d)
                            HStack {
                                VStack(alignment:.leading) {
                                    Text(d.title).font(.headline)
                                    Text(d.province).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                VStack(alignment:.trailing,spacing:4) {
                                    Text(p.percentage).font(.walkNumber(22)).foregroundStyle(Color.lime)
                                    Text("\(p.walked.count)칸").font(.caption).foregroundStyle(Color.muted)
                                }
                            }
                        }.buttonStyle(.plain).listRowBackground(Color.panel)
                    }
                }
                Section("자료 출처") {
                    Link("© OpenStreetMap contributors · ODbL",destination:URL(string:"https://www.openstreetmap.org/copyright")!)
                    Text("행정동 경계 2026.10.01 · 앱에서 좌표 압축")
                    Text("본 데이터는 통계청 통계지리정보서비스(SGIS, https://sgis.kostat.go.kr)에서 공공누리 제1유형으로 개방한 행정동 경계를 가공한 것이며(가공: vuski/admdongkor, https://github.com/vuski/admdongkor), CC BY 4.0으로 배포됩니다.")
                    Link("CC BY 4.0",destination:URL(string:"https://creativecommons.org/licenses/by/4.0/")!)
                }.font(.caption).listRowBackground(Color.panel)
            }
            .scrollContentBackground(.hidden).background(Color.ink)
            .searchable(text:$search,prompt:"춘천시, 교동 등 지역 검색")
            .listStyle(.plain)
    }

    private func detail(_ d: District) -> some View {
        let p = model.progress(d)
        let siblings = model.areas.filter { $0.province == d.province && $0.city == d.city }
        let cityCount = siblings.reduce(0) { $0 + (model.walked[$1.id]?.count ?? 0) }
        return Section {
            VStack(alignment:.leading,spacing:12) {
                Text(d.province+" · "+d.city+" 누적 \(cityCount)칸").font(.caption).foregroundStyle(.secondary)
                HStack {
                    Text(d.name).font(.title2.monospacedDigit().weight(.semibold))
                    Spacer()
                    if p.total != nil { Text(p.percentage).font(.walkNumber(48)).foregroundStyle(Color.lime) }
                }
                DistrictMosaic(area:d,progress:p)
                if let ratio = p.ratio, let total = p.total {
                    ProgressView(value:ratio).tint(Color.lime)
                    Text("걸어서 연 칸 \(p.walked.count) / 보행 가능 추정 \(total)칸").foregroundStyle(Color.muted)
                    HStack(spacing:4) {
                        ForEach(targets,id:\.self) { n in
                            let passed = ratio * 100 >= Double(n)
                            Text("\(n)%").font(.caption.bold()).frame(maxWidth:.infinity).padding(.vertical,6)
                                .foregroundStyle(passed ? Color.white : Color.muted)
                                .background(passed ? Color.lime : Color.raised,in:Capsule())
                        }
                    }
                    Text(p.goal).font(.subheadline.bold()).foregroundStyle(Color.lime)
                } else { Text("도보 해금 \(p.walked.count)칸") }
                if let saved = model.coverage[d.id] {
                    Text("보행로 저장일 \(saved.date.formatted(date:.abbreviated,time:.omitted))").font(.caption)
                }
            }.padding(.vertical,12).listRowBackground(Color.panel)
            if model.catalog != nil {
                Text("전국 보행 가능 칸 · 공통 DB " + (model.catalog?.version ?? "")).font(.caption).foregroundStyle(Color.muted)
            } else { Button {
                Task { await model.download(d) }
            } label: {
                if model.busy == d.id { ProgressView("보행로 확인 중") }
                else { Text(p.total == nil ? "보행로 불러오기" : "보행로 업데이트") }
            }.disabled(model.busy != nil).listRowBackground(Color.panel) }
            if model.failed == d.id {
                Text("보행로 자료를 가져오거나 저장하지 못했어요. 잠시 후 다시 시도해 주세요.").foregroundStyle(.orange)
            }
            if selected != nil { Button("현재 지역으로 돌아가기") { selected = nil } }
        } header: {
            Text(selected == nil ? "현재 지역" : "선택한 지역")
        } footer: {
            if model.catalog != nil {
                Text("공통 데이터베이스에서 제외된 칸과 차량으로 통과한 구역은 정복률에 포함되지 않아요.")
            } else { Text("버튼을 누르면 선택한 지역의 경계 사각형을 Overpass에 전송해요. GPS 위치와 이동 경로는 보내지 않아요.\n\n칸 중심이 이 지역에 속하는 보행 가능 추정 도로 칸과 실제 도보 해금 칸을 합쳐 계산해요. © OpenStreetMap contributors 자료의 누락이나 통행 제한에 따라 실제와 다를 수 있어요.") }
        }
    }
}
