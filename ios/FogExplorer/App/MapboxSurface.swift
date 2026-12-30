#if canImport(MapboxMaps)
import SwiftUI
import MapboxMaps
import Metal

// One seamless tile per frame. Only the tile changes, never the map projection.
// All Metal work, including compilation and readback, runs on the worker actor.
private actor MistTiles {
    static let shared = MistTiles()
    private let size = 256
    private var queue: MTLCommandQueue?
    private var pipeline: MTLComputePipelineState?
    private var pixels: MTLBuffer?

    private static let shader = """
    #include <metal_stdlib>
    using namespace metal;

    float sampleCorner(float2 p, float period) {
        p -= floor(p / period) * period;
        float3 h = fract(p.xyx * float3(0.1031, 0.1030, 0.0973));
        h += dot(h, h.yzx + 33.33);
        return fract((h.x + h.y) * h.z);
    }

    float mistNoise(float2 uv, float period) {
        float2 p = uv * period;
        float2 a = floor(p);
        float2 b = fract(p);
        b = b*b*(3.0 - 2.0*b);
        return mix(mix(sampleCorner(a, period), sampleCorner(a+float2(1,0), period), b.x),
                   mix(sampleCorner(a+float2(0,1), period), sampleCorner(a+1.0, period), b.x), b.y);
    }

    kernel void cloudTile(device uchar4 *out [[buffer(0)]],
                          constant float &seconds [[buffer(1)]],
                          uint2 gid [[thread_position_in_grid]]) {
        const uint2 dims = uint2(256u,256u);
        float2 uv = (float2(gid) + 0.5) / float2(dims);
        float2 drift = float2(0.012, -0.004) * seconds;
        float2 flow = float2(mistNoise(uv - drift, 4.0),
                             mistNoise(uv + drift.yx + 0.37, 5.0)) - 0.5;
        float2 p = uv - drift + 0.115 * flow;
        float cloud = 0.48 * mistNoise(p, 4.0) + 0.26 * mistNoise(p + drift * 0.45, 8.0)
                    + 0.15 * mistNoise(p, 16.0) + 0.08 * mistNoise(p, 32.0)
                    + 0.03 * mistNoise(p, 64.0);
        float density = smoothstep(0.21, 0.79, cloud);
        float3 color = mix(float3(0.62,0.73,0.82), float3(0.99,1.0,1.0), density);
        float alpha = 0.26 + 0.64 * density;
        out[gid.y*dims.x+gid.x] = uchar4(float4(color*alpha, alpha)*255.0+0.5);
    }
    """

    func frame(at seconds: Float) -> CGImage? {
        let length = size*size*4
        if pipeline == nil {
            guard let device = MTLCreateSystemDefaultDevice(),
                  let library = try? device.makeLibrary(source:Self.shader, options:nil),
                  let kernel = library.makeFunction(name:"cloudTile") else { return nil }
            pipeline = try? device.makeComputePipelineState(function:kernel)
            queue = device.makeCommandQueue()
            pixels = device.makeBuffer(length:length,options:.storageModeShared)
        }
        guard let pipeline, let pixels, let command = queue?.makeCommandBuffer(),
              let encoder = command.makeComputeCommandEncoder() else { return nil }
        var time = seconds
        encoder.setComputePipelineState(pipeline)
        encoder.setBuffer(pixels,offset:0,index:0)
        encoder.setBytes(&time,length:MemoryLayout<Float>.size,index:1)
        encoder.dispatchThreadgroups(MTLSize(width:size/8,height:size/8,depth:1),
                                     threadsPerThreadgroup:MTLSize(width:8,height:8,depth:1))
        encoder.endEncoding()
        command.commit()
        command.waitUntilCompleted()
        guard command.status == .completed,
              let provider = CGDataProvider(data:Data(bytes:pixels.contents(),count:length) as CFData)
        else { return nil }
        return CGImage(width:size,height:size,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:size*4,
                       space:CGColorSpaceCreateDeviceRGB(),
                       bitmapInfo:CGBitmapInfo(rawValue:CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider:provider,decode:nil,shouldInterpolate:true,intent:.defaultIntent)
    }
}


enum MapboxAccess {
    static var configured: String {
        Bundle.main.object(forInfoDictionaryKey:"FogMapboxPublicToken") as? String ?? ""
    }
    static func valid(_ token: String) -> Bool {
        token.hasPrefix("pk.") && token.split(separator:".").count == 3 &&
            !token.contains(where: { $0.isWhitespace })
    }
}

struct MapboxSetup: View {
    @Binding var saved: String
    @Binding var selected: Bool
    @State private var input = ""
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Link("Mapbox 공개 토큰 발급",destination:URL(string:"https://account.mapbox.com/access-tokens/")!)
                    SecureField("pk.로 시작하는 공개 토큰",text:$input)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                    Button("저장하고 Mapbox 3D 열기") {
                        saved = input
                        selected = true
                        dismiss()
                    }.disabled(!MapboxAccess.valid(input))
                } footer: {
                    Text("공개 토큰은 이 기기의 앱 설정에 저장돼요. 비밀 토큰은 입력하지 마세요. 지도 사용량은 해당 Mapbox 계정에 집계돼요.")
                }
                if !saved.isEmpty {
                    Button("기기에 저장한 토큰 지우기",role:.destructive) {
                        saved = ""
                        selected = false
                        dismiss()
                    }
                }
            }.navigationTitle("Mapbox 연결").navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("닫기") { dismiss() } }
        }.preferredColorScheme(.light).tint(Color.lime)
    }
}

