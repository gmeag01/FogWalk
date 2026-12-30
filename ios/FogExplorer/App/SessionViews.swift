import SwiftUI
import CoreLocation
#if canImport(NMapsMap)
import NMapsMap
import NMapsGeometry
#endif

extension WalkSession {
    var startDate: Date { Date(timeIntervalSince1970:Double(started)) }
    var lastDate: Date { Date(timeIntervalSince1970:Double(lastWalk)) }
    var distanceText: String {
        meters < 1000 ? "\(Int(meters.rounded())) m" : String(format:"%.2f km",meters/1000)
    }
    var durationText: String {
        let t = walkingSeconds
        return t < 3600 ? String(format:"%02d:%02d",t/60,t%60)
            : String(format:"%d:%02d:%02d",t/3600,t/60%60,t%60)
    }
}

struct SessionMetrics: View {
    let session: WalkSession
    var body: some View {
        HStack(spacing:8) {
            WalkFigure(value:String(format:"%.2f",session.meters/1000),caption:"km")
            WalkFigure(value:session.durationText,caption:"시간")
            WalkFigure(value:session.steps.formatted(),caption:"걸음")
        }
    }
}

struct SessionHistory: View {
    @ObservedObject var tracker: Tracker
    @ObservedObject var journal: PinJournal
    @ObservedObject var regions: RegionModel
    private let tabs = ["기록","핀","정복률"]
    @State private var tab = 0
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(spacing:0) {
                HStack(spacing:0) {
                    ForEach(tabs.indices,id:\.self) { i in
                        Button {
                            tab = i
                        } label: {
                            Text(tabs[i]).font(.headline)
                                .foregroundStyle(tab == i ? Color.lime : Color.muted)
                                .frame(maxWidth:.infinity,minHeight:48)
                                .overlay(alignment:.bottom) {
                                    if tab == i { Rectangle().fill(Color.lime).frame(height:3) }
                                }
                        }.accessibilityAddTraits(tab == i ? .isSelected : [])
                    }
                }.background(Color.panel)
                if tab == 1 { PinList(journal:journal) }
                else if tab == 2 { RegionSheet(model:regions,embedded:true) }
                else if tracker.sessions.isEmpty {
                    ContentUnavailableView("아직 탐험 기록이 없어요",systemImage:"figure.walk",
                        description:Text("탐험을 시작하고 걸으면 이곳에 기록이 쌓여요."))
                } else if let store = tracker.store {
                    history(store)
                }
            }.background(Color.ink)
                .navigationTitle("다이어리")
                .toolbar { Button("완료") { dismiss() } }
        }.preferredColorScheme(.light).tint(Color.lime)
    }

    private func history(_ store: CellStore) -> some View {
        let months = Dictionary(grouping:tracker.sessions) { session in
            Calendar.current.dateInterval(of:.month,for:session.startDate)?.start ?? session.startDate
        }
        return ScrollView {
            LazyVStack(alignment:.leading,spacing:0) {
                ForEach(months.keys.sorted(by:>),id:\.self) { month in
                    let walks = months[month] ?? []
                    let distance = walks.reduce(0.0) { $0 + $1.meters }
                    let cells = walks.reduce(0) { $0 + $1.newCells }
                    VStack(alignment:.leading,spacing:5) {
                        Text(month,format:.dateTime.year().month(.wide)).font(.title2.bold())
                        Text("\(walks.count)회  ·  \(String(format:"%.2f",distance/1000)) km  ·  새 칸 +\(cells)")
                            .font(.subheadline).foregroundStyle(Color.muted)
                    }.padding(.vertical,18)
                    ForEach(walks.sorted { $0.started > $1.started },id:\.key) { session in
                        NavigationLink {
                            SessionDetail(session:session,store:store,regions:regions,journal:journal)
                        } label: {
                            HistoryEntry(session:session,store:store,regions:regions,journal:journal)
                        }.buttonStyle(.plain)
                    }
                }
            }.padding(.horizontal,18)
        }
    }
}

