import SwiftUI
import CoreLocation
import CoreMotion

@main struct FogExplorerApp: App {
    var body: some Scene { WindowGroup { Home() } }
}

@MainActor final class Tracker: NSObject, ObservableObject, @preconcurrency CLLocationManagerDelegate {
    @Published private(set) var center: Point?
    @Published private(set) var fog = Fog()
    @Published private(set) var status = "위치 확인 중"
    @Published private(set) var accuracy: Int?
    @Published private(set) var motion: Motion = .rest
    @Published private(set) var denied = false
    @Published private(set) var motionMissing = false
    @Published var failure: String?

    private let gps = CLLocationManager()
    private let meter = CMPedometer()
    private let activity = CMMotionActivityManager()
    private var engine = UnlockEngine()
    @Published private(set) var sessions: [WalkSession] = []
    private(set) var store: CellStore?
    @Published private(set) var wallet = WalkWallet()
    @Published private(set) var earnedWhileActive = 0

    var canRestore:Bool { !recording && current == nil }
    func reloadAfterMerge() {
        guard let store else { return }
        sessions = store.sessions
        fog = Fog(store.ids)
        wallet = store.wallet
    }
    func askBackground() { gps.requestAlwaysAuthorization() }

    func equip(_ item: ShopItem, purchasing: Bool) throws {
        guard let store else { throw CocoaError(.fileNoSuchFile) }
        try store.equip(item,purchasing:purchasing)
        wallet = store.wallet
    }

    var current: WalkSession? { store?.current }
    @Published private(set) var paused = false
    @Published private(set) var pendingCount = 0
    @Published private(set) var automaticEnd = 0
    @Published var vehiclePrompt = false
    @Published var locating = false
    @Published var passivePoint: Point?
    @Published var passiveTick = 0
    private let passiveActivity = CMMotionActivityManager()
    private var monitoringActivity = false
    @Published private(set) var passiveWalking = false

    private func watchPassiveMotion(_ enabled:Bool) {
        guard enabled != monitoringActivity else { return }
        monitoringActivity = enabled
        if !enabled {
            passiveActivity.stopActivityUpdates()
            passiveWalking = false
        } else if CMMotionActivityManager.isActivityAvailable() {
            passiveActivity.startActivityUpdates(to:.main) { [weak self] item in
                let walk = item?.walking == true && item?.automotive != true && item?.cycling != true
                Task { @MainActor in
                    guard let self, self.monitoringActivity else { return }
                    self.passiveWalking = walk
                }
            }
        }
    }
    var passiveEnabled = false
    weak var regions: RegionModel?
    private var stillSince: Date?
    private var driveSince: Date?
    private var autoPaused: Date?
    private var prompted = false
    private var tickTask: Task<Void,Never>?
    private var waitingLocation = false
    private var stepOffset = 0
    private var hasStarted = false

    func locateOnce() {
        guard !running else { return }
        if denied { failure = "설정에서 위치 접근을 허용해 주세요."; return }
        locating = true
        waitingLocation = true
        if gps.authorizationStatus == .notDetermined { gps.requestWhenInUseAuthorization() }
        else { gps.requestLocation() }
    }

    func togglePause(automatic:Bool = false) {
        guard recording else { return }
        if !paused {
            settle(finish:true)
            paused = true
            autoPaused = automatic ? Date() : nil
            stop(automatic ? "30분 정지 · 자동 일시정지" : "일시정지")
            store?.previousFix = nil
        } else {
            paused = false
            autoPaused = nil
            stillSince = nil
            driveSince = nil
            refresh()
        }
    }

    private func settle(finish:Bool = false) {
        guard let store else { return }
        if finish {
            do { try store.recordPasses(engine.takePasses()) }
            catch { failure = error.localizedDescription }
        }
        let snapshot = engine
        let cells = engine.due(Int(Date().timeIntervalSince1970),finish:finish)
        pendingCount = engine.pendingCount
        guard !cells.isEmpty else { return }
        do {
            let n = try store.unlock(cells) { regions?.gains(for:$0) ?? [:] }
            if n > 0 {
                fog = Fog(store.ids)
                wallet = store.wallet
                if visible { earnedWhileActive += n * WalkWallet.perCell }
                else { report?.opened(n) }
            }
        } catch { engine = snapshot; failure = error.localizedDescription }
    }

    private func tick() {
        guard recording else { return }
        if let autoPaused, Date().timeIntervalSince(autoPaused) >= 3600 {
            automaticEnd += 1
            self.autoPaused = nil
            return
        }
        guard !paused, running else { return }
        settle()
        if let stillSince, Date().timeIntervalSince(stillSince) >= 1800 {
            togglePause(automatic:true)
            TeamNotice.send("30분간 이동이 없어 탐험을 잠시 멈췄어요.")
        } else if let driveSince, !prompted, Date().timeIntervalSince(driveSince) >= 1500 {
            prompted = true
            vehiclePrompt = true
            TeamNotice.send("차량 이동이 25분 이어졌어요. 탐험을 끝낼까요?")
        }
    }

    private func checkSession(force: Bool = false) {
        guard let store else { return }
        do {
            if force {
                stepOffset = 0
                settle(finish:true)
                try store.finishIfNeeded(at:Int(Date().timeIntervalSince1970),force:true)
                autoPaused = nil
                paused = false
                stillSince = nil
                driveSince = nil
                prompted = false
                vehiclePrompt = false
                tickTask?.cancel()
                tickTask = nil
            } else if tickTask == nil {
                tickTask = Task { [weak self] in
                    while !Task.isCancelled {
                        do { try await Task.sleep(for:.seconds(1)) } catch { break }
                        guard let self else { break }
                        self.tick()
                    }
                }
            }
            sessions = store.sessions
        } catch { failure = error.localizedDescription }
    }
    @Published private(set) var report: BackgroundReport?
    var currentCell: String? {
        guard accuracy != nil, let fix = lastFix else { return nil }
        return String(Point(lat:fix.coordinate.latitude,lng:fix.coordinate.longitude).cell(10),radix:16)
    }
    private var running = false
    private var generation = 0
    private var steps = 0
    private var baseline = 0
    private var stepDate = Date.distantPast
    private var observed: Motion?
    private var lastFix: CLLocation?
    @Published private(set) var trail: [Point] = []
    @Published private(set) var lastUpdate: Date?
    @Published private(set) var stepCount = 0
    private var follow = GPSFollow()
    private var visible = false
    private var recording = false
    private var background = false
    private var timeout: Task<Void,Never>?

    override init() {
        super.init()
        WalkNotifications.shared.install()
        gps.delegate = self
        gps.desiredAccuracy = kCLLocationAccuracyBest
        gps.distanceFilter = kCLDistanceFilterNone
        gps.activityType = .fitness
        gps.showsBackgroundLocationIndicator = true
        gps.pausesLocationUpdatesAutomatically = false
    }