enum PreviewPlace: String, CaseIterable {
    case campus = "한림대학교", seoul = "서울 N서울타워", paris = "파리 에펠탑"

    var center: Point {
        switch self {
        case .campus: Point(0,0)
        case .seoul: Point(lat:37.55117,lng:126.98823)
        case .paris: Point(lat:48.85837,lng:2.29448)
        }
    }

    var zoom: CGFloat { self == .campus ? 17.4 : 15.6 }
}

enum MapLighting: String, CaseIterable {
    case automatic = "자동 (기기 시각)", dawn = "새벽", day = "낮", dusk = "해질녘", night = "밤"

    func resolved(hour: Int) -> MapLighting {
        guard self == .automatic else { return self }
        switch hour {
        case 5..<7: return .dawn
        case 7..<17: return .day
        case 17..<19: return .dusk
        default: return .night
        }
    }
}

struct MapDetails: Equatable {
    let light: MapLighting
    let trees, facades, landmarks, labels: Bool

    var style: MapStyle {
        let preset: StandardLightPreset
        switch light {
        case .automatic, .day: preset = .day
        case .dawn: preset = .dawn
        case .dusk: preset = .dusk
        case .night: preset = .night
        }
        return .standard(lightPreset:preset, showPointOfInterestLabels:labels,
            showTransitLabels:false, showPedestrianRoads:true, show3dObjects:true,
            show3dBuildings:true, show3dFacades:facades, show3dLandmarks:landmarks, show3dTrees:trees)
    }
}

struct MapboxSurface: UIViewRepresentable {
    var spots: [Spot] = []
    var choose: ((Spot)->Void)? = nil
    var dropped: ((Point)->Void)? = nil
    var walker: Walker? = .hachi
    var trailStyle: TrailStyle = .lime
    var realisticMist = true
    var missions: [Landmark] = []
    let token: String
    let center: Point
    let fog: Fog?
    let wide: Bool
    let trail: [Point]
    let walking: Bool
    let request: Int
    let place: PreviewPlace?
    let details: MapDetails
    let flat: Bool
    let raised: Bool
    @Binding var failed: Bool

    func makeUIView(context: Context) -> Surface {
        MapboxOptions.accessToken = token
        return Surface(origin:place?.center ?? center,details:details,failed:$failed)
    }
    func updateUIView(_ view: Surface, context: Context) { view.update(self) }