@MainActor private func groupedRoute(_ fixes:[WalkFix], appendingTo existing:[RouteSection] = []) -> [RouteSection] {
    var result = existing
    for fix in fixes {
        if result.isEmpty || fix.startsSegment {
            result.append(RouteSection(id:fix.time,coordinates:[]))
        }
        result[result.count-1].coordinates.append(
            CLLocationCoordinate2D(latitude:fix.latitude,longitude:fix.longitude))
    }
    return result
}

private extension WalkSession {
    func pins(in all:[JournalPin]) -> [JournalPin] {
        let end = ended.map { Date(timeIntervalSince1970:Double($0+1)) } ?? Date()
        return all.filter { $0.deleted != true && $0.date >= startDate && $0.date < end }
    }
}

private struct HistoryEntry: View {
    let session: WalkSession
    let store: CellStore
    @ObservedObject var regions: RegionModel
    @ObservedObject var journal: PinJournal
    @State private var parts: [RouteSection] = []
    @State private var lastLoaded = -1

    var body: some View {
        let first = parts.first?.coordinates.first
        let place = first.flatMap { regions.name(lat:$0.latitude,lng:$0.longitude) }
        let pins = session.pins(in:journal.pins)
        HStack(alignment:.top,spacing:10) {
            VStack(spacing:3) {
                Text(session.startDate,format:.dateTime.day()).font(.walkNumber(28))
                Text(session.startDate,format:.dateTime.weekday(.abbreviated)).font(.caption)
                Rectangle().fill(Color.edge).frame(width:1)
            }.frame(width:32)
            HStack(spacing:12) {
                RouteSketch(sections:parts).frame(width:78,height:84).clipShape(RoundedRectangle(cornerRadius:12))
                VStack(alignment:.leading,spacing:4) {
                    Text(session.ended == nil ? "탐험 중" : (place ?? "도보 탐험")).font(.headline)
                    Text(session.startDate,format:.dateTime.hour().minute()).font(.caption).foregroundStyle(Color.muted)
                    Text("\(session.distanceText) · \(session.durationText)").font(.subheadline.monospacedDigit())
                    Text("새 칸 +\(session.newCells)" + (pins.isEmpty ? "" : "  ·  핀 \(pins.count)"))
                        .font(.caption.bold()).foregroundStyle(Color.lime)
                }.lineLimit(1).minimumScaleFactor(0.72)
                Spacer(minLength:0)
                Image(systemName:"chevron.right").font(.caption).foregroundStyle(Color.muted)
            }.padding(12).background(Color.panel,in:RoundedRectangle(cornerRadius:18)).padding(.bottom,12)
        }.foregroundStyle(Color.paper)
            .task(id:session.fixCount) {
                if let fixes = try? store.fixes(for:session,after:lastLoaded), let last = fixes.last {
                    parts = groupedRoute(fixes,appendingTo:parts)
                    lastLoaded = last.time
                }
            }
    }
}

private struct RouteSection: Identifiable {
    let id: Int
    var coordinates: [CLLocationCoordinate2D]
}