    func configure(active: Bool, enabled: Bool, locked: Bool) {
        if active || !enabled || !locked {
            if report?.end == nil { report?.finish(at:Date()) }
        } else if visible && running {
            report = BackgroundReport(start:Date())
        }
        visible = active
        if enabled && !recording { hasStarted = false }
        recording = enabled
        background = locked
        if store == nil {
            do {
                let db = try CellStore()
                store = db
                fog = Fog(db.ids)
                wallet = db.wallet
            } catch { failure = error.localizedDescription }
        }
        checkSession(force:!enabled)
        refresh()
        if enabled && !active && locked {
            let text = (current?.distanceText ?? "0 m") + " · " + String(stepCount) + "걸음 · 새 칸 +" + String(current?.newCells ?? 0)
            WalkNotifications.shared.summary(paused:paused,description:text)
        } else { WalkNotifications.shared.clear() }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        refresh()
        if waitingLocation && manager.authorizationStatus != .notDetermined {
            if denied { waitingLocation = false; locating = false; failure = "위치 권한이 필요해요." }
            else { gps.requestLocation() }
        }
    }

    private func refresh() {
        let auth = gps.authorizationStatus
        denied = auth == .denied || auth == .restricted
        watchPassiveMotion(!recording && passiveEnabled && !denied &&
            (visible || (background && auth == .authorizedAlways)))
        if !recording {
            if paused { paused = false }
            if stepCount != 0 { stepCount = 0 }
            if running { stop("기록 꺼짐") }
            let allowed = auth == .authorizedWhenInUse || auth == .authorizedAlways
            if passiveEnabled && allowed && (visible || (background && auth == .authorizedAlways)) {
                gps.desiredAccuracy = kCLLocationAccuracyHundredMeters
                gps.distanceFilter = kCLDistanceFilterNone
                gps.allowsBackgroundLocationUpdates = background && auth == .authorizedAlways
                gps.startUpdatingLocation()
            } else { gps.stopUpdatingLocation() }
            return
        }
        if paused {
            if let autoPaused, Date().timeIntervalSince(autoPaused) >= 3600 { tick() }
            return
        }
        gps.desiredAccuracy = kCLLocationAccuracyBest
        gps.distanceFilter = kCLDistanceFilterNone
        guard !denied else { stop("위치 권한 필요"); return }
        guard visible || (background && running) else { stop("기록 대기 중"); return }
        if auth == .notDetermined {
            status = "위치 권한 대기 중"
            if visible { gps.requestWhenInUseAuthorization() }
            return
        }
        gps.allowsBackgroundLocationUpdates = background
        let available = CMPedometer.isStepCountingAvailable() && CMMotionActivityManager.isActivityAvailable()
        let allowed = [CMPedometer.authorizationStatus(), CMMotionActivityManager.authorizationStatus()]
            .allSatisfy { $0 != .denied && $0 != .restricted }
        if running && motionMissing != (!available || !allowed) { stop("센서 다시 연결 중") }
        guard !running else { return }
        if !hasStarted {
            gps.stopUpdatingLocation()
            hasStarted = true
            stepOffset = current?.steps ?? 0
        }
        running = true
        status = "GPS 수신 중"
        motionMissing = !available || !allowed
        gps.startUpdatingLocation()
        guard !motionMissing else { return }
        let token = generation
        activity.startActivityUpdates(to:.main) { [weak self] value in
            Task { @MainActor in
                guard let self, self.generation == token else { return }
                guard let value, value.confidence != .low else { self.observed = nil; return }
                if value.automotive || value.cycling {
                    self.observed = .drive
                    self.engine.block(Int(Date().timeIntervalSince1970))
                    self.pendingCount = 0
                    self.steps = 0
                    self.stepDate = .distantPast
                }
                else if value.stationary { self.observed = .rest }
                else if value.walking { self.observed = .walk }
                else { self.observed = nil }
            }
        }
        meter.startUpdates(from:Date()) { [weak self] data, error in
            Task { @MainActor in
                guard let self, self.generation == token else { return }
                guard let data, error == nil else {
                    self.motionMissing = true
                    self.observed = nil
                    return
                }
                if !self.visible { self.report?.receiveSteps(data.endDate) }
                let total = data.numberOfSteps.intValue
                if total > self.baseline && self.observed != .drive {
                    self.steps += total-self.baseline
                    self.stepDate = data.endDate
                }
                self.baseline = total
                self.stepCount = self.stepOffset + total
            }
        }
    }

    var landmarkFix: Point? {
        guard running, recording, visible, gps.accuracyAuthorization == .fullAccuracy,
              observed != .drive, motion != .drive, let fix = lastFix, fix.speed <= 2.6,
              fix.sourceInformation?.isProducedByAccessory != true else { return nil }
        return latestPin
    }

    @Published private(set) var sites = Landmark.available.map { site -> Landmark in
        #if LANDMARK_OFFSITE_DEMO
        if Landmark.jamsil.contains(where:{ $0.id == site.id }),
           let coords = UserDefaults.standard.array(forKey:"shoot."+site.id) as? [Double],
           coords.count == 2 {
            let point = Point(coords[0],coords[1])
            if site.distance(from:point) <= 300 { return site.at(point) }
        }
        #endif
        return site
    }

    #if LANDMARK_OFFSITE_DEMO
    func calibrate(_ site: Landmark) -> Landmark? {
        guard let fix = landmarkFix, let original = Landmark.jamsil.first(where:{ $0.id == site.id }),
              original.distance(from:fix) <= 300,
              let index = sites.firstIndex(where:{ $0.id == site.id }) else { return nil }
        UserDefaults.standard.set([fix.x,fix.y],forKey:"shoot."+site.id)
        sites[index] = original.at(fix)
        return sites[index]
    }

    @Published var requiresLocation = UserDefaults.standard.object(forKey:"mission.requireLocation") as? Bool ?? true {
        didSet { UserDefaults.standard.set(requiresLocation,forKey:"mission.requireLocation") }
    }

    func resetLandmarks(_ ids: Set<String>) throws -> Bool {
        guard let store, try store.resetClaims(ids) else { return false }
        wallet = store.wallet
        return true
    }
    #else
    let requiresLocation = true
    #endif

    func canVerifyLandmark(_ site: Landmark) -> Bool {
        !requiresLocation || landmarkFix?.cell(10) == site.cell
    }

    func redeem(_ match: LandmarkMatch) throws -> Bool {
        guard let store, canVerifyLandmark(match.site) else { return false }
        let paid = try store.claim(match.site)
        wallet = store.wallet
        return paid
    }

    var latestPin: Point? {
        guard let lastFix, accuracy != nil, lastFix.horizontalAccuracy <= 30,
              abs(lastFix.timestamp.timeIntervalSinceNow) < 10,
              lastFix.sourceInformation?.isSimulatedBySoftware != true else { return nil }
        return Point(lat:lastFix.coordinate.latitude,lng:lastFix.coordinate.longitude)
    }

    private func stop(_ message: String) {
        if running {
            if recording { stepOffset = stepCount }
            running = false
            generation += 1
            gps.stopUpdatingLocation()
            meter.stopUpdates()
            activity.stopActivityUpdates()
        }
        timeout?.cancel()
        engine = UnlockEngine()
        pendingCount = 0
        lastFix = nil
        follow = GPSFollow()
        trail = []
        lastUpdate = nil
        stepCount = recording ? stepOffset : 0
        observed = nil
        steps = 0
        baseline = 0
        stepDate = .distantPast
        motion = .rest
        accuracy = nil
        status = message
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        if waitingLocation { waitingLocation = false; locating = false; failure = "현재 위치를 받지 못했어요." }
        if manager.authorizationStatus == .denied { refresh(); return }
        if running { loseFix() }
    }