    final class Surface: UIView, GestureManagerDelegate {
        let markers = SpotLayer()
        var dropped: ((Point)->Void)?
        @objc private func dropPin(_ recognizer:UILongPressGestureRecognizer) {
            guard recognizer.state == .began, let dropped else { return }
            let location = recognizer.location(in:map)
            let c = map.mapboxMap.coordinate(for:location)
            if CLLocationCoordinate2DIsValid(c) { dropped(Point(lat:c.latitude,lng:c.longitude)) }
        }
        private let map: MapView
        private let overlay = TrailOverlay()
        private let horizon = CAGradientLayer()
        private var fog: Fog?
        private var missions: [Landmark] = []
        private var displayedMission: String?
        private var renderedCells: Set<UInt64>?
        private var gridCenter: UInt64?
        private var gridRadius: Int32 = 0
        private let compass = MapCompass()
        private var control = MapCameraControl()
        private var subscriptions = Set<AnyCancelable>()
        private var lastFlat: Bool?
        private var place: PreviewPlace?
        private var details: MapDetails
        private var wantsRaised = false
        private var styleReady = false
        private var reportFailure: Binding<Bool>?

        init(origin: Point, details: MapDetails, failed: Binding<Bool>) {
            self.details = details
            let style = details.style
            let start = CameraOptions(center:origin.mapCoordinate,zoom:17.4,bearing:20,pitch:62)
            map = MapView(frame:.zero,mapInitOptions:MapInitOptions(mapStyle:style,cameraOptions:start))
            super.init(frame:.zero)
            addSubview(map)
            horizon.opacity = 0
            layer.addSublayer(horizon)
            reportFailure = failed
            map.mapboxMap.onStyleLoaded.observe { [weak self] _ in
                guard let self else { return }
                if self.mistInstalled || self.mistTask != nil { self.removeMist() }
                self.mistFailed = false
                self.styleReady = true
                self.renderedCells = nil
                self.syncFog()
                self.displayedMission = nil
                self.syncMission()
                self.applyBuildings()
            }.store(in:&subscriptions)
            map.gestures.delegate = self
            map.ornaments.options.compass.visibility = .hidden
            map.ornaments.options.scaleBar.visibility = .hidden
            overlay.map = map
            overlay.isUserInteractionEnabled = false
            overlay.backgroundColor = .clear
            overlay.isOpaque = false
            overlay.attributionSize = .zero
            addSubview(overlay)
            markers.project = { [weak self] p in self?.overlay.project(p) ?? .zero }
            addSubview(markers)
            let hold = UILongPressGestureRecognizer(target:self,action:#selector(dropPin(_:)))
            hold.cancelsTouchesInView = false
            map.addGestureRecognizer(hold)
            compass.install(in:self) { [weak self] in
                self?.map.mapboxMap.setCamera(to:CameraOptions(bearing:0))
            }
            map.mapboxMap.onCameraChanged.observe { [weak self] _ in
                guard let self else { return }
                self.compass.update(self.map.mapboxMap.cameraState.bearing)
                self.updateHorizon()
                self.markers.redraw()
                self.overlay.refresh()
                self.syncGrid()
            }.store(in:&subscriptions)
            map.mapboxMap.onMapLoadingError.observe { [weak self] event in
                guard self != nil, event.type == .style else { return }
                DispatchQueue.main.async { [weak self] in
                    if self != nil { failed.wrappedValue = true }
                }
            }.store(in:&subscriptions)
        }
        required init?(coder:NSCoder) { fatalError() }

        override func layoutSubviews() {
            super.layoutSubviews()
            map.frame = bounds
            markers.frame = bounds
            markers.redraw()
            map.layoutIfNeeded()
            overlay.frame = bounds
            updateHorizon()
            let top = (bounds.height * 0.26).rounded()
            if map.mapboxMap.cameraState.padding.top != top {
                map.mapboxMap.setCamera(to:CameraOptions(padding:UIEdgeInsets(top:top,left:0,bottom:0,right:0)))
            }
            overlay.refresh()
        }

        // Mapbox projects the geographic mask and both outlines on the same ground plane.
        private enum Layer {
            static let tile = "fogwalk-cloud-tile"
            static let cloud = "fogwalk-cloud"
            static let edge = "fogwalk-cloud-edge"
            static let reveal = "fogwalk-clearing"
            static let fill = "fogwalk-mist"
            static let grid = "fogwalk-grid"
            static let open = "fogwalk-unlocked"
        }

        private func put(_ id: String, data: GeoJSONSourceData, paint: [String:Any]) throws {
            guard let style = map.mapboxMap else { return }
            if style.sourceExists(withId:id) {
                style.updateGeoJSONSource(withId:id, data:data)
            } else {
                var source = GeoJSONSource(id:id)
                source.data = data
                source.tolerance = 0
                source.maxzoom = 18
                try style.addSource(source)
            }
            if !style.layerExists(withId:id) {
                try style.addLayer(with:["id":id,"type":id == Layer.fill ? "fill" : "line",
                    "source":id,"slot":"middle","paint":paint], layerPosition:nil)
            }
        }

        private func syncMission() {
            guard styleReady, let style = map.mapboxMap else { return }
            let id = "fogwalk-mission"
            let key = missions.map { String($0.cell) }.joined(separator:",")
            guard displayedMission != key || (missions.isEmpty && style.layerExists(withId:id)) else { return }
            do {
                if !missions.isEmpty {
                    try put(id,data:GroundFog.lines(missions.map { Point.boundary($0.cell) }),paint:[
                        "line-color":"#ffb847","line-width":3.5,"line-opacity":0.95])
                } else {
                    if style.layerExists(withId:id) { try style.removeLayer(withId:id) }
                    if style.sourceExists(withId:id) { try style.removeSource(withId:id) }
                }
                displayedMission = key
            } catch {
                // A mission outline must not disable the map or change reward eligibility.
                print("Landmark outline unavailable: \(error.localizedDescription)")
            }
        }

        // A soft distance cue on the far side of a tilted map. Never project
        // cell outlines here: those stay entirely in Mapbox ground coordinates.
        private func updateHorizon() {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            defer { CATransaction.commit() }
            let pitch = Double(map.mapboxMap.cameraState.pitch)
            let amount = min(1, max(0, (pitch - 28) / 42))
            horizon.opacity = mistInstalled ? Float(amount * 0.58) : 0
            guard mistInstalled, amount > 0 else { return }
            let frame = CGRect(x:0,y:0,width:bounds.width,height:bounds.height * 0.57)
            if horizon.frame != frame { horizon.frame = frame }
            if horizon.colors == nil {
                let tint: UIColor = details.light == .night
                    ? UIColor(red:0.43,green:0.52,blue:0.66,alpha:1)
                    : UIColor(red:0.89,green:0.93,blue:0.96,alpha:1)
                horizon.colors = [tint.cgColor,tint.withAlphaComponent(0.42).cgColor,
                                  tint.withAlphaComponent(0).cgColor]
                horizon.locations = [0,0.52,1]
            }
        }

        private var mistTask: Task<Void,Never>?
        private var mistRequested = true
        private var mistFailed = false
        private var mistInstalled = false
        private var revealStart: CFTimeInterval?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window == nil {
                mistTask?.cancel()
                mistTask = nil
            } else { scheduleMist() }
        }