struct SessionDetail: View {
    let session: WalkSession
    let store: CellStore
    @ObservedObject var regions: RegionModel
    @ObservedObject var journal: PinJournal
    @AppStorage("display.game") private var game = false
    @State private var sections: [RouteSection] = []
    @State private var problem: String?
    @State private var loadedThrough = -1

    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:0) {
                if let problem {
                    Text(problem).foregroundStyle(.orange)
                } else if !sections.isEmpty {
                    Group {
                        #if canImport(NMapsMap)
                        if NaverConfig.ready {
                            NaverRoute(sections:sections,active:session.ended == nil)
                        } else { RouteSketch(sections:sections) }
                        #else
                        RouteSketch(sections:sections)
                        #endif
                    }
                    .frame(height:300).clipped()
                    .accessibilityLabel("저장된 도보 경로")
                }
                VStack(alignment:.leading,spacing:18) {
                    let start = sections.first?.coordinates.first
                    let place = start.flatMap { regions.name(lat:$0.latitude,lng:$0.longitude) }
                    let pins = session.pins(in:journal.pins)
                    Text((place.map { "\($0)에서 " } ?? "") + (session.newCells > 0 ? "새 칸 \(session.newCells)개를 열었어요" : "걸은 경로를 기록했어요"))
                        .font(.title2.bold()).fixedSize(horizontal:false,vertical:true)
                    if game && session.newCells > 0 {
                        Label("획득 골드 +\(session.newCells * WalkWallet.perCell) G",systemImage:"circle.hexagongrid.fill")
                            .font(.headline.monospacedDigit()).foregroundStyle(Color.amber)
                    }
                    SessionMetrics(session:session)
                    if let gains = session.gains {
                        ForEach(gains.keys.sorted(),id:\.self) { code in
                            if let d = regions.areas.first(where:{$0.id == code}) {
                                LabeledContent(d.title+" 정복률",value:String(format:"+%.2f%%p",gains[code] ?? 0))
                                    .foregroundStyle(Color.lime)
                            }
                        }
                    }
                    Divider()
                    if !pins.isEmpty {
                        Text("탐험 중 남긴 핀 \(pins.count)개").font(.headline)
                        ScrollView(.horizontal,showsIndicators:false) {
                            HStack(alignment:.top) {
                                ForEach(pins) { pin in
                                    NavigationLink {
                                        ScrollView {
                                            PinPhoto(pin:pin)
                                            Text(pin.memo).padding()
                                        }.navigationTitle(pin.name)
                                    } label: {
                                        VStack(alignment:.leading) {
                                            Group {
                                                if let photo = pin.photo, let image = UIImage(data:photo) {
                                                    Image(uiImage:image).resizable().scaledToFill()
                                                } else {
                                                    Image(systemName:"mappin").font(.title2)
                                                }
                                            }.frame(width:112,height:78).background(Color.raised)
                                                .clipShape(RoundedRectangle(cornerRadius:12))
                                            Text(pin.name).font(.caption.bold()).frame(width:112,alignment:.leading).lineLimit(1)
                                        }
                                    }
                                }
                            }
                        }
                    }
                    VStack(spacing:8) {
                        LabeledContent("출발") { Text(session.startDate,format:.dateTime.year().month().day().hour().minute().second()) }
                        LabeledContent(session.ended == nil ? "마지막 도보" : "종료") {
                            Text(session.lastDate,format:.dateTime.year().month().day().hour().minute().second())
                        }
                    }.font(.footnote).foregroundStyle(Color.muted)
                    if sections.count > 1 {
                        Text("도보가 끊긴 구간은 선으로 잇지 않고 거리와 도보 시간에서도 제외했어요.")
                            .font(.footnote).foregroundStyle(Color.muted)
                    }
                    if session.ended != nil && !sections.isEmpty {
                        NavigationLink {
                            WalkShare(session:session,parts:sections.map(\.coordinates))
                        } label: {
                            Label("공유 카드 만들기",systemImage:"square.and.arrow.up")
                        }.buttonStyle(WalkButton())
                    }
                }.padding(22).frame(maxWidth:.infinity,alignment:.leading)
                    .background(Color.panel,in:UnevenRoundedRectangle(topLeadingRadius:24,topTrailingRadius:24))
            }
        }
        .background(Color.ink.ignoresSafeArea())
        .navigationTitle("탐험 요약").navigationBarTitleDisplayMode(.inline)
        .task(id:session.fixCount) {
            do {
                let fixes = try store.fixes(for:session,after:loadedThrough)
                guard let last = fixes.last else { return }
                sections = groupedRoute(fixes,appendingTo:sections)
                loadedThrough = last.time
                problem = nil
            } catch { problem = error.localizedDescription }
        }
    }
}

import PhotosUI

struct JournalPin: Identifiable, Codable {
    var id = UUID()
    var date = Date()
    var lat, lng: Double
    var name: String
    var memo = ""
    var photo: Data?
    var method:String?
    var remoteID:String?
    var adjusted:Bool?
    var updatedAt:Int?
    var deleted:Bool?
}