    private func loseFix() {
        engine = UnlockEngine()
        pendingCount = 0
        lastFix = nil
        follow = GPSFollow()
        trail = []
        steps = 0
        motion = .rest
        accuracy = nil
        status = gps.accuracyAuthorization == .reducedAccuracy ? "정확한 위치 필요" : "GPS 재수신 중"
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        if !running, let fix = locations.last, CLLocationCoordinate2DIsValid(fix.coordinate), fix.horizontalAccuracy >= 0, abs(fix.timestamp.timeIntervalSinceNow) < 60 {
            if waitingLocation {
                waitingLocation = false
                locating = false
                center = Point(lat:fix.coordinate.latitude,lng:fix.coordinate.longitude)
                if let center { trail = [center] }
            }
            if passiveEnabled && !recording && fix.horizontalAccuracy <= 100 && fix.sourceInformation?.isSimulatedBySoftware != true {
                passivePoint = Point(lat:fix.coordinate.latitude,lng:fix.coordinate.longitude)
                passiveTick += 1
            }
            return
        }
        guard running, let fix = locations.last, abs(fix.timestamp.timeIntervalSinceNow) < 10,
              CLLocationCoordinate2DIsValid(fix.coordinate) else { return }
        guard (0...100).contains(fix.horizontalAccuracy), gps.accuracyAuthorization == .fullAccuracy else { loseFix(); return }
        waitingLocation = false
        locating = false
        let now = fix.timestamp
        let p = Point(lat:fix.coordinate.latitude,lng:fix.coordinate.longitude)
        if let lastFix, now <= lastFix.timestamp { return }
        if follow.update(p,time:now.timeIntervalSince1970,accuracy:fix.horizontalAccuracy,speed:fix.speed) {
            center = follow.camera
            trail = follow.trail
        }
        if !visible { report?.receiveFix(now,delivered:Date()) }
        lastUpdate = now
        let second = Int(now.timeIntervalSince1970)
        let duplicate = lastFix.map { Int($0.timestamp.timeIntervalSince1970) == second } ?? false
        lastFix = fix
        accuracy = Int(fix.horizontalAccuracy.rounded(.up))
        timeout?.cancel()
        timeout = Task { [weak self] in
            try? await Task.sleep(for:.seconds(12))
            if !Task.isCancelled { self?.loseFix() }
        }
        let speed = fix.speed
        let kind = motionMissing ? nil : observed
        if duplicate { return }
        defer { steps = 0 }
        #if targetEnvironment(simulator)
        let simulated = true
        #else
        let simulated = fix.sourceInformation?.isSimulatedBySoftware == true
        #endif
        motion = kind == .drive ? .drive : follow.moving ? .walk : .rest
        if simulated || motionMissing {
            status = simulated ? "모의 위치 · 저장 안 함" : "위치만 표시"
            engine = UnlockEngine()
            pendingCount = 0
            return
        }
        if kind == .drive || speed > 7 {
            engine.block(second)
            pendingCount = 0
        }
        guard fix.horizontalAccuracy <= 40 else { status = "GPS 오차 큼 · 해금 보류"; return }
        guard let store else { return }
        let sample = Sample(time:second,point:p,motion:speed > 7 ? .drive : (kind ?? .rest),speed:speed,
                            accuracy:fix.horizontalAccuracy,steps:steps)
        engine.ingest(sample,saved:store.ids)
        let driving = engine.vehicle || kind == .drive || speed > 7
        let stationary = !driving && (engine.still || (kind == .rest && !follow.moving))
        stillSince = stationary ? (stillSince ?? now) : nil
        driveSince = driving ? (driveSince ?? now) : nil
        if !driving { prompted = false }
        motion = driving ? .drive : engine.walking ? .walk : .rest
        status = driving ? "차량·자전거 · 해금 차단" : engine.walking ? "도보 기록 중" :
            stationary ? "정지" : "걸음 확인 중"
        do {
            try store.recordPasses(engine.takePasses())
            if !driving, let batch = engine.confirmed {
                if try store.record(batch) { sessions = store.sessions }
            }
            settle()
        } catch { failure = error.localizedDescription }
    }
}

struct WalkFigure: View {
    let value: String
    let caption: String
    var body: some View {
        VStack(alignment:.leading,spacing:1) {
            Text(value).font(.walkNumber(39)).lineLimit(1).minimumScaleFactor(0.46)
            Text(caption).font(.caption.weight(.medium)).foregroundStyle(Color.muted)
        }.frame(maxWidth:.infinity,alignment:.leading).accessibilityElement(children:.combine)
    }
}

private struct FinishControl: View {
    let paused: Bool
    let toggle: () -> Void
    @State private var began: Date?
    @State private var hold: Task<Void,Never>?
    let action: () -> Void
    @State private var pressing = false
    @State private var hint = false
    var body: some View {
        VStack(spacing:7) {
            ZStack {
                Circle().fill(Color.lime.opacity(0.14))
                Circle().trim(from:0,to:pressing ? 1 : 0)
                    .stroke(Color.lime,lineWidth:4).rotationEffect(.degrees(-90))
                    .animation(.linear(duration:pressing ? 1 : 0.15),value:pressing)
                Circle().fill(Color.lime).padding(6)
                Image(systemName:paused ? "play.fill" : "pause.fill").font(.title3).foregroundStyle(.white)
            }.frame(width:80,height:80).contentShape(Circle())
                .gesture(DragGesture(minimumDistance:0).onChanged { value in
                    guard began == nil else {
                        if hypot(value.translation.width,value.translation.height) > 25 {
                            hold?.cancel(); pressing = false
                        }
                        return
                    }
                    began = value.time
                    pressing = true
                    hold = Task { @MainActor in
                        do { try await Task.sleep(for:.seconds(1)) } catch { return }
                        if pressing { pressing = false; action() }
                    }
                }.onEnded { value in
                    hold?.cancel()
                    defer { began = nil; pressing = false }
                    guard let began, pressing else { return }
                    let elapsed = value.time.timeIntervalSince(began)
                    if elapsed >= 1 { action() }
                    else if elapsed <= 0.2 { hint = false; toggle() }
                    else { hint = true }
                }).onDisappear { hold?.cancel() }
            Text(hint ? "1초간 누르세요" : (paused ? "재개 · 길게 종료" : "일시정지 · 길게 종료"))
                .font(.caption.weight(.medium)).foregroundStyle(hint ? Color.amber : Color.muted)
                .lineLimit(1).minimumScaleFactor(0.8)
        }.accessibilityElement(children:.ignore).accessibilityLabel(paused ? "다시 시작" : "일시정지")
            .accessibilityAddTraits(.isButton).accessibilityAction { toggle() }.accessibilityAction(named:"탐험 끝내기") { action() }
    }
}

struct Home: View {
    @StateObject private var discovery = Discovery()
    @StateObject private var account = TeamAccount()
    @AppStorage("passive.discovery") private var passive = false
    @State private var collapsed = false
    @State private var teamDemo = false
    private var markers:[Spot] {
        guard previewName == nil else { return [] }
        return passive ? discovery.spots : []
    }
    private func showSpot(_ spot:Spot) { discovery.selected = spot }