        private var shouldAnimate: Bool {
            !UIAccessibility.isReduceMotionEnabled && !ProcessInfo.processInfo.isLowPowerModeEnabled
        }

        private func scheduleMist() {
            guard mistRequested, !mistFailed, styleReady, window != nil,
                  renderedCells != nil, mistTask == nil else { return }
            mistTask = Task { @MainActor [weak self] in
                while !Task.isCancelled {
                    guard let surface = self else { return }
                    let active = surface.window?.windowScene?.activationState == .foregroundActive
                    let moving = surface.shouldAnimate
                    if active && (moving || !surface.mistInstalled) {
                        let time = Float(CACurrentMediaTime().truncatingRemainder(dividingBy:10000))
                        let frame = await MistTiles.shared.frame(at:time)
                        guard !Task.isCancelled else { return }
                        guard let frame, surface.showMist(frame) else {
                            surface.mistFailed = true
                            surface.removeMist()
                            return
                        }
                    } else if surface.revealStart != nil {
                        surface.endReveal()
                    }
                    do {
                        try await Task.sleep(for:.milliseconds(active && moving ? 100 : 900))
                    } catch { return }
                }
            }
        }

        // Both fill layers use the same H3 complement, including enclosed islands.
        private func showMist(_ frame: CGImage) -> Bool {
            guard let style = map.mapboxMap, style.layerExists(withId:Layer.fill) else { return false }
            do {
                try style.addImage(UIImage(cgImage:frame),id:Layer.tile,sdf:false)
                if !mistInstalled {
                    try style.addLayer(with:["id":Layer.cloud,"source":Layer.fill,"type":"fill",
                        "slot":"top","paint":["fill-pattern":Layer.tile,"fill-antialias":true] as [String:Any]],
                        layerPosition:nil)
                    try style.addLayer(with:["id":Layer.edge,"source":Layer.fill,"type":"line",
                        "slot":"top","paint":["line-color":"#DDE8EF","line-width":14.0,
                        "line-blur":13.0,"line-opacity":0.55] as [String:Any]],layerPosition:nil)
                    try style.setLayerProperty(for:Layer.fill,property:"fill-opacity",value:0.12)
                    mistInstalled = true
                    updateHorizon()
                }
                if let start = revealStart {
                    let t = min(1.0,(CACurrentMediaTime()-start)/1.4)
                    if t >= 1 || !shouldAnimate { endReveal() }
                    else {
                        try style.setLayerProperty(for:Layer.reveal,property:"fill-opacity",
                                                   value:1.0-t*t*(3.0-2.0*t))
                    }
                }
                return true
            } catch { return false }
        }