@MainActor final class PinJournal: ObservableObject {
    @Published private(set) var pins: [JournalPin] = []
    var visiblePins:[JournalPin] { pins.filter { $0.deleted != true } }
    @Published var failure: String?
    private let url = URL.applicationSupportDirectory.appending(path:"FogWalkPins.json")
    init() {
        guard FileManager.default.fileExists(atPath:url.path) else { return }
        do { pins = try JSONDecoder().decode([JournalPin].self,from:Data(contentsOf:url)) }
        catch { failure = "기존 핀을 읽을 수 없어 저장을 중단했어요." }
    }
    func save(_ pin: JournalPin) throws {
        guard failure == nil else { throw CocoaError(.fileReadCorruptFile) }
        var next = pins
        var edit = pin
        edit.updatedAt = Int(Date().timeIntervalSince1970*1000)
        if let i = pins.firstIndex(where:{$0.id == edit.id}) { next[i] = edit }
        else { next.insert(edit,at:0) }
        try replace(next)
    }
    func replace(_ next:[JournalPin]) throws {
        guard failure == nil else { throw CocoaError(.fileReadCorruptFile) }
        try FileManager.default.createDirectory(at:url.deletingLastPathComponent(),withIntermediateDirectories:true)
        try JSONEncoder().encode(next).write(to:url,options:[.atomic,.completeFileProtection])
        pins = next
    }
}

private struct PinPhoto: View {
    let pin: JournalPin
    var body: some View {
        ZStack {
            if let photo = pin.photo, let image = UIImage(data:photo) {
                GeometryReader { geo in
                    Image(uiImage:image).resizable().scaledToFill()
                        .frame(width:geo.size.width,height:geo.size.height)
                }
            } else {
                Image(systemName:"mappin.and.ellipse").font(.system(size:48)).foregroundStyle(Color.lime)
            }
        }.frame(maxWidth:.infinity).frame(height:190).background(Color.panel)
            .clipShape(RoundedRectangle(cornerRadius:20))
    }
}

struct PinEditor: View {
    @State var pin: JournalPin
    @ObservedObject var journal: PinJournal
    @Environment(\.dismiss) private var dismiss
    @State private var selection: PhotosPickerItem?
    @State private var problem: String?
    @State private var loading = false
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment:.leading,spacing:20) {
                    PhotosPicker(selection:$selection,matching:.images) {
                        PinPhoto(pin:pin).overlay(alignment:.bottomTrailing) {
                            Text(pin.photo == nil ? "사진 추가" : "사진 변경").font(.subheadline.bold())
                                .padding(12).background(Color.ink,in:Capsule()).padding()
                        }
                    }
                    TextField("장소 이름",text:$pin.name).font(.title2.bold())
                    Text(pin.date.formatted()).font(.subheadline).foregroundStyle(Color.muted)
                    NavigationLink("지도에서 핀 위치 옮기기") { PinAdjust(pin:$pin) }
                    Text(String(format:"%.6f, %.6f",pin.lat,pin.lng)).font(.caption.monospacedDigit())
                    Text("메모").font(.headline)
                    TextField("이곳에서 기억하고 싶은 것",text:$pin.memo,axis:.vertical)
                        .lineLimit(4...10).padding().background(Color.panel,in:RoundedRectangle(cornerRadius:18))
                    Text("사진은 기기에만 저장돼요. 백업 시 위치와 메모가 포함돼요.").font(.footnote).foregroundStyle(Color.muted)
                    if let error = journal.failure ?? problem { Text(error).foregroundStyle(Color.amber) }
                    Button(loading ? "사진 불러오는 중" : "핀 저장") {
                        do { try journal.save(pin); dismiss() } catch { problem = error.localizedDescription }
                    }.buttonStyle(WalkButton()).disabled(loading || pin.name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || journal.failure != nil)
                }.padding(20)
            }.background(Color.ink).navigationTitle("핀 추가").navigationBarTitleDisplayMode(.inline)
                .toolbar { Button("취소") { dismiss() } }
                .task(id:selection) {
                    guard let selection else { return }
                    loading = true
                    defer { if !Task.isCancelled { loading = false } }
                    do {
                        guard let data = try await selection.loadTransferable(type:Data.self),
                              let image = UIImage(data:data),
                              let small = await image.byPreparingThumbnail(ofSize:CGSize(width:1024,height:1024)),
                              let jpeg = small.jpegData(compressionQuality:0.8) else { throw CocoaError(.fileReadCorruptFile) }
                        try Task.checkCancellation()
                        pin.photo = jpeg
                        problem = nil
                    } catch { if !Task.isCancelled { problem = "사진을 불러올 수 없어요." } }
                }
        }.preferredColorScheme(.light).tint(Color.lime)
    }
}

