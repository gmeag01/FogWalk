import UIKit

enum NaverConfig {
    static var ready: Bool {
        #if canImport(NMapsMap)
        let key = Bundle.main.object(forInfoDictionaryKey:"NMFNcpKeyId") as? String ?? ""
        return !key.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty && !key.contains("$(")
        #else
        return false
        #endif
    }
}

#if canImport(NMapsMap)
import SwiftUI
import NMapsMap
import NMapsGeometry

enum MapLook: String, CaseIterable {
    case standard = "기본", night = "야간", custom = "커스텀"
}

struct MapAppearance: Equatable {
    let look: MapLook
    let styleID: String
    let height: Double
    let tilt: Double
    let attempt: Int
    var requestedID: String? { look == .custom && !styleID.isEmpty ? styleID : nil }
}

struct MapAppearancePanel: View {
    @Binding var look: MapLook
    @Binding var styleID: String
    @Binding var height: Double
    @Binding var tilt: Double
    @Binding var attempt: Int
    let message: String
    @State private var input = ""
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:16) {
                HStack {
                    Text("3D 지도 설정").font(.headline)
                    Spacer()
                    Button("완료") { dismiss() }.frame(minHeight:44)
                }
                HStack {
                    Button("입체 보기") { height = 1; tilt = 60 }
                    Spacer()
                    Button("위에서 보기") { tilt = 0 }
                }.buttonStyle(.bordered)
                Picker("지도 스타일",selection:$look) {
                    ForEach(MapLook.allCases,id:\.self) { item in Text(item.rawValue).tag(item) }
                }.pickerStyle(.segmented)
                if look == .custom {
                    HStack {
                        TextField("My Style ID",text:$input)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                            .textFieldStyle(.roundedBorder)
                        Button("적용") {
                            styleID = input.trimmingCharacters(in:.whitespacesAndNewlines)
                            attempt += 1
                        }.disabled(input.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
                    }
                    Text(styleID.isEmpty ? "네이버 스타일 에디터에서 발행한 ID를 입력하세요. 입력 전에는 기본 지도를 표시해요." : message)
                        .font(.footnote).foregroundStyle(Color.muted)
                }
                VStack(alignment:.leading,spacing:4) {
                    LabeledContent("건물 높이",value:height == 0 ? "평면" : "\(Int((height*100).rounded()))%")
                    Slider(value:$height,in:0...1,step:0.05).accessibilityLabel("건물 높이")
                }
                VStack(alignment:.leading,spacing:4) {
                    LabeledContent("카메라 기울기",value:"\(Int(tilt))°")
                    Slider(value:$tilt,in:0...60,step:1).accessibilityLabel("카메라 기울기")
                }
                if tilt == 0 {
                    Text("기울기를 올리면 건물 높이 차이가 보여요.").font(.footnote)
                }
                Button("기존 지도 설정으로 복원") {
                    look = .standard
                    height = 1
                    tilt = 48
                }.frame(minHeight:44)
            }.padding(.horizontal,20).padding(.top,12)
        }
        .onAppear { input = styleID }
        .presentationDetents([.height(410),.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Color.ink)
        .preferredColorScheme(.light).tint(Color.lime)
    }
}


struct NaverMap: UIViewRepresentable {
    var spots: [Spot] = []
    var choose: ((Spot)->Void)? = nil
    var dropped: ((Point)->Void)? = nil
    var walker: Walker? = .hachi
    var trailStyle: TrailStyle = .lime
    let center: Point
    let fog: Fog?
    let wide: Bool
    let trail: [Point]
    let walking: Bool
    let request: Int
    let appearance: MapAppearance
    @Binding var status: String

    func makeUIView(context: Context) -> MapSurface { MapSurface(frame:.zero) }
    func updateUIView(_ view: MapSurface, context: Context) {
        view.dropped = dropped
        view.markers.choose = choose
        view.markers.items = spots
        view.apply(appearance,status:$status)
        view.follow(center, walker:walker, trailStyle:trailStyle, wide:wide, fog:fog, trail:trail, walking:walking, request:request)
    }