        // Only newly visited cells fade. Restoring saved walks never replays unlocks.
        private func reveal(_ ids: Set<UInt64>) {
            guard mistInstalled, shouldAnimate, !ids.isEmpty, ids.count <= 12,
                  let style = map.mapboxMap else { return }
            endReveal()
            let polygons = ids.compactMap { id -> [GroundFog.Ring]? in
                let ring = Point.boundary(id).map { $0.mapCoordinate }
                guard let first = ring.first, ring.count >= 3 else { return nil }
                return [ring + [first]]
            }
            guard !polygons.isEmpty else { return }
            do {
                var source = GeoJSONSource(id:Layer.reveal)
                source.data = .geometry(.multiPolygon(MultiPolygon(polygons)))
                source.tolerance = 0
                try style.addSource(source)
                try style.addLayer(with:["id":Layer.reveal,"source":Layer.reveal,"type":"fill",
                    "slot":"top","paint":["fill-pattern":Layer.tile,"fill-opacity":1.0,
                    "fill-opacity-transition":["duration":0,"delay":0]] as [String:Any]],layerPosition:nil)
                revealStart = CACurrentMediaTime()
            } catch { endReveal() }
        }

        private func endReveal() {
            revealStart = nil
            guard let style = map.mapboxMap else { return }
            if style.layerExists(withId:Layer.reveal) { try? style.removeLayer(withId:Layer.reveal) }
            if style.sourceExists(withId:Layer.reveal) { try? style.removeSource(withId:Layer.reveal) }
        }

        private func removeMist() {
            mistTask?.cancel()
            mistTask = nil
            mistInstalled = false
            updateHorizon()
            endReveal()
            guard let style = map.mapboxMap else { return }
            for id in [Layer.edge,Layer.cloud] where style.layerExists(withId:id) {
                try? style.removeLayer(withId:id)
            }
            try? style.removeImage(withId:Layer.tile)
            if style.layerExists(withId:Layer.fill) {
                try? style.setLayerProperty(for:Layer.fill,property:"fill-opacity",value:Fog.opacity)
            }
        }

        private func syncFog() {
            guard styleReady, let style = map.mapboxMap else { return }
            do {
                guard let fog else {
                    guard renderedCells != nil || style.layerExists(withId:Layer.fill) else { return }
                    removeMist()
                    for id in [Layer.open, Layer.grid, Layer.fill] {
                        if style.layerExists(withId:id) { try style.removeLayer(withId:id) }
                        if style.sourceExists(withId:id) { try style.removeSource(withId:id) }
                    }
                    renderedCells = nil
                    return
                }
                guard renderedCells != fog.unlocked else { scheduleMist(); return }
                let previous = renderedCells
                try put(Layer.fill, data:try GroundFog.mask(fog.unlocked), paint:[
                    "fill-color":"#B4C0CB","fill-opacity":Fog.opacity,"fill-antialias":false])
                renderedCells = fog.unlocked
                if let previous, previous.isSubset(of:fog.unlocked) {
                    reveal(fog.unlocked.subtracting(previous))
                }
                scheduleMist()
                gridCenter = nil
                syncGrid()
                try put(Layer.open, data:GroundFog.lines(fog.cells), paint:[
                    "line-color":"#0A7A4A","line-opacity":0.32,"line-width":1])
            } catch {
                DispatchQueue.main.async { [weak self] in self?.reportFailure?.wrappedValue = true }
            }
        }