    @Environment(\.scenePhase) private var phase
    @StateObject private var tracker = Tracker()
    @AppStorage("gps.enabled") private var enabled = false
    @AppStorage("gps.background") private var background = false
    @AppStorage("gps.intro") private var informed = false
    @StateObject private var regions = RegionModel()
    @State private var showRegions = false
    @State private var showShop = false
    @State private var showLandmark = false
    @State private var reward = 0
    @State private var rewardTimer: Task<Void,Never>?
    @State private var history = false
    @State private var diagnostics = false
    @State private var wide = false
    @State private var cameraRequest = 0
    @State private var shopTrails = false
    @AppStorage("display.game") private var game = false
    @State private var showSettings = false
    @State private var afterSettings: (() -> Void)?
    private var activeWalker: Walker? { game ? tracker.wallet.equipped : nil }
    private var trailStyle: TrailStyle { game ? tracker.wallet.trail : .lime }
    private func leaveSettings(_ action: @escaping () -> Void) {
        afterSettings = action
        showSettings = false
    }
    @AppStorage("map.fogVisible") private var fogVisible = true
    private var displayedFog: Fog? { fogVisible ? tracker.fog : nil }

    #if canImport(MapboxMaps)
    @AppStorage("mapbox.realisticMist") private var realisticMist = true
    @AppStorage("mapbox.enabled") private var preferMapbox = !NaverConfig.ready
    @AppStorage("mapbox.publicToken") private var savedToken = ""
    @State private var jamsil = false
    @State private var mapboxSetup = false
    @State private var preview: PreviewPlace?
    @AppStorage("mapbox.light") private var lighting = MapLighting.automatic
    @AppStorage("mapbox.trees") private var trees = true
    @AppStorage("mapbox.facades") private var facades = true
    @AppStorage("mapbox.landmarks") private var landmarks = true
    @AppStorage("mapbox.labels") private var labels = true
    @State private var flatView = false
    @AppStorage("mapbox.raised") private var raised = false
    @State private var styleFailed = false
    private var token: String { savedToken.isEmpty ? MapboxAccess.configured : savedToken }
    private var usingMapbox: Bool { preferMapbox && MapboxAccess.valid(token) }
    #else
    private var usingMapbox: Bool { false }
    #endif
    private var teamToken:String? {
        #if canImport(MapboxMaps)
        if usingMapbox { return token }
        #endif
        return nil
    }
    private var previewName: String? {
        #if canImport(MapboxMaps)
        return usingMapbox ? preview?.rawValue : nil
        #else
        return nil
        #endif
    }
    private var mapName: String { usingMapbox ? "Mapbox 3D" : (NaverConfig.ready ? "네이버 지도" : "개발용 격자") }

    private func recenter() {
        if !enabled || tracker.paused { tracker.locateOnce() }
        resumeFollow()
    }

    private func resumeFollow() {
        #if canImport(MapboxMaps)
        preview = nil
        #endif
        cameraRequest += 1
    }
    #if canImport(NMapsMap)
    @AppStorage("naver.look") private var look = MapLook.standard
    @AppStorage("naver.styleID") private var styleID = ""
    @AppStorage("naver.height") private var buildingHeight = 1.0
    @AppStorage("naver.tilt") private var cameraTilt = 0.0
    @State private var editingMap = false
    @State private var styleStatus = ""
    @State private var styleAttempt = 0
    #endif

    private func sync() {
        if phase != .inactive {
            tracker.regions = regions
            tracker.passiveEnabled = passive && informed
            tracker.configure(active:phase == .active,enabled:enabled && informed,locked:background)
        }
    }
    @StateObject private var journal = PinJournal()
    @State private var pin: JournalPin?
    @State private var summary: WalkSession?

    private var settings: some View {
        NavigationStack {
            List {
                Section("계정") {
                    NavigationLink(account.loginID ?? "로그인 · 회원가입") {
                        AccountPanel(account:account,tracker:tracker,journal:journal,regions:regions,recording:enabled)
                    }
                }
                Section {
                    Toggle("평소 동네 발견",isOn:$passive)
                    if passive && background {
                        Button("백그라운드 위치 권한 요청") { tracker.askBackground() }
                    }
                    Button("성수동 도보·버스·추천 장소 시연") { leaveSettings { teamDemo = true } }.disabled(enabled)
                    Button("탐험 요약·발견 알림 허용 요청") { TeamNotice.enable() }
                } footer: {
                    Text("탐험을 꺼도 위치와 걸음을 확인해요. 새 동네에서 5분 머물면 발견을 기기에 저장해요. 해금·골드는 탐험 중에만 적용돼요. 백그라운드 발견에는 항상 위치 권한과 잠금 중 기록이 필요해요.")
                }
                Section("탐험") {
                    if enabled {
                        Button("다이어리",systemImage:"book.closed") { leaveSettings { history = true } }
                        Button("지역 정복률",systemImage:"hexagon") { leaveSettings { showRegions = true } }
                    }
                    Toggle("화면 잠금·앱 전환 중 기록",isOn:$background)
                    Button("위치 및 동작 권한",systemImage:"location",action:openSettings)
                    Button("기록 진단",systemImage:"waveform.path.ecg") { leaveSettings { diagnostics = true } }
                    if let updated = tracker.lastUpdate, let accuracy = tracker.accuracy {
                        Text("GPS ±\(accuracy)m · \(updated.formatted(date:.omitted,time:.standard)) · \(tracker.stepCount)걸음")
                            .font(.caption).foregroundStyle(Color.muted)
                    }
                }
                Section {
                    Toggle("게임 모드",isOn:$game)
                    if game {
                        Button("캐릭터 상점 · \(tracker.wallet.balance) G",systemImage:"bag") {
                            leaveSettings { shopTrails = false; showShop = true }
                        }
                        Button("이동 경로선 · " + trailStyle.title,systemImage:"point.topleft.down.to.point.bottomright.curvepath") {
                            leaveSettings { shopTrails = true; showShop = true }
                        }
                        Button("랜드마크 인증",systemImage:"camera") { leaveSettings { showLandmark = true } }
                    }
                } footer: {
                    Text("캐릭터와 경로 효과, 상점, 랜드마크를 표시해요. 꺼도 골드가 쌓이고 구매 내역과 장착 상태가 유지돼요.")
                }
                Section("지도 · " + mapName) { mapSettings }
                #if canImport(MapboxMaps)
                Section {
                    Button("잠실 롯데월드타워 걷기 테스트",systemImage:"figure.walk") {
                        leaveSettings {
                            if MapboxAccess.valid(token) { jamsil = true } else { mapboxSetup = true }
                        }
                    }
                }
                #endif
            }.scrollContentBackground(.hidden).background(Color.ink)
            .navigationTitle("설정")
            .toolbar { Button("완료") { showSettings = false } }
        }.preferredColorScheme(.light).tint(Color.lime)
    }