private struct PinList: View {
    @State private var editing:JournalPin?
    @State private var removing:JournalPin?
    @ObservedObject var journal: PinJournal
    var body: some View {
        ScrollView {
            LazyVStack(spacing:12) {
                if journal.visiblePins.isEmpty {
                    ContentUnavailableView("아직 저장한 핀이 없어요",systemImage:"mappin",
                        description:Text(journal.failure ?? "탐험 중 핀 남기기를 눌러 현재 위치를 남겨 보세요."))
                }
                ForEach(journal.visiblePins) { pin in
                    NavigationLink {
                        ScrollView {
                            VStack(alignment:.leading,spacing:16) {
                                PinPhoto(pin:pin)
                                Text(pin.name).font(.title.weight(.semibold))
                                Text(pin.date.formatted()).foregroundStyle(Color.muted)
                                Text(pin.memo.isEmpty ? "저장된 메모가 없어요." : pin.memo)
                                WalkingDirections(pin:pin)
                                Button("핀 수정 · 위치 이동") { editing = pin }.buttonStyle(WalkButton())

                            }.padding(20)
                        }.background(Color.ink).navigationTitle("핀 상세").navigationBarTitleDisplayMode(.inline)
                    } label: {
                        HStack {
                            Image(systemName:"mappin.circle.fill").foregroundStyle(Color.muted)
                            VStack(alignment:.leading,spacing:4) {
                                Text(pin.name).font(.headline)
                                Text(pin.date.formatted()).font(.caption).foregroundStyle(Color.muted)
                            }
                            Spacer()
                            Image(systemName:"chevron.right")
                        }.padding(20).background(Color.panel,in:RoundedRectangle(cornerRadius:18))
                    }.buttonStyle(.plain)
                    .contextMenu {
                        Button("핀 수정") { editing = pin }
                        Button("핀 삭제",role:.destructive) { removing = pin }
                    }
                }
            }.padding()
        }.sheet(item:$editing) { item in PinEditor(pin:item,journal:journal) }
        .confirmationDialog("이 핀을 삭제할까요?",isPresented:Binding(get:{removing != nil},set:{if !$0 {removing = nil}}),titleVisibility:.visible) {
            if let item = removing {
                Button("삭제",role:.destructive) {
                    var removed = item
                    removed.deleted = true
                    do { try journal.save(removed) } catch { journal.failure = error.localizedDescription }
                }
            }
        }
    }
}

private struct WalkShare: View {
    let session: WalkSession
    let parts: [[CLLocationCoordinate2D]]
    @State private var story = true
    @State private var output: UIImage?