        // Keep the faint grid local. Pitch and bearing changes need no geometry updates.
        private func syncGrid() {
            guard styleReady, let unlocked = renderedCells, let style = map.mapboxMap else { return }
            let state = style.cameraState
            guard CLLocationCoordinate2DIsValid(state.center) else { return }
            let radius: Int32 = state.zoom < 14 ? 0 : (state.zoom < 16 ? 22 : 10)
            let center = radius == 0 ? UInt64(0) :
                Point(lat:state.center.latitude,lng:state.center.longitude).cell(10)
            guard gridCenter != center || gridRadius != radius else { return }
            var neighbors = [UInt64]()
            if radius > 0 {
                var size: Int64 = 0
                guard maxGridDiskSize(radius,&size) == 0 else { return }
                neighbors = Array(repeating:0,count:Int(size))
                guard gridDisk(center,radius,&neighbors) == 0 else { return }
            }
            let rings = neighbors.filter { $0 != 0 && !unlocked.contains($0) }.map(Point.boundary)
            do {
                try put(Layer.grid, data:GroundFog.lines(rings), paint:[
                    "line-color":"#6ba1b8","line-opacity":0.26,"line-width":1.0])
                gridCenter = center
                gridRadius = radius
            } catch {
                DispatchQueue.main.async { [weak self] in self?.reportFailure?.wrappedValue = true }
            }
        }

        // Stylized low-rise buildings. Keep the standard basemap intact underneath.
        private func applyBuildings() {
            guard styleReady, let style = map.mapboxMap else { return }
            let id = "fogwalk-raised", source = "fogwalk-streets"
            do {
                if style.layerExists(withId:id) {
                    try style.setLayerProperty(for:id,property:"visibility",value:wantsRaised ? "visible" : "none")
                } else if wantsRaised {
                    if !style.sourceExists(withId:source) {
                        try style.addSource(withId:source,properties:[
                            "type":"vector","url":"mapbox://mapbox.mapbox-streets-v8"
                        ])
                    }
                    let height: [Any] = ["max",12,["to-number",["get","height"],3]]
                    let paint: [String:Any] = [
                        "fill-extrusion-color":"#b8cbd2",
                        "fill-extrusion-height":height,
                        "fill-extrusion-base":["to-number",["get","min_height"],0] as [Any],
                        "fill-extrusion-vertical-gradient":true
                    ]
                    let filter: [Any] = ["all",["==",["get","extrude"],"true"] as [Any],
                                         ["!=",["get","underground"],"true"] as [Any]]
                    try style.addLayer(with:["id":id,"type":"fill-extrusion","source":source,
                        "source-layer":"building","slot":"middle","minzoom":15,
                        "filter":filter,"paint":paint],layerPosition:nil)
                }
            } catch {
                DispatchQueue.main.async { [weak self] in self?.reportFailure?.wrappedValue = true }
            }
        }

        func update(_ input: MapboxSurface) {
            dropped = input.dropped
            markers.choose = input.choose
            markers.items = input.spots
            if wantsRaised != input.raised {
                wantsRaised = input.raised
                applyBuildings()
            }
            if details != input.details {
                details = input.details
                horizon.colors = nil
                updateHorizon()
                map.mapboxMap.mapStyle = details.style
            }
            let preview = input.place != nil
            if place != input.place {
                control = MapCameraControl()
                place = input.place
            }
            overlay.isHidden = preview
            if mistRequested != input.realisticMist {
                mistRequested = input.realisticMist
                mistFailed = false
                if !mistRequested { removeMist() }
            }
            fog = preview ? nil : input.fog
            syncFog()
            missions = preview ? [] : input.missions
            syncMission()
            overlay.update(preview ? [] : input.trail,walking:!preview && input.walking,walker:input.walker,style:input.trailStyle)
            overlay.refresh()
            let target = place?.center ?? input.center
            let state = map.mapboxMap.cameraState
            let bearing = control.heading(current:state.bearing)
            let change = control.update(target,wide:input.wide,request:input.request)
            let pitchChanged = lastFlat != input.flat
            lastFlat = input.flat
            guard change != .unchanged || pitchChanged else { return }
            let zoom: CGFloat = input.wide ? 15.4 : (place?.zoom ?? 17.4)
            map.mapboxMap.setCamera(to:CameraOptions(
                center:change == .unchanged ? nil : target.mapCoordinate,
                zoom:change == .preset ? zoom : nil, bearing:bearing,
                pitch:pitchChanged || change == .preset ? (input.flat ? 0 : 62) : nil))
        }
        func gestureManager(_ manager:GestureManager,didBegin type:GestureType) {
            switch type {
            case .pan,.pinch,.rotation,.pitch,.doubleTapToZoomIn,.doubleTouchToZoomOut,.quickZoom:
                _ = control.gesture()
            default: break
            }
        }
        func gestureManager(_ manager:GestureManager,didEnd type:GestureType,willAnimate:Bool) {}
        func gestureManager(_ manager:GestureManager,didEndAnimatingFor type:GestureType) {}
    }