    final class MapSurface: UIView, NMFMapViewCameraDelegate {
        let markers = SpotLayer()
        var dropped: ((Point)->Void)?
        @objc private func dropPin(_ recognizer:UILongPressGestureRecognizer) {
            guard recognizer.state == .began, let dropped else { return }
            let location = recognizer.location(in:map)
            if let p = overlay.coordinate(location) { dropped(p) }
        }
        private let map = NMFMapView(frame:.zero)
        private let overlay = Overlay(frame:.zero)
        private let compass = MapCompass()
        private var control = MapCameraControl()
        private var currentLook: MapAppearance?
        private var styleGeneration = 0

        func apply(_ next: MapAppearance, status: Binding<String>) {
            let old = currentLook
            guard old != next else { return }
            currentLook = next
            if old?.look != next.look || old?.requestedID != next.requestedID || old?.attempt != next.attempt {
                styleGeneration += 1
                let generation = styleGeneration
                map.isNightModeEnabled = next.look == .night
                map.symbolScale = next.look == .night ? 0.8 : 1
                if let id = next.requestedID {
                    DispatchQueue.main.async { [weak self] in
                        guard self?.styleGeneration == generation else { return }
                        status.wrappedValue = "스타일 불러오는 중…"
                    }
                    map.setCustomStyleId(id, loadHandler: { [weak self] in
                        DispatchQueue.main.async {
                            guard let self, self.styleGeneration == generation else { return }
                            self.map.buildingHeight = Float(self.currentLook?.height ?? 1)
                            status.wrappedValue = "커스텀 스타일 적용됨"
                        }
                    }, failHandler: { [weak self] _ in
                        DispatchQueue.main.async {
                            guard let self, self.styleGeneration == generation else { return }
                            self.map.customStyleId = nil
                            status.wrappedValue = "기본 지도를 표시 중이에요. 발행한 ID와 네트워크를 확인하세요."
                        }
                    })
                } else if old?.requestedID != nil {
                    map.customStyleId = nil
                }
            }
            map.buildingHeight = Float(next.height)
            if let old, old.tilt != next.tilt {
                updateFraming()
                let c = map.cameraPosition
                let position = NMFCameraPosition(c.target,zoom:c.zoom,tilt:next.tilt,heading:c.heading)
                map.moveCamera(NMFCameraUpdate(position:position))
                refreshCamera()
            }
        }