    // 공유 카드에는 두 끝점 주위 200m 이내의 점과 원본 좌표를 넣지 않는다.
    private var cropped: [[CGPoint]] {
        guard let a = parts.first?.first, let b = parts.last?.last else { return [] }
        let first = CLLocation(latitude:a.latitude,longitude:a.longitude)
        let last = CLLocation(latitude:b.latitude,longitude:b.longitude)
        var groups = [[CGPoint]]()
        for part in parts {
            var run = [CGPoint]()
            for c in part {
                let p = CLLocation(latitude:c.latitude,longitude:c.longitude)
                if p.distance(from:first) < 200 || p.distance(from:last) < 200 {
                    if run.count > 1 { groups.append(run) }
                    run = []
                } else {
                    run.append(routePoint(c))
                }
            }
            if run.count > 1 { groups.append(run) }
        }
        return groups
    }
    private var card: some View {
        let lines = cropped
        return VStack(spacing:16) {
            Text("FogWalk").font(.headline).foregroundStyle(Color.muted)
            if lines.isEmpty {
                Spacer()
                Image(systemName:"figure.walk").font(.system(size:58)).foregroundStyle(Color.lime)
                Spacer()
            } else {
                Canvas { g,size in
                    let points = lines.flatMap { $0 }
                    let xs = points.map(\.x), ys = points.map(\.y)
                    let x = xs.min() ?? 0, y = ys.min() ?? 0
                    let w = (xs.max() ?? x)-x, h = (ys.max() ?? y)-y
                    let scale = min((size.width-24)/max(1,w),(size.height-24)/max(1,h))
                    for line in lines {
                        var p = Path()
                        p.addLines(line.map { CGPoint(x:size.width/2+($0.x-x-w/2)*scale,
                                                     y:size.height/2+($0.y-y-h/2)*scale) })
                        g.stroke(p,with:.color(Color.lime),style:StrokeStyle(lineWidth:5,lineCap:.round,lineJoin:.round))
                    }
                }
            }
            Text("\(session.distanceText)  ·  \(session.newCells)칸").font(.title.weight(.semibold))
            Text("\(session.durationText)  /  \(session.steps)걸음").foregroundStyle(Color.muted)
        }.padding(24).frame(width:288,height:story ? 512 : 288)
            .foregroundStyle(Color.paper).background(Color.panel).environment(\.dynamicTypeSize,.medium)
    }
    var body: some View {
        ScrollView {
            VStack(spacing:20) {
                card.clipShape(RoundedRectangle(cornerRadius:18))
                Text(cropped.isEmpty ? "경로가 짧아 숫자만 공유해요." : "출발지와 도착지 주변 200m는 숨겨요.")
                    .font(.footnote).foregroundStyle(Color.muted)
                Picker("카드 비율",selection:$story) {
                    Text("스토리 9:16").tag(true)
                    Text("피드 1:1").tag(false)
                }.pickerStyle(.segmented)
                Button("공유하기") {
                    let renderer = ImageRenderer(content:card)
                    renderer.scale = 3.75
                    output = renderer.uiImage
                }.buttonStyle(WalkButton())
            }.padding(20)
        }.background(Color.ink).navigationTitle("공유 카드").navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented:Binding(get:{ output != nil },set:{ if !$0 { output = nil } })) {
                if let output { WalkActivity(image:output) }
            }
    }
}

private struct WalkActivity: UIViewControllerRepresentable {
    let image: UIImage
    func makeUIViewController(context:Context) -> UIActivityViewController {
        UIActivityViewController(activityItems:[image],applicationActivities:nil)
    }
    func updateUIViewController(_ controller:UIActivityViewController,context:Context) {}
}

private func routePoint(_ c: CLLocationCoordinate2D) -> CGPoint {
    let lat = min(85.051129,max(-85.051129,c.latitude)) * .pi / 180
    return CGPoint(x:6378137*c.longitude * .pi / 180,y:-6378137*asinh(tan(lat)))
}

private struct WalkingDirections: View {
    let pin: JournalPin
    @Environment(\.openURL) private var openURL
    @State private var failed = false
    var body: some View {
        Button("네이버 지도로 다시 가기") {
            var url = URLComponents()
            url.scheme = "nmap"
            url.host = "route"
            url.path = "/walk"
            url.queryItems = [
                URLQueryItem(name:"dlat",value:String(pin.lat)),
                URLQueryItem(name:"dlng",value:String(pin.lng)),
                URLQueryItem(name:"dname",value:pin.name),
                URLQueryItem(name:"appname",value:Bundle.main.bundleIdentifier)
            ]
            guard let destination = url.url else { failed = true; return }
            openURL(destination) { accepted in failed = !accepted }
        }.buttonStyle(WalkButton())
        .alert("네이버 지도를 열 수 없어요",isPresented:$failed) {
            Button("좌표 복사") { UIPasteboard.general.string = "\(pin.lat), \(pin.lng)" }
            Button("닫기",role:.cancel) {}
        } message: { Text("네이버 지도 앱 설치 여부를 확인하세요.") }
    }
}