    private final class TrailOverlay: TrackingOverlay {
        weak var map: MapView?
        override func project(_ p:Point) -> CGPoint {
            guard let pixel = map?.mapboxMap.point(for:p.mapCoordinate),
                  pixel != CGPoint(x:-1,y:-1) else {
                return CGPoint(x:CGFloat.nan,y:CGFloat.nan)
            }
            return pixel
        }
    }
}

private enum GroundFog {
    typealias Ring = [CLLocationCoordinate2D]
    enum GeometryError: Error { case invalidBoundary }

    static func lines(_ cells: [[Point]]) -> GeoJSONSourceData {
        let rings: [Ring] = cells.compactMap { cell in
            guard cell.count >= 3, let start = cell.first else { return nil }
            return cell.map { $0.mapCoordinate } + [start.mapCoordinate]
        }
        if rings.isEmpty { return .featureCollection(FeatureCollection(features:[])) }
        return .geometry(.multiLineString(MultiLineString(rings)))
    }

    static func mask(_ cells: Set<UInt64>) throws -> GeoJSONSourceData {
        let limit = 85.05112878
        let world: Ring = [
            .init(latitude:-limit,longitude:-180), .init(latitude:-limit,longitude:180),
            .init(latitude:limit,longitude:180), .init(latitude:limit,longitude:-180),
            .init(latitude:-limit,longitude:-180)
        ]
        var polygons = [[world]]
        if !cells.isEmpty {
            // Merge adjacent cells first. Touching individual holes can break triangulation.
            var root = LinkedGeoPolygon()
            let ids = Array(cells)
            guard cellsToLinkedMultiPolygon(ids,Int32(ids.count),&root) == 0 else {
                throw GeometryError.invalidBoundary
            }
            defer { destroyLinkedMultiPolygon(&root) }
            var holes = [Ring]()
            var polygon: LinkedGeoPolygon? = root
            while let part = polygon {
                var loop = part.first
                var outer = true
                while let node = loop {
                    var ring = Ring()
                    var vertex = node.pointee.first
                    while let v = vertex {
                        let p = v.pointee.vertex
                        ring.append(.init(latitude:p.lat * 180 / .pi,longitude:p.lng * 180 / .pi))
                        vertex = v.pointee.next
                    }
                    guard ring.count >= 3, let first = ring.first else { throw GeometryError.invalidBoundary }
                    ring.append(first)
                    ring.reverse() // Invert H3 winding for the complement.
                    if outer { holes.append(ring) } else { polygons.append([ring]) }
                    outer = false
                    loop = node.pointee.next
                }
                polygon = part.next?.pointee
            }
            // A walk can encircle unvisited land, with further discoveries inside it.
            for hole in holes {
                var parent = 0
                for i in polygons.indices.dropFirst() {
                    let island = Polygon([polygons[i][0]])
                    if island.contains(hole[0]) &&
                        (parent == 0 || Polygon([polygons[parent][0]]).contains(polygons[i][0][0])) {
                        parent = i
                    }
                }
                polygons[parent].append(hole)
            }
        }
        return .geometry(.multiPolygon(MultiPolygon(polygons)))
    }
}