    @ViewBuilder private var mapSettings: some View {
            Toggle("안개 표시",isOn:$fogVisible).disabled(previewName != nil)
            Button(wide ? "가까이 보기" : "넓게 보기",systemImage:"scope") { wide.toggle(); resumeFollow() }
            #if canImport(MapboxMaps)
            Button(usingMapbox ? (NaverConfig.ready ? "네이버 지도 보기" : "개발용 격자 보기") : "Mapbox 3D 보기",systemImage:"map") {
                if !usingMapbox && !MapboxAccess.valid(token) { leaveSettings { mapboxSetup = true } }
                else {
                    preferMapbox.toggle()
                    styleFailed = false
                    resumeFollow()
                }
            }
            if usingMapbox {
                if fogVisible && previewName == nil {
                    MistPicker(realistic:$realisticMist)
                    if realisticMist {
                        Text("저전력 모드나 동작 줄이기를 켜면 안개가 멈춰요.")
                            .font(.caption).foregroundStyle(Color.muted)
                    }
                }
                Menu("3D 미리보기",systemImage:"globe.asia.australia") {
                    ForEach(PreviewPlace.allCases,id: \.self) { place in
                        Button(place.rawValue) {
                            wide = false
                            flatView = false
                            preview = place
                            showSettings = false
                            cameraRequest += 1
                        }
                    }
                    if preview != nil { Button("내 위치로 돌아가기") { resumeFollow() } }
                }
                Menu("지도 조명",systemImage:"sun.horizon") {
                    Picker("조명",selection:$lighting) {
                        ForEach(MapLighting.allCases,id: \.self) { light in
                            Text(light.rawValue).tag(light)
                        }
                    }.pickerStyle(.inline)
                }
                Menu("3D 세부 설정",systemImage:"building.2") {
                    Toggle("3D 나무",isOn:$trees)
                    Toggle("건물 외벽",isOn:$facades)
                    Toggle("3D 랜드마크",isOn:$landmarks)
                    Toggle("장소 아이콘과 이름",isOn:$labels)
                    Toggle("건물 높이 강조 (연출용)",isOn:$raised)
                }
                Button(flatView ? "입체 보기" : "위에서 보기",systemImage:"building.2") { flatView.toggle() }
            }
            Button("Mapbox 연결",systemImage:"key") { leaveSettings { mapboxSetup = true } }
            #endif
            #if canImport(NMapsMap)
            if !usingMapbox && NaverConfig.ready {
                Button("3D 지도 설정",systemImage:"building.2") { leaveSettings { editingMap = true } }
            }
            #endif
    }

    private var surface: some View {
        let focus = tracker.center ?? tracker.fog.cells.first?.first ?? Point(0,0)
        return ZStack {
            #if canImport(MapboxMaps)
            if usingMapbox {
                TimelineView(.everyMinute) { tick in
                    let hour = Calendar.autoupdatingCurrent.component(.hour,from:tick.date)
                    let details = MapDetails(light:lighting.resolved(hour:hour),trees:trees,
                                             facades:facades,landmarks:landmarks,labels:labels)
                    MapboxSurface(spots:markers,choose:showSpot,dropped:dropPin,walker:activeWalker,trailStyle:trailStyle,realisticMist:realisticMist,missions:game ? tracker.sites.filter { !tracker.wallet.claimed.contains($0.id) } : [],token:token,center:focus,fog:displayedFog,wide:wide,
                                  trail:tracker.trail,walking:tracker.motion == .walk,request:cameraRequest,
                                  place:preview,details:details,flat:flatView,raised:raised,failed:$styleFailed)
                }
                    .id(token.hashValue)
                    .overlay(alignment:.bottomLeading) {
                        if preview != nil {
                            Button("미리보기 종료") { resumeFollow() }
                                .font(.subheadline.bold()).padding(12).background(Color.ink,in:Capsule())
                                .padding(.leading,12).padding(.bottom,54)
                        }
                    }
            } else { primaryMap(focus) }
            #else
            primaryMap(focus)
            #endif
        }.clipped().overlay(alignment:.bottomLeading) {
            if game && previewName == nil {
                VStack(alignment:.leading,spacing:8) {
                    Button { showLandmark = true } label: {
                        Label("랜드마크",systemImage:tracker.sites.allSatisfy({ tracker.wallet.claimed.contains($0.id) })
                              ? "checkmark.seal.fill" : "camera.fill")
                            .font(.subheadline.bold()).foregroundStyle(Color.lime)
                            .padding(.horizontal,15).frame(minHeight:44)
                            .background(Color.ink,in:Capsule())
                    }.buttonStyle(.plain)
                    Button { shopTrails = false; showShop = true } label: {
                        HStack(spacing:7) {
                            Image(systemName:"bag.fill")
                            Text("\(tracker.wallet.balance) G").monospacedDigit()
                                .contentTransition(.numericText())
                            if reward > 0 { Text("+\(reward)").foregroundStyle(Color.lime) }
                        }
                        .font(.subheadline.bold()).foregroundStyle(Color.amber)
                        .padding(.horizontal,15).frame(minHeight:44)
                        .background(Color.ink,in:Capsule())
                        .overlay(Capsule().stroke(Color.paper.opacity(0.15)))
                    }.buttonStyle(.plain)
                    .accessibilityLabel("상점, 보유 골드 \(tracker.wallet.balance)")
                }
                .padding(.leading,16).padding(.bottom,54)
            }
        }.overlay(alignment:.bottomTrailing) {
            if !enabled {
                Button(action:recenter) {
                    Image(systemName:"location.fill").frame(width:48,height:48)
                        .foregroundStyle(Color.paper).background(Color.ink,in:Circle())
                        .overlay(Circle().stroke(Color.paper.opacity(0.10)))
                }
                .accessibilityLabel(tracker.accuracy == nil ? "기준 위치" : "내 위치")
                .accessibilityHint("지도 자동 추적을 다시 시작합니다")
                .padding(.trailing,16).padding(.bottom,54)
            }
        }.overlay(alignment:.topTrailing) {
            if enabled {
                Button { showSettings = true } label: {
                    Image(systemName:"gearshape").frame(width:48,height:48).background(Color.panel,in:Circle())
                }.buttonStyle(.plain).accessibilityLabel("설정").shadow(color:.black.opacity(0.1),radius:8,y:3)
                    .padding(.trailing,16).padding(.top,74)
            }
        }
    }

    @ViewBuilder private func primaryMap(_ focus:Point) -> some View {
            #if canImport(NMapsMap)
            if NaverConfig.ready {
                NaverMap(spots:markers,choose:showSpot,dropped:dropPin,walker:activeWalker,trailStyle:trailStyle,center:focus,fog:displayedFog,wide:wide,trail:tracker.trail,walking:tracker.motion == .walk,request:cameraRequest,
                         appearance:MapAppearance(look:look,styleID:styleID,height:buildingHeight,tilt:cameraTilt,attempt:styleAttempt),
                         status:$styleStatus)
            } else { localGrid(focus) }
            #else
            localGrid(focus)
            #endif
    }

    private var regionHeader: some View {
        Button { showRegions = true } label: {
            RegionBar(model:regions,count:tracker.fog.cells.count,hasFix:tracker.accuracy != nil)
                .padding(.leading,20).padding(.top,16).padding(.bottom,24).padding(.trailing,42)
                .background(RadialGradient(colors:[Color.ink,Color.ink.opacity(0.90),.clear],
                    center:.init(x:0.3,y:0.36),startRadius:12,endRadius:155))
        }.buttonStyle(.plain)
    }

    private func dropPin(_ p:Point) {
        guard previewName == nil, abs(p.lat) <= 85, abs(p.lng) <= 180 else { return }
        pin = JournalPin(lat:p.lat,lng:p.lng,name:regions.district(p)?.title ?? "지도 핀",method:"LONG_PRESS")
    }