        override init(frame: CGRect) {
            super.init(frame:frame)
            addSubview(map)
            overlay.isOpaque = false
            overlay.backgroundColor = .clear
            overlay.isUserInteractionEnabled = false
            map.logoAlign = .leftBottom
            map.logoMargin = UIEdgeInsets(top:0,left:12,bottom:10,right:0)
            overlay.attributionSize = CGSize(width:80,height:34)
            overlay.map = map
            addSubview(overlay)
            markers.project = { [weak self] p in self?.overlay.project(p) ?? .zero }
            addSubview(markers)
            let hold = UILongPressGestureRecognizer(target:self,action:#selector(dropPin(_:)))
            hold.cancelsTouchesInView = false
            map.addGestureRecognizer(hold)
            compass.install(in:self) { [weak self] in self?.northUp() }
            map.addCameraDelegate(delegate:self)
            map.isScrollGestureEnabled = true
            map.isZoomGestureEnabled = true
            map.isRotateGestureEnabled = true
            map.isTiltGestureEnabled = false
        }
        required init?(coder: NSCoder) { fatalError() }
        override func layoutSubviews() {
            super.layoutSubviews()
            map.frame = bounds
            markers.frame = bounds
            markers.redraw()
            updateFraming()
            placeFogBelowLogo()
            overlay.frame = bounds
            overlay.refresh()
        }
        private func updateFraming() {
            guard bounds.height > 0 else { return }
            let top = (bounds.height * 0.30 * CGFloat((currentLook?.tilt ?? 60)/60)).rounded()
            guard map.contentInset.top != top else { return }
            map.setContentInset(UIEdgeInsets(top:top,left:0,bottom:0,right:0),keepCamera:true)
            overlay.refresh()
        }

        // NMFMapView exposes logo margins but not a logo view. Locate its
        // interactive layer by geometry, without depending on SDK class names.
        private func placeFogBelowLogo() {
            guard bounds.width > 100, bounds.height > 50 else { return }
            map.layoutIfNeeded()
            let margin = map.logoMargin
            let point = CGPoint(x:margin.left + 20, y:map.bounds.maxY - margin.bottom - 7)
            var child = map.hitTest(point, with:nil)
            var foundControl = false
            while let view = child, view !== map {
                if view.bounds.width <= 100 && view.bounds.height <= 50 {
                    foundControl = true
                }
                if view.superview === map {
                    if foundControl, let index = map.subviews.firstIndex(of:view), index > 0 {
                        if map.subviews[index-1] !== overlay {
                            map.insertSubview(overlay, belowSubview:view)
                        }
                        overlay.attributionSize = .zero
                        return
                    }
                    break
                }
                child = view.superview
            }
            // Keep the native attribution visible if SDK layout changes.
            if overlay.superview !== self { insertSubview(overlay, aboveSubview:map) }
            overlay.attributionSize = CGSize(width:80,height:34)
        }

        func follow(_ p: Point, walker: Walker?, trailStyle: TrailStyle, wide: Bool, fog: Fog?, trail: [Point], walking: Bool, request: Int) {
            overlay.update(trail, walking:walking, walker:walker, style:trailStyle)
            overlay.fog = fog
            overlay.refresh()
            let heading = control.heading(current:map.cameraPosition.heading)
            let change = control.update(p,wide:wide,request:request)
            guard change != .unchanged else { return }
            let zoom = change == .preset ? (wide ? 16.3 : 18.45) : map.cameraPosition.zoom
            let position = NMFCameraPosition(NMGLatLng(lat:p.lat,lng:p.lng),
                                             zoom:zoom, tilt:currentLook?.tilt ?? 48, heading:heading)
            compass.update(heading)
            map.moveCamera(NMFCameraUpdate(position:position))
        }
        func mapView(_ mapView: NMFMapView, cameraWillChangeByReason reason: Int, animated: Bool) {
            if reason == NMFMapChangedByGesture { _ = control.gesture() }
        }
        private func northUp() {
            let current = map.cameraPosition
            let north = NMFCameraPosition(current.target,zoom:current.zoom,tilt:current.tilt,heading:0)
            map.moveCamera(NMFCameraUpdate(position:north))
            refreshCamera()
        }
        private func refreshCamera() {
            markers.redraw()
            compass.update(map.cameraPosition.heading)
            overlay.refresh()
        }
        func mapView(_ mapView: NMFMapView, cameraIsChangingByReason reason: Int) {
            refreshCamera()
        }
        func mapView(_ mapView: NMFMapView, cameraDidChangeByReason reason: Int, animated: Bool) {
            refreshCamera()
        }
        func mapViewCameraIdle(_ mapView: NMFMapView) { refreshCamera() }
    }

    private final class Overlay: TrackingOverlay {
        weak var map: NMFMapView?
        override func coordinate(_ pixel: CGPoint) -> Point? {
            guard let c = map?.projection.latlng(from:pixel) else { return nil }
            return Point(lat:c.lat,lng:c.lng)
        }
        override func project(_ p: Point) -> CGPoint {
            map?.projection.point(from:NMGLatLng(lat:p.lat,lng:p.lng)) ?? .zero
        }
    }
}
#endif