private struct RouteSketch: View {
    let sections: [RouteSection]
    var body: some View {
        Canvas { g,size in
            let lines = sections.map { $0.coordinates.map(routePoint) }
            let pts = lines.flatMap { $0 }
            guard let first = pts.first, let last = pts.last else { return }
            let box = pts.reduce(CGRect.null) { $0.union(CGRect(origin:$1,size:.zero)) }
            let scale = min((size.width-44)/max(1,box.width),(size.height-44)/max(1,box.height))
            func point(_ p:CGPoint) -> CGPoint {
                CGPoint(x:size.width/2+(p.x-box.midX)*scale,y:size.height/2+(p.y-box.midY)*scale)
            }
            for line in lines {
                var path = Path()
                path.addLines(line.map(point))
                g.stroke(path,with:.color(.lime),style:StrokeStyle(lineWidth:4,lineCap:.round))
                if line.count == 1 { g.fill(Path(ellipseIn:CGRect(origin:point(line[0]),size:.zero).insetBy(dx:-3,dy:-3)),with:.color(.lime)) }
            }
            for (p,color) in [(first,Color.paper),(last,Color.lime)] {
                g.fill(Path(ellipseIn:CGRect(origin:point(p),size:.zero).insetBy(dx:-6,dy:-6)),with:.color(color))
            }
        }.background(Color.raised)
    }
}

#if canImport(NMapsMap)
private struct NaverRoute: UIViewRepresentable {
    let sections: [RouteSection]
    let active: Bool
    func makeUIView(context: Context) -> RouteMap { RouteMap() }
    func updateUIView(_ view: RouteMap, context: Context) {
        let count = sections.reduce(0) { $0+$1.coordinates.count }
        guard view.count != count || view.active != active else { return }
        view.count = count
        view.active = active
        view.overlays.forEach { $0.mapView = nil }
        view.overlays.removeAll()
        let lines = sections.map { section in
            section.coordinates.map { NMGLatLng(lat:$0.latitude,lng:$0.longitude) }
        }
        let points = lines.flatMap { $0 }
        guard let first = points.first, let last = points.last else { return }
        func mark(_ p:NMGLatLng,_ title:String,_ color:UIColor) {
            let marker = NMFMarker(position:p)
            marker.captionText = title
            marker.iconTintColor = color
            marker.mapView = view.map
            view.overlays.append(marker)
        }
        for line in lines {
            if line.count == 1 {
                if line[0] !== first && line[0] !== last { mark(line[0],"도보",.systemTeal) }
            } else if let path = NMFPolylineOverlay(line) {
                path.color = UIColor(Color.lime)
                path.width = 5
                path.mapView = view.map
                view.overlays.append(path)
            }
        }
        if first.lat == last.lat && first.lng == last.lng {
            mark(first,active ? "출발 · 최근 위치" : "출발 · 도착",.systemGreen)
        } else {
            mark(first,"출발",.systemGreen)
            mark(last,active ? "최근 위치" : "도착",.systemOrange)
        }
        if !view.fitted {
            view.pending = points
            view.setNeedsLayout()
        }
    }

    final class RouteMap: UIView {
        let map = NMFMapView(frame:.zero)
        var count = -1
        var active = false
        var overlays = [NMFOverlay]()
        var pending = [NMGLatLng]()
        var fitted = false
        override func layoutSubviews() {
            super.layoutSubviews()
            if map.superview == nil { addSubview(map) }
            map.frame = bounds
            guard !pending.isEmpty, bounds.width > 112, bounds.height > 112 else { return }
            map.layoutIfNeeded()
            let first = pending[0]
            let single = pending.allSatisfy { $0.lat == first.lat && $0.lng == first.lng }
            let update = single
                ? NMFCameraUpdate(position:NMFCameraPosition(first,zoom:17,tilt:0,heading:0))
                : NMFCameraUpdate(fit:NMGLatLngBounds(latLngs:pending),padding:56)
            fitted = true
            pending.removeAll()
            map.moveCamera(update)
        }
    }
}
#endif

#if canImport(MapboxMaps)
import MapboxMaps
#endif