    private func addPin() {
        guard let fix = tracker.latestPin else {
            tracker.failure = "현재 위치와 GPS 정확도를 확인한 뒤 다시 시도해 주세요."
            return
        }
        pin = JournalPin(lat:fix.lat,lng:fix.lng,name:regions.here?.title ?? "내 위치")
    }

    private var todayCount: Int {
        tracker.sessions.reduce(0) {
            $0 + (Calendar.current.isDateInToday($1.startDate) ? $1.newCells : 0)
        }
    }

    private func tab(_ title: String,_ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action:action) {
            VStack(spacing:5) {
                Image(systemName:symbol).font(.system(size:20,weight:.medium))
                Text(title).font(.caption.weight(.medium))
            }.frame(maxWidth:.infinity,minHeight:50).contentShape(Rectangle())
        }.buttonStyle(.plain).foregroundStyle(Color.paper)
    }

    private var readyPanel: some View {
        VStack(alignment:.leading,spacing:8) {
            Text("탐험을 시작할까요?").font(.system(size:24,weight:.bold))
            Text(tracker.locating ? "현재 위치 확인 중…" : "탐험을 시작하면 걸음과 위치를 확인해요.")
                .font(.subheadline).foregroundStyle(Color.muted)
            Button("탐험 시작") { resumeFollow(); enabled = true }
                .buttonStyle(WalkButton()).padding(.top,10)
            Divider().padding(.top,6)
            HStack(spacing:0) {
                tab("다이어리","book.closed") { history = true }
                tab("지역 정복률","hexagon") { showRegions = true }
                tab("설정","gearshape") { showSettings = true }
            }
        }
    }

    private func backUpIfNeeded() {
        guard let store = tracker.store else { return }
        account.schedule(store,journal,regions)
    }

    private func finishWalk() {
        guard enabled else { return }
        collapsed = false
        summary = tracker.current
        enabled = false
    }

    private var displaySteps: Int {
        max(tracker.current?.steps ?? 0,tracker.stepCount)
    }

    private var exploringPanel: some View {
        let current = tracker.current
        let signal = tracker.motion == .drive ? Color.blue :
            tracker.status == "도보 기록 중" ? Color.lime : Color.amber
        return VStack(spacing:10) {
            Button {
                withAnimation(.easeInOut(duration:0.22)) { collapsed.toggle() }
            } label: {
                HStack {
                    Text(collapsed ? "\(current?.distanceText ?? "0 m") · \(displaySteps)걸음" : "탐험 중")
                    Spacer()
                    if tracker.pendingCount > 0 { Text("해금 대기 \(tracker.pendingCount)칸") }
                    Image(systemName:collapsed ? "chevron.up" : "chevron.down")
                }.font(.caption.bold()).foregroundStyle(Color.muted).contentShape(Rectangle())
            }.buttonStyle(.plain)
            if !collapsed {
            HStack(spacing:8) {
                Circle().fill(signal).frame(width:8,height:8)
                    .padding(4).background(signal.opacity(0.15),in:Circle())
                Text(tracker.motion == .drive ? "차량 이동 · 잠금" : tracker.status)
                    .font(.subheadline.bold()).foregroundStyle(tracker.motion == .drive ? Color.paper : signal)
                    .lineLimit(2).minimumScaleFactor(0.8)
                Spacer(minLength:4)
                Text("오늘 새 칸 +\(todayCount)").font(.footnote.bold()).fixedSize()
            }
            if tracker.denied || tracker.status == "정확한 위치 필요" || tracker.motionMissing {
                Button("위치 및 동작 권한 확인하기",action:openSettings).font(.footnote.bold()).foregroundStyle(Color.amber)
            }
            HStack(spacing:8) {
                WalkFigure(value:current?.durationText ?? "00:00",caption:"시간")
                WalkFigure(value:String(format:"%.2f",(current?.meters ?? 0)/1000),caption:"km")
                WalkFigure(value:displaySteps.formatted(),caption:"걸음")
            }
            }
            HStack(alignment:.bottom,spacing:0) {
                roundAction("핀 남기기","mappin",action:addPin).disabled(previewName != nil)
                FinishControl(paused:tracker.paused,toggle:{ tracker.togglePause() },action:finishWalk).frame(maxWidth:.infinity)
                roundAction("내 위치","scope",action:recenter)
            }
            if !collapsed {
                Divider()
                HStack {
                    tab("다이어리","book.closed") { history = true }
                    tab("지역 정복률","hexagon") { showRegions = true }
                    tab("설정","gearshape") { showSettings = true }
                }
            }
        }
    }

    private func roundAction(_ label: String,_ icon: String,action:@escaping () -> Void) -> some View {
        Button(action:action) {
            VStack(spacing:12) {
                Image(systemName:icon).font(.system(size:21,weight:.semibold))
                    .frame(width:56,height:56).background(Color.raised,in:Circle())
                Text(label).font(.caption.weight(.medium)).foregroundStyle(Color.muted)
            }.frame(maxWidth:.infinity)
        }.buttonStyle(.plain)
    }

    private var controlPanel: some View {
        Group {
            if enabled { exploringPanel } else { readyPanel }
        }
        .padding(.horizontal,22).padding(.top,22).padding(.bottom,10)
        .frame(maxWidth:.infinity)
        .background(Color.panel,in:UnevenRoundedRectangle(topLeadingRadius:24,topTrailingRadius:24))
        .background(alignment:.bottom) { Color.panel.frame(height:10).ignoresSafeArea(edges:.bottom) }
        .overlay(alignment:.top) {
            if enabled { Capsule().fill(Color.edge).frame(width:36,height:4).padding(.top,9) }
        }
        .shadow(color:.black.opacity(0.06),radius:12,y:-4)
    }

    private var mainScreen: some View {
        VStack(spacing:0) {
            surface.overlay(alignment:.topLeading) {
                if let previewName {
                    Text("\(previewName) · 지도 미리보기").font(.subheadline.bold())
                        .padding(12).background(Color.ink,in:Capsule()).padding(.top,8)
                } else { regionHeader }
            }
            if let message = regions.banner {
                Label(message,systemImage:"rosette").foregroundStyle(Color.lime).font(.headline)
                    .padding(8).task(id:message) {
                        do { try await Task.sleep(for:.seconds(4)) } catch { return }
                        regions.banner = nil
                    }
            }
            controlPanel
        }
        .preferredColorScheme(.light).tint(Color.lime)
        .foregroundStyle(Color.paper).background(Color.panel.ignoresSafeArea())
    }

    private var presentations: some View {
        mainScreen.fullScreenCover(isPresented:$showSettings,onDismiss:{
            let next = afterSettings
            afterSettings = nil
            next?()
        }) { settings }
        #if canImport(NMapsMap)
        .sheet(isPresented:$editingMap) {
            MapAppearancePanel(look:$look,styleID:$styleID,height:$buildingHeight,tilt:$cameraTilt,attempt:$styleAttempt,message:styleStatus)
        }
        #endif
        #if canImport(MapboxMaps)
        .fullScreenCover(isPresented:$jamsil,onDismiss:{ resumeFollow() }) {
            JamsilPreview(walker:activeWalker,trailStyle:trailStyle,token:token)
        }
        .sheet(isPresented:$mapboxSetup) {
            MapboxSetup(saved:$savedToken,selected:$preferMapbox)
        }
        .alert("Mapbox 지도를 불러오지 못했어요",isPresented:$styleFailed) {
            Button("연결 설정") { mapboxSetup = true }
            Button(NaverConfig.ready ? "네이버 지도 보기" : "개발용 격자 보기") {
                preferMapbox = false
                resumeFollow()
            }
        } message: { Text("공개 토큰과 네트워크 연결을 확인하세요.") }
        #endif
        .fullScreenCover(isPresented:$teamDemo) {
            TeamDemo(walker:activeWalker,trailStyle:trailStyle,boxToken:teamToken)
        }
        .sheet(isPresented:$diagnostics) {
            RecordingDiagnostics(tracker:tracker, background:background, mapName:mapName)
        }
        .sheet(item:$pin) { draft in
            PinEditor(pin:draft,journal:journal)
        }
        .sheet(item:$summary) { s in
            if let db = tracker.store {
                NavigationStack {
                    SessionDetail(session:s,store:db,regions:regions,journal:journal)
                        .toolbar { Button("완료") { summary = nil } }
                }.tint(Color.lime).preferredColorScheme(.light)
            }
        }
    }

    var body: some View {
        presentations.onChange(of:phase,initial:true) {
            sync()
            if phase == .active, !enabled, let store = tracker.store {
                account.schedule(store,journal,regions,retry:true)
            }
        }
        .onChange(of:enabled) {
            discovery.reset()
            sync()
            if !enabled { backUpIfNeeded() }
        }
        .onChange(of:passive) {
            discovery.reset()
            sync()
            if passive {
                TeamNotice.enable()
                tracker.locateOnce()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for:WalkNotifications.action)) { notification in
            guard enabled, let action = notification.object as? String else { return }
            if action == "finish" { finishWalk() }
            else if (action == "pause" && !tracker.paused) || (action == "resume" && tracker.paused) {
                tracker.togglePause()
            }
        }
        .onChange(of:tracker.automaticEnd) { finishWalk() }
        .onChange(of:tracker.passiveWalking) { if !tracker.passiveWalking { discovery.stopWalking() } }
        .onChange(of:tracker.passiveTick) {
            if let p = tracker.passivePoint, passive && !enabled {
                discovery.observe(p,model:regions,visited:tracker.fog.unlocked,walking:tracker.passiveWalking)
            }
        }
        .alert("차량 이동이 25분 이어졌어요",isPresented:$tracker.vehiclePrompt) {
            Button("탐험 종료",action:finishWalk)
            Button("계속하기",role:.cancel) {}
        }
        .sheet(item:$discovery.selected) { spot in
            PlaceSheet(spot:spot,save:{
                discovery.selected = nil
                Task { @MainActor in
                    try? await Task.sleep(for:.milliseconds(400))
                    pin = JournalPin(lat:spot.lat,lng:spot.lng,name:spot.title,method:"SYMBOL")
                }
            },start:{ discovery.selected = nil; enabled = true; resumeFollow() })
        }
        .onChange(of:background) { if background { TeamNotice.enable() }; sync() }
        .onChange(of:informed) { sync() }
        .task {
            if !enabled && informed && [CLAuthorizationStatus.authorizedWhenInUse,.authorizedAlways].contains(CLLocationManager().authorizationStatus) { tracker.locateOnce() }
            await regions.load()
            regions.locate(tracker.trail.last)
            regions.update(tracker.store?.ids ?? [])
        }
        .onChange(of:tracker.locating) {
            if !tracker.locating && !enabled && tracker.center != nil { cameraRequest += 1 }
        }
        .onChange(of:tracker.trail.last) { regions.locate(tracker.trail.last) }
        .onChange(of:tracker.fog.cells.count) { regions.update(tracker.store?.ids ?? []) }
        .onChange(of:tracker.earnedWhileActive) { old, new in
            guard game, new > old, phase == .active else { return }
            rewardTimer?.cancel()
            withAnimation { reward += new - old }
            rewardTimer = Task { @MainActor in
                do { try await Task.sleep(for:.seconds(2)) } catch { return }
                withAnimation { reward = 0 }
            }
        }
        .sheet(isPresented:$showLandmark) { LandmarkList(tracker:tracker) }
        .sheet(isPresented:$showShop) { WalkerShop(tracker:tracker,showTrails:$shopTrails) }
        .sheet(isPresented:$showRegions) { RegionSheet(model:regions) }
        .sheet(isPresented:$history) { SessionHistory(tracker:tracker,journal:journal,regions:regions) }
        .fullScreenCover(isPresented:Binding(get:{ !informed },set:{ _ in })) {
            ScrollView {
                VStack(spacing:24) {
                    Text("FogWalk").font(.title3.weight(.semibold)).foregroundStyle(Color.paper)
                    ZStack {
                        ForEach(0..<6,id:\.self) { i in
                            Image(systemName:"hexagon.fill").resizable().frame(width:84,height:76)
                                .foregroundStyle(Color.raised)
                                .offset(x:90*cos(Double(i)*Double.pi/3),y:90*sin(Double(i)*Double.pi/3))
                        }
                        Image(systemName:"figure.walk").font(.system(size:56,weight:.semibold)).foregroundStyle(Color.lime)
                    }.frame(height:264)
                    Text("걸은 만큼\n지도가 열려요.").font(.largeTitle.weight(.semibold))
                    Text("위치와 걸음으로 도보를 확인해요.\n경로·열린 칸·차량 통과 구역을 기기에 저장해요.")
                        .foregroundStyle(Color.muted)
                    Button("권한 확인하고 시작하기") { enabled = true; informed = true }.buttonStyle(WalkButton())
                    Button("기록 없이 지도 보기") { enabled = false; informed = true }.foregroundStyle(Color.lime)
                }.multilineTextAlignment(.center).padding(24)
            }.background(Color.ink.ignoresSafeArea()).preferredColorScheme(.light).interactiveDismissDisabled()
        }
        .alert("탐험 기록 안내",isPresented:Binding(get:{tracker.failure != nil},set:{if !$0 {tracker.failure = nil}})) {
            Button("확인",role:.cancel) {}
        } message: { Text(tracker.failure ?? "") }
    }

    private func localGrid(_ p: Point) -> some View {
        LocalGrid(walker:activeWalker,trailStyle:trailStyle,center:p,fog:displayedFog,wide:wide,trail:tracker.trail,walking:tracker.motion == .walk)
            .overlay(alignment:.bottomLeading) {
                Text("개발용 격자 · 네이버 지도 미연결")
                    .font(.caption).padding(8).background(Color.ink,in:Capsule()).padding(12).allowsHitTesting(false)
            }
    }
    private func openSettings() {
        if let url = URL(string:UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
    }
}