private extension Point {
    var mapCoordinate: CLLocationCoordinate2D { .init(latitude:lat,longitude:lng) }
}
#endif

#if canImport(MapboxMaps)
struct MistPicker: View {
    @Binding var realistic: Bool
    var body: some View {
        Picker("안개 효과",selection:$realistic) {
            Text("일반 안개").tag(false)
            Text("실감형 안개").tag(true)
        }.pickerStyle(.segmented)
    }
}

struct JamsilPreview: View {
    var walker: Walker? = .hachi
    var trailStyle: TrailStyle = .lime
    let token: String
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @AppStorage("mapbox.light") private var lighting = MapLighting.automatic
    @State private var walk = JamsilWalk()
    @State private var paused = false
    @State private var rate = 10
    @AppStorage("mapbox.realisticMist") private var realisticMist = true
    @State private var fogOn = true
    @State private var request = 0
    @State private var failed = false
    private var playing: Bool { !paused && !walk.finished && phase == .active && !failed }

    var body: some View {
        VStack(spacing:0) {
            HStack {
                VStack(alignment:.leading,spacing:3) {
                    Text("잠실 롯데월드타워").font(.headline)
                    Text("가상 산책 · 테스트 기록은 저장되지 않아요").font(.caption).foregroundStyle(Color.muted)
                }
                Spacer()
                Button("종료") { dismiss() }.frame(minHeight:44)
            }.padding(.horizontal).padding(.vertical,6)
            MapboxSurface(walker:walker,trailStyle:trailStyle,realisticMist:realisticMist,token:token,center:walk.position,fog:fogOn ? Fog(walk.cells) : nil,wide:false,
                          trail:walk.trail + [walk.position],walking:playing,request:request,place:nil,
                          details:MapDetails(light:lighting.resolved(hour:Calendar.current.component(.hour,from:Date())),
                                             trees:true,facades:true,landmarks:true,labels:true),
                          flat:false,raised:false,failed:$failed)
                .clipped()
                .overlay(alignment:.bottomTrailing) {
                    Button { request += 1 } label: {
                        Image(systemName:"location.fill").frame(width:48,height:48)
                            .foregroundStyle(Color.paper).background(Color.ink,in:Circle())
                    }.accessibilityLabel("캐릭터 따라가기").padding(.trailing,16).padding(.bottom,54)
                }
            VStack(spacing:12) {
                HStack {
                    Text(walk.finished ? "완주" : "\(Int(walk.distance)) / \(Int(JamsilWalk.length)) m")
                    Spacer()
                    Text("해금 \(walk.cells.count)칸").foregroundStyle(Color.lime)
                }.font(.headline.monospacedDigit())
                ProgressView(value:walk.distance,total:JamsilWalk.length)
                if fogOn { MistPicker(realistic:$realisticMist) }
                HStack {
                    Picker("재생 속도",selection:$rate) {
                        ForEach([1,5,10,20],id:\.self) { Text("\($0)×").tag($0) }
                    }.pickerStyle(.segmented)
                    Toggle("안개",isOn:$fogOn).fixedSize()
                }
                HStack {
                    Button(walk.finished ? "다시 걷기" : (paused ? "계속 걷기" : "일시정지")) {
                        if walk.finished { restart() } else { paused.toggle() }
                    }.buttonStyle(WalkButton())
                    Button("처음부터") { restart() }.buttonStyle(WalkButton(primary:false))
                }
            }.padding()
        }
        .background(Color.ink.ignoresSafeArea()).foregroundStyle(Color.paper).tint(Color.lime)
        .preferredColorScheme(.light)
        .task(id:playing) {
            guard playing else { return }
            var last = ProcessInfo.processInfo.systemUptime
            while !Task.isCancelled && playing {
                do { try await Task.sleep(for:.milliseconds(50)) } catch { return }
                guard playing else { return }
                let now = ProcessInfo.processInfo.systemUptime
                walk.advance(seconds:min(0.25,now-last)*Double(rate))
                last = now
            }
        }
        .alert("Mapbox 지도를 불러올 수 없어요",isPresented:$failed) {
            Button("닫기") { dismiss() }
        }
    }

    private func restart() {
        walk = JamsilWalk()
        request += 1
        paused = false
    }
}
#endif