// Keep the reticle fixed. Only the confirmation action changes the draft.
private struct PinAdjust:View {
    @Binding var pin:JournalPin
    @Environment(\.dismiss) private var dismiss
    @State private var reader:(() -> Point?)?
    @State private var lat = ""
    @State private var lng = ""
    @State private var error = false
    @AppStorage("mapbox.publicToken") private var token = ""
    @AppStorage("mapbox.enabled") private var preferMapbox = !NaverConfig.ready
    private var origin:Point { Point(lat:pin.lat,lng:pin.lng) }
    private var configuredToken:String {
        #if canImport(MapboxMaps)
        return token.isEmpty ? MapboxAccess.configured : token
        #else
        return ""
        #endif
    }
    private var useMapbox:Bool {
        #if canImport(MapboxMaps)
        return (preferMapbox || !NaverConfig.ready) && MapboxAccess.valid(configuredToken)
        #else
        return false
        #endif
    }
    var body:some View {
        VStack {
            if useMapbox || NaverConfig.ready {
                Text("지도를 움직여 표시할 지점을 가운데 맞춰 주세요.").font(.footnote)
                ZStack {
                    #if canImport(MapboxMaps)
                    if useMapbox { BoxPicker(origin:origin,token:configuredToken,reader:$reader) }
                    #endif
                    #if canImport(NMapsMap)
                    if !useMapbox { NaverPicker(origin:origin,reader:$reader) }
                    #endif
                    Image(systemName:"mappin.circle.fill").font(.system(size:36)).offset(y:-18)
                        .foregroundStyle(Color.lime).allowsHitTesting(false)
                    Circle().fill(Color.lime).frame(width:6,height:6).allowsHitTesting(false)
                }
            } else {
                Form {
                    TextField("위도",text:$lat)
                    TextField("경도",text:$lng)
                }.onAppear { lat = String(pin.lat); lng = String(pin.lng) }
            }
            if error { Text("위치를 확인해 주세요.").foregroundStyle(.red) }
            Button("이 위치로 옮기기") {
                var point = reader?()
                if !useMapbox && !NaverConfig.ready, let a = Double(lat),let b = Double(lng) { point = Point(lat:a,lng:b) }
                guard let p = point, abs(p.lat)<=85,abs(p.lng)<=180 else { error = true; return }
                pin.lat = p.lat; pin.lng = p.lng; pin.adjusted = true
                dismiss()
            }.buttonStyle(WalkButton()).padding()
        }.navigationTitle("핀 위치 조정")
    }
}
#if canImport(NMapsMap)
private struct NaverPicker:UIViewRepresentable {
    let origin:Point
    @Binding var reader:(() -> Point?)?
    func makeUIView(context:Context) -> NMFMapView {
        let view = NMFMapView(frame:.zero)
        let target = NMGLatLng(lat:origin.lat,lng:origin.lng)
        view.moveCamera(NMFCameraUpdate(position:NMFCameraPosition(target,zoom:18,tilt:0,heading:0)))
        DispatchQueue.main.async { [weak view] in
            reader = { [weak view] in
                guard let c = view?.cameraPosition.target else { return nil }
                return Point(lat:c.lat,lng:c.lng)
            }
        }
        return view
    }
    func updateUIView(_ view:NMFMapView,context:Context) {}
}
#endif
#if canImport(MapboxMaps)
private struct BoxPicker:UIViewRepresentable {
    let origin:Point
    let token:String
    @Binding var reader:(() -> Point?)?
    func makeUIView(context:Context) -> MapboxMaps.MapView {
        MapboxOptions.accessToken = token
        let camera = CameraOptions(center:CLLocationCoordinate2D(latitude:origin.lat,longitude:origin.lng),zoom:18)
        let view = MapboxMaps.MapView(frame:.zero,mapInitOptions:MapInitOptions(cameraOptions:camera))
        DispatchQueue.main.async { [weak view] in
            reader = { [weak view] in
                guard let view else { return nil }
                let c = view.mapboxMap.cameraState.center
                return Point(lat:c.latitude,lng:c.longitude)
            }
        }
        return view
    }
    func updateUIView(_ view:MapboxMaps.MapView,context:Context) {}
}
#endif