private struct RecordingDiagnostics: View {
    @ObservedObject var tracker: Tracker
    let background: Bool
    let mapName: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("현재 수신 상태") {
                    LabeledContent("지도", value:mapName)
                    LabeledContent("기록 상태", value:tracker.status)
                    LabeledContent("GPS 오차", value:tracker.accuracy.map { "±\($0) m" } ?? "수신 대기")
                    LabeledContent("마지막 위치 수신", value:tracker.lastUpdate?.formatted(date:.omitted,time:.standard) ?? "없음")
                    LabeledContent("센서 시작 후 걸음", value:tracker.motionMissing ? "사용 불가" : "\(tracker.stepCount)걸음")
                    LabeledContent("현재 H3 칸 (10)", value:tracker.currentCell ?? "위치 대기")
                        .font(.footnote.monospaced())
                    LabeledContent("누적 해금", value:tracker.store.map { "\($0.ids.count)칸" } ?? "불러오는 중")
                }
                Section("최근 백그라운드 기록") {
                    LabeledContent("잠금·앱 전환 중 기록", value:background ? "켜짐" : "꺼짐")
                    if let report = tracker.report {
                        LabeledContent("시작", value:report.start.formatted(date:.abbreviated,time:.standard))
                        LabeledContent("지속 시간", value:"\(report.duration(at:Date()))초")
                        LabeledContent("유효 GPS 수신", value:"\(report.fixes)회")
                        LabeledContent("최장 GPS 공백", value:"\(report.gap(at:Date()))초")
                        LabeledContent("걸음 센서 갱신", value:"\(report.stepUpdates)회")
                        LabeledContent("새로 열린 칸", value:"\(report.newCells)칸")
                        Text("걸음 센서 갱신은 데이터를 받은 횟수예요. 이미 열린 길을 걸으면 새 칸은 0일 수 있어요.").font(.footnote)
                    } else {
                        Text("설정에서 잠금 중 기록을 켜고 GPS 수신을 확인하세요. 화면을 잠그고 걸은 뒤 돌아오면 결과가 표시돼요.")
                    }
                    Text("앱 전환도 포함해 마지막 한 구간만 표시해요. 앱을 종료하면 진단 수치는 지워져요.").font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("기록 진단")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("완료") { dismiss() } }
        }.preferredColorScheme(.light)
    }
}

private struct WalkerShop: View {
    @ObservedObject var tracker: Tracker
    @Environment(\.dismiss) private var dismiss
    @Binding var showTrails: Bool
    @State private var pending: ShopItem?
    @State private var saveFailed = false

    private var wallet: WalkWallet { tracker.wallet }

    private func equip(_ item: ShopItem, purchase: Bool) {
        do { try tracker.equip(item,purchasing:purchase) }
        catch { saveFailed = true }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment:.leading,spacing:14) {
                    HStack {
                        Label("보유 골드",systemImage:"circle.hexagongrid.fill")
                            .font(.subheadline.bold())
                        Spacer()
                        Text("\(wallet.balance) G").font(.title.bold().monospacedDigit())
                    }.foregroundStyle(Color.amber)
                    Text("처음 걸어서 연 칸마다 \(WalkWallet.perCell)골드를 받아요.")
                        .font(.subheadline).foregroundStyle(Color.muted)
                    Picker("상점 분류",selection:$showTrails) {
                        Text("캐릭터").tag(false)
                        Text("이동 경로선").tag(true)
                    }.pickerStyle(.segmented)
                    if showTrails {
                        ForEach(TrailStyle.allCases,id:\.self) { row(.trail($0)) }
                    } else {
                        ForEach(Walker.allCases) { row(.walker($0)) }
                    }
                }.padding(18)
            }
            .background(Color.panel.ignoresSafeArea())
            .foregroundStyle(Color.paper)
            .navigationTitle("상점")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("완료") { dismiss() } }
            .alert(showTrails ? "이동 경로선 구매" : "캐릭터 구매",isPresented:Binding(get:{ pending != nil },set:{ if !$0 { pending = nil } }),
                   presenting:pending) { item in
                Button("구매하고 장착") { equip(item,purchase:true) }
                Button("취소",role:.cancel) {}
            } message: { item in
                Text("\(item.title) · \(item.price)골드\n구매 후 \(wallet.balance - item.price)골드가 남아요.")
            }
            .alert("저장하지 못했어요",isPresented:$saveFailed) {
                Button("확인",role:.cancel) {}
            } message: { Text("골드는 차감되지 않았어요. 잠시 후 다시 시도해 주세요.") }
        }.preferredColorScheme(.light).tint(Color.lime)
    }

    private func row(_ item: ShopItem) -> some View {
        let owned = wallet.owns(item)
        let selected = wallet.wearing(item)
        let shortfall = max(0,item.price - wallet.balance)
        return HStack(spacing:10) {
            Group {
                switch item {
                case .walker(let walker): WalkerPreview(walker:walker)
                case .trail(let style): TrailSample(style:style)
                }
            }.frame(width:82,height:82).accessibilityHidden(true)
            VStack(alignment:.leading,spacing:6) {
                Text(item.title).font(.headline)
                if owned {
                    Text(item.price == 0 ? "기본 제공" : "보유 중").foregroundStyle(Color.muted)
                } else {
                    Text("\(item.price) G").bold().foregroundStyle(Color.amber)
                    if shortfall > 0 {
                        Text("\(shortfall / WalkWallet.perCell)칸 더 열면 구매 가능")
                            .foregroundStyle(Color.muted).fixedSize(horizontal:false,vertical:true)
                    }
                }
            }.font(.caption)
            Spacer(minLength:0)
            if selected {
                Label("장착 중",systemImage:"checkmark.circle.fill").foregroundStyle(Color.lime)
            } else {
                Button(owned ? "장착" : "구매") {
                    if owned { equip(item,purchase:false) } else { pending = item }
                }
                .buttonStyle(.borderedProminent).tint(Color.lime).foregroundStyle(Color.white)
                .controlSize(.large)
                .disabled(tracker.store == nil || (!owned && shortfall > 0))
                .accessibilityLabel(item.title + (owned ? " 장착" : " 구매"))
            }
        }
        .font(.subheadline.bold()).padding(12)
        .background(Color.ink,in:RoundedRectangle(cornerRadius:22))
        .overlay(RoundedRectangle(cornerRadius:22).stroke(selected ? Color.lime : Color.edge))
    }
}

private struct TrailSample: View {
    let style: TrailStyle
    private var tint: Color {
        switch style {
        case .lime: Color.lime
        case .hearts: Color(red:1,green:0.22,blue:0.57)
        case .bees: Color(red:1,green:0.80,blue:0.02)
        case .sparks: Color(red:1,green:0.91,blue:0.15)
        }
    }

    var body: some View {
        let line = Path { path in
            path.move(to:CGPoint(x:8,y:65))
            path.addCurve(to:CGPoint(x:74,y:31),control1:CGPoint(x:18,y:19),control2:CGPoint(x:57,y:79))
        }
        ZStack {
            line.stroke(tint.opacity(0.3),style:StrokeStyle(lineWidth:9,lineCap:.round))
            line.stroke(tint,style:StrokeStyle(lineWidth:4.5,lineCap:.round))
            if style != .lime {
                ForEach(0..<3,id:\.self) { i in
                    Group {
                        if style == .bees { Text("🐝") }
                        else if style == .sparks { Image(systemName:"bolt.fill").foregroundStyle(tint) }
                        else { Image(systemName:"heart.fill").foregroundStyle(tint) }
                    }
                    .font(.system(size:i == 1 ? 17 : 12))
                    .rotationEffect(.degrees(i == 1 ? 12 : -14))
                    .position(x:CGFloat(18+i*21),y:i == 1 ? 19 : 34)
                }
            }
        }
    }
}
