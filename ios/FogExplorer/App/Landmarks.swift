import SwiftUI
import AVFoundation
import Vision
import CryptoKit
import Security

// Only the camera verification flow in this file can produce a match.
struct LandmarkMatch {
    let site: Landmark
    fileprivate init(_ site: Landmark) { self.site = site }
}

private struct PhotoResult {
    let matched: Bool
    let detail: String
}

private enum PhotoCheck {
    enum Failure: Error { case unavailable }

    // Initial revision-2 distances. Calibrate with real positives and nearby negatives.
    private static let sceneLimit: Float = 0.68
    private static let subjectLimit: Float = 0.62

    static func matches(_ capture: CGImage, reference: CGImage, isFountain: Bool) throws -> PhotoResult {
        func printFor(_ image: CGImage) throws -> VNFeaturePrintObservation {
            let request = VNGenerateImageFeaturePrintRequest()
            request.revision = VNGenerateImageFeaturePrintRequestRevision2
            request.imageCropAndScaleOption = .scaleFit
            try VNImageRequestHandler(cgImage:image,options:[:]).perform([request])
            guard let result = request.results?.first as? VNFeaturePrintObservation else {
                throw Failure.unavailable
            }
            return result
        }
        func distance(_ a: CGImage, _ b: CGImage) throws -> Float {
            var value: Float = .infinity
            let lhs = try printFor(a)
            try lhs.computeDistance(&value,to:printFor(b))
            return value
        }
        func subject(_ image: CGImage) throws -> CGImage {
            let w = CGFloat(image.width), h = CGFloat(image.height)
            // The horses and basin occupy the lower part of the reference.
            let frame = isFountain
                ? CGRect(x:w*0.06,y:h*0.45,width:w*0.88,height:h*0.51)
                : CGRect(x:w*0.15,y:h*0.15,width:w*0.7,height:h*0.7)
            guard let crop = image.cropping(to:frame.integral)
            else { throw Failure.unavailable }
            return crop
        }
        let scene = try distance(capture,reference)
        let focus = try distance(subject(capture),subject(reference))
        guard scene.isFinite, focus.isFinite else { throw Failure.unavailable }
        let detail = String(format:"사진 간 거리 · 낮을수록 비슷해요\n전체 %.3f / 기준 %.2f 이하\n주요 부분 %.3f / 기준 %.2f 이하",
                            scene,sceneLimit,focus,subjectLimit)
        return PhotoResult(matched:scene <= sceneLimit && focus <= subjectLimit,detail:detail)
    }
}

// North-up local diagram, available even without a map SDK or tiles.
private struct BlockDiagram: View {
    let site: Landmark
    let here: Point?
    var body: some View {
        HStack(spacing:14) {
            Canvas { context, size in
                let center = site.position
                let boundary = Point.boundary(site.cell)
                let extent = boundary.reduce(1.0) { max($0,hypot($1.x-center.x,$1.y-center.y)) }
                let radius = min(size.width,size.height)/2 - 7
                func pixel(_ p: Point) -> CGPoint {
                    let factor = radius / max(extent,hypot(p.x-center.x,p.y-center.y))
                    return CGPoint(x:size.width/2+(p.x-center.x)*factor,
                                   y:size.height/2-(p.y-center.y)*factor)
                }
                var block = Path()
                block.addLines(boundary.map(pixel))
                block.closeSubpath()
                context.fill(block,with:.color(Color.amber.opacity(0.18)))
                context.stroke(block,with:.color(Color.amber),lineWidth:2)
                func dot(_ point: Point,_ color: Color,_ radius: CGFloat) {
                    let pt = pixel(point)
                    let path = Path(ellipseIn:CGRect(x:pt.x-radius,y:pt.y-radius,width:2*radius,height:2*radius))
                    context.fill(path,with:.color(color))
                    context.stroke(path,with:.color(Color.ink),lineWidth:1.5)
                }
                dot(center,.amber,5)
                if let here { dot(here,.lime,6) }
            }.frame(width:112,height:112)
            VStack(alignment:.leading,spacing:6) {
                Text("북쪽 ↑").foregroundStyle(Color.muted)
                Text("● 촬영 지점과 인증 블록").foregroundStyle(Color.amber)
                if here != nil { Text("● 내 위치 · 멀면 방향만 표시").foregroundStyle(Color.lime) }
            }.font(.caption.weight(.medium))
        }.frame(maxWidth:.infinity).background(Color.ink,in:RoundedRectangle(cornerRadius:16))
    }
}

private struct MissionCamera: UIViewControllerRepresentable {
    let finish: (UIImage?) -> Void
    func makeCoordinator() -> Coordinator { Coordinator(finish) }
    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.cameraDevice = .rear
        picker.cameraCaptureMode = .photo
        picker.allowsEditing = false
        picker.delegate = context.coordinator
        return picker
    }
    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

    @MainActor final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let finish: (UIImage?) -> Void
        init(_ finish: @escaping (UIImage?) -> Void) { self.finish = finish }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { finish(nil) }
        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey:Any]) {
            finish(info[.originalImage] as? UIImage)
        }
    }
}

private enum PhotoMethod: String, CaseIterable {
    case vision = "Gemini Vision"
    case embedding = "Gemini Embedding"
    case device = "Apple Vision"
}

struct LandmarkList: View {
    @ObservedObject var tracker: Tracker
    @Environment(\.dismiss) private var dismiss
    @State private var selected: Landmark?
    @State private var resetting = false
    @State private var notice: String?

    private var paid: [Landmark] {
        tracker.sites.filter { tracker.wallet.claimed.contains($0.id) }
    }

    var body: some View {
        NavigationStack {
            List {
                #if LANDMARK_OFFSITE_DEMO
                Section {
                    Toggle("위치 제한",isOn:$tracker.requiresLocation)
                } footer: {
                    Text(tracker.requiresLocation
                         ? "탐험 중 주황색 블록 안에서 인증할 수 있어요."
                         : "테스트용 · 현재 위치와 관계없이 촬영하고 보상을 받을 수 있어요.")
                }
                #endif
                Section("인증 \(paid.count) / \(tracker.sites.count)  ·  보유 \(tracker.wallet.balance) G") {
                    ForEach(tracker.sites) { site in
                        Button { selected = site } label: {
                            row(site)
                        }.buttonStyle(.plain)
                    }
                }
                #if LANDMARK_OFFSITE_DEMO
                Section {
                    Button("랜드마크 보상 초기화", role:.destructive) { resetting = true }
                        .disabled(paid.isEmpty)
                    if let notice { Text(notice).font(.footnote) }
                } footer: {
                    Text("롯데월드타워와 한림대 분수는 바로 인증할 수 있어요. 나머지 세 곳은 기준 사진을 먼저 등록해 주세요. Apple Vision으로 기기 안에서 비교해요.")
                }
                #endif
            }
            .scrollContentBackground(.hidden)
            .background(Color.panel)
            .navigationTitle("랜드마크")
            .toolbar { Button("닫기") { dismiss() } }
            .sheet(item:$selected) { site in LandmarkMission(tracker:tracker,initialSite:site) }
            #if LANDMARK_OFFSITE_DEMO
            .alert("인증 보상을 초기화할까요?",isPresented:$resetting) {
                Button("취소",role:.cancel) {}
                Button("초기화",role:.destructive) {
                    do {
                        notice = try tracker.resetLandmarks(Set(paid.map(\.id)))
                            ? "초기화했어요. 다시 인증할 수 있어요."
                            : "보상을 회수할 골드가 부족해요. 인증 기록을 유지했어요."
                    } catch { notice = "저장에 실패해 초기화하지 않았어요." }
                }
            } message: {
                Text("인증 \(paid.count)건을 지우고 \(paid.reduce(0) { $0 + $1.reward }) G를 회수해요. 기준 사진과 탐험 기록, 구매 내역은 유지돼요.")
            }
            #endif
        }.preferredColorScheme(.light).tint(Color.lime)
    }

    private func row(_ site: Landmark) -> some View {
        let done = tracker.wallet.claimed.contains(site.id)
        return HStack(spacing:12) {
            Image(systemName:done ? "checkmark.seal.fill" : "camera.fill")
                .foregroundStyle(done ? Color.lime : Color.amber)
            VStack(alignment:.leading,spacing:5) {
                Text(site.title).font(.headline)
                if let fix = tracker.landmarkFix {
                    Text(fix.cell(10) == site.cell ? "인증 블록 안" :
                            "촬영 지점까지 약 \(Int(site.distance(from:fix).rounded())) m")
                        .font(.caption).foregroundStyle(Color.muted)
                }
            }
            Spacer()
            Text(done ? "완료" : "+\(site.reward) G").foregroundStyle(Color.lime)
            Image(systemName:"chevron.right").font(.caption)
        }.contentShape(Rectangle()).padding(.vertical,6)
    }
}

private enum LocalReference {
    static func file(_ site: Landmark) throws -> URL {
        let fm = FileManager.default
        let base = try fm.url(for:.applicationSupportDirectory,in:.userDomainMask,
                              appropriateFor:nil,create:true)
        var folder = base.appendingPathComponent("LandmarkDemo",isDirectory:true)
        try fm.createDirectory(at:folder,withIntermediateDirectories:true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try folder.setResourceValues(values)
        return folder.appendingPathComponent(site.id + ".jpg")
    }
}

private struct LandmarkMission: View {
    @ObservedObject var tracker: Tracker
    let initialSite: Landmark
    private var site: Landmark {
        tracker.sites.first { $0.id == initialSite.id } ?? initialSite
    }
    @State private var enrolling = false
    @State private var confirmReplace = false
    @State private var confirmPosition = false
    @State private var result: PhotoResult?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var phase
    @State private var reference: UIImage?
    @State private var showingCamera = false
    @State private var leftBlock = false
    @State private var busy = false
    @State private var permissionDenied = false
    @State private var message: String?
    @State private var awarded = false
    @State private var method: PhotoMethod = .device
    private var useServer: Bool { method != .device }
    private var canCompare: Bool {
        #if LANDMARK_OFFSITE_DEMO
        return true
        #else
        return !claimed
        #endif
    }
    @State private var upload: Data?
    @State private var showConsent = false

    private var claimed: Bool { tracker.wallet.claimed.contains(site.id) }
    private var eligible: Bool { tracker.canVerifyLandmark(site) }
    private var locationHint: String {
        guard let p = tracker.landmarkFix else {
            return "탐험을 시작하고 도보 또는 정지 상태에서 GPS 오차가 30m 이내가 될 때까지 기다려 주세요."
        }
        if eligible { return "인증 블록에 도착했어요." }
        let meters = Int(hypot(p.x-site.position.x,p.y-site.position.y).rounded())
        return "촬영 지점까지 약 \(meters)m · 표시된 블록 안으로 이동해 주세요."
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment:.leading,spacing:16) {
                    HStack {
                        Text(site.title).font(.title3.bold())
                        Spacer()
                        Text("+\(site.reward) G").font(.headline).foregroundStyle(Color.amber)
                    }
                    if canCompare { methodPicker }
                    if let reference {
                        Image(uiImage:reference).resizable().scaledToFit()
                            .clipShape(RoundedRectangle(cornerRadius:20))
                            .accessibilityLabel("\(site.title) 기준 사진")
                    } else if site.reference.isEmpty {
                        Text("먼저 기준 사진을 찍어 이 iPhone에 저장하세요. 등록 후 새로 찍은 사진부터 비교하며, 등록만으로는 골드를 지급하지 않아요.")
                    } else {
                        Text("기준 사진을 불러오지 못했어요.").foregroundStyle(Color.amber)
                    }
                    if claimed {
                        Label(awarded ? "인증 성공 · \(site.reward)골드를 받았어요" : "이미 보상을 받은 장소예요",
                              systemImage:"checkmark.seal.fill").foregroundStyle(Color.lime)
                        Text("보유 골드  \(tracker.wallet.balance) G").font(.headline)
                    }
                    if canCompare {
                        if claimed {
                            Text("다시 비교할 수 있어요. 추가 골드는 지급되지 않아요.").font(.footnote)
                        }
                        if tracker.requiresLocation {
                            BlockDiagram(site:site,here:tracker.landmarkFix)
                            Label(locationHint,systemImage:eligible ? "checkmark.circle.fill" : "location.circle")
                                .foregroundStyle(eligible ? Color.lime : Color.paper)
                        } else {
                            Label("개발용 · 위치 제한 해제",systemImage:"location.slash.fill")
                                .foregroundStyle(Color.amber)
                        }
                        #if LANDMARK_OFFSITE_DEMO
                        if Landmark.jamsil.contains(where:{ $0.id == site.id }) {
                            Button("현재 GPS 위치로 촬영 블록 설정") { confirmPosition = true }
                                .disabled(busy || tracker.landmarkFix == nil)
                            Text("탐험 중 최초 지점 300m 안에서 조정할 수 있어요. 기준 사진은 그대로 유지돼요.").font(.caption)
                            if site.reference.isEmpty && reference != nil {
                                Button("기준 사진 다시 등록") { confirmReplace = true }
                                    .disabled(!eligible || busy)
                            }
                        }
                        #endif
                        Text(site.framing).font(.subheadline).foregroundStyle(Color.muted)
                        if let message { Text(message).foregroundStyle(Color.amber) }
                        if permissionDenied {
                            Button("카메라 권한 설정") {
                                if let url = URL(string:UIApplication.openSettingsURLString) { openURL(url) }
                            }.buttonStyle(WalkButton())
                        }
                        Button { start(register:reference == nil) } label: {
                            Label(busy ? "사진 비교 중…" : (reference == nil ? "기준 사진 등록" : "현장 사진 찍기"),systemImage:"camera.fill")
                        }.buttonStyle(WalkButton(primary:true))
                            .disabled(!eligible || busy || (reference == nil && !site.reference.isEmpty) || tracker.store == nil)
                        Text(useServer
                             ? "장소당 최초 1회 지급해요. 동의하면 사진을 시연 서버를 통해 Google Gemini로 전송해요. 얼굴이나 개인정보가 나오지 않게 찍어 주세요."
                             : "장소당 처음 한 번만 지급해요. 사진은 기기 안에서만 비교해요.")
                            .font(.footnote).foregroundStyle(Color.muted)
                    }
                    if let result {
                        VStack(alignment:.leading,spacing:8) {
                            Text("\(method.rawValue) · " + (result.matched ? "일치" : "불일치"))
                                .font(.headline).foregroundStyle(result.matched ? Color.lime : Color.amber)
                            Text(result.detail).font(.subheadline).monospacedDigit()
                        }.padding().frame(maxWidth:.infinity,alignment:.leading)
                            .background(Color.ink,in:RoundedRectangle(cornerRadius:16))
                    }
                    if site.id == Landmark.fountain.id { Text("위치 © OpenStreetMap contributors").font(.caption2).foregroundStyle(Color.muted) }
                }.padding(20)
            }
            .background(Color.panel.ignoresSafeArea())
            .navigationTitle("랜드마크 인증").navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("닫기") { dismiss() }.disabled(busy) }
        }
        .preferredColorScheme(.light).tint(Color.lime)
        .interactiveDismissDisabled(busy)
        .onAppear {
            if site.reference.isEmpty {
                if let url = try? LocalReference.file(site) { reference = UIImage(contentsOfFile:url.path) }
            } else if let url = Bundle.main.url(forResource:site.reference,withExtension:"webp") {
                reference = UIImage(contentsOfFile:url.path)
            }
        }
        .onChange(of:tracker.lastUpdate) {
            if showingCamera && !eligible { leftBlock = true }
        }
        .onChange(of:phase) {
            if phase == .background && showingCamera { leftBlock = true }
        }
        #if LANDMARK_OFFSITE_DEMO
        .alert("기준 사진을 교체할까요?",isPresented:$confirmReplace) {
            Button("취소",role:.cancel) {}
            Button("새 사진 찍기") { start(register:true) }
        }
        .alert("현재 블록을 촬영 지점으로 저장할까요?",isPresented:$confirmPosition) {
            Button("취소",role:.cancel) {}
            Button("저장") {
                if tracker.calibrate(site) != nil {
                    result = nil
                    message = "현재 위치를 촬영 블록으로 저장했어요."
                } else { message = "GPS를 확인하고 최초 촬영 지점 300m 안에서 다시 시도해 주세요." }
            }
        }
        #endif
        .alert("사진을 Gemini로 보낼까요?", isPresented:$showConsent) {
            Button("취소",role:.cancel) { upload = nil }
            Button("전송 및 비교") { sendPhoto() }
        } message: {
            Text((usingRender
                  ? "기준 사진과 현장 사진이 Render 시연 서버와 Google에 전송돼요. "
                  : "현장 사진이 Mac 시연 서버와 Google에 전송돼요. ") +
                 "무료 서비스에서는 Google이 사진을 제품 개선에 사용할 수 있어요. 개인정보가 포함된 사진은 보내지 마세요.")
        }
        .fullScreenCover(isPresented:$showingCamera,onDismiss:{
            if upload != nil { showConsent = true }
        }) {
            MissionCamera(finish:verify).ignoresSafeArea()
        }
    }

    private var usingRender: Bool { MissionServer.configured?.isRender == true }

    private var geminiUnavailable: String? {
        guard site.id == Landmark.fountain.id || site.id == "jamsil.tower" else {
            return "이 장소의 기준 사진은 iPhone에만 있어 Gemini 비교를 지원하지 않아요."
        }
        guard MissionServer.configured != nil else {
            return "Gemini는 시연 서버 설정이 필요해요. Local.xcconfig의 LANDMARK_HOST, LANDMARK_ACCESS, LANDMARK_PIN을 확인하고 Debug로 다시 빌드해 주세요."
        }
        return nil
    }

    private var methodPicker: some View {
        VStack(alignment:.leading,spacing:8) {
            HStack {
                Text("사진 비교 방식").font(.subheadline)
                Spacer()
                Picker("사진 비교 방식",selection:$method) {
                    ForEach(PhotoMethod.allCases,id:\.self) { option in
                        Text(option.rawValue).tag(option)
                            .disabled(option != .device && geminiUnavailable != nil)
                    }
                }.labelsHidden().pickerStyle(.menu)
                    .disabled(busy || showingCamera || upload != nil)
                    .onChange(of:method) { message = nil; result = nil; awarded = false }
            }
            if let reason = geminiUnavailable {
                Text(reason).font(.footnote).foregroundStyle(Color.muted)
            } else if useServer {
                Text(method == .vision
                     ? "Gemini가 기준 사진과 현장 사진에서 같은 랜드마크인지 판정해요."
                     : "두 사진의 특징을 비교해 코사인 유사도를 계산해요.")
                    .font(.footnote).foregroundStyle(Color.muted)
                Text(usingRender
                     ? "Render · 첫 요청은 서버가 시작되면서 약 1분 걸릴 수 있어요."
                     : "Mac에서 시연 서버를 실행하고 같은 Wi-Fi에 연결해 주세요.")
                    .font(.footnote).foregroundStyle(Color.amber)
            } else {
                Text("기기에서 비교해요. 위 메뉴에서 Gemini Vision과 Gemini Embedding도 선택할 수 있어요.")
                    .font(.footnote).foregroundStyle(Color.muted)
            }
        }
    }

    private func start(register: Bool) {
        guard eligible, canCompare, !busy, !showingCamera else { return }
        message = nil
        enrolling = register
        result = nil
        awarded = false
        guard UIImagePickerController.isSourceTypeAvailable(.camera),
              UIImagePickerController.isCameraDeviceAvailable(.rear) else {
            message = "후면 카메라가 있는 iPhone에서 인증해 주세요."
            return
        }
        Task { @MainActor in
            let allowed = await AVCaptureDevice.requestAccess(for:.video)
            permissionDenied = !allowed
            guard allowed, eligible, canCompare else { return }
            leftBlock = false
            showingCamera = true
        }
    }

    private func verify(_ image: UIImage?) {
        guard showingCamera else { return }
        showingCamera = false
        guard let image, canCompare, !busy else { return }
        guard !leftBlock else {
            message = "촬영이 중단됐어요. 다시 촬영해 주세요."
            return
        }
        guard eligible else {
            message = "촬영 중 위치를 확인하지 못했어요. 블록 안에서 다시 찍어 주세요."
            return
        }

        // Draw upright before cropping, including landscape captures with EXIF rotation.
        let scale = min(1,1024 / max(image.size.width,image.size.height,1))
        let size = CGSize(width:image.size.width*scale,height:image.size.height*scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        guard let photo = UIGraphicsImageRenderer(size:size,format:format).image(actions:{ _ in
            image.draw(in:CGRect(origin:.zero,size:size))
        }).cgImage else { message = "촬영한 사진을 읽을 수 없어요."; return }
        #if LANDMARK_OFFSITE_DEMO
        if enrolling && site.reference.isEmpty {
            do {
                guard let data = UIImage(cgImage:photo).jpegData(compressionQuality:0.9),
                      let saved = UIImage(data:data) else { throw PhotoCheck.Failure.unavailable }
                let file = try LocalReference.file(site)
                try data.write(to:file,options:[.atomic,.completeFileProtection])
                reference = saved
                message = "기준 사진을 저장했어요. 같은 구도로 한 번 더 촬영해 주세요."
            } catch { message = "기준 사진을 저장하지 못했어요." }
            return
        }
        #endif
        guard let target = reference?.cgImage else { message = "기준 사진을 읽을 수 없어요."; return }
        if useServer {
            guard let jpeg = UIImage(cgImage:photo).jpegData(compressionQuality:0.88) else {
                message = "사진을 변환하지 못했어요."
                return
            }
            upload = jpeg
            return
        }
        busy = true
        Task { @MainActor in
            defer { busy = false }
            let matches: PhotoResult
            let isFountain = site.id == Landmark.fountain.id
            do {
                matches = try await Task.detached(priority:.userInitiated) {
                    try PhotoCheck.matches(photo,reference:target,isFountain:isFountain)
                }.value
            } catch { message = "사진 분석에 실패했어요. 다시 시도해 주세요."; return }
            complete(matches)
        }
    }

    private func sendPhoto() {
        defer { upload = nil }
        guard let jpeg = upload, let server = MissionServer.configured,
              eligible, canCompare, !busy, phase == .active else {
            message = "인증을 계속할 수 없어요. 다시 촬영해 주세요."
            return
        }
        busy = true
        Task { @MainActor in
            defer { busy = false }
            do {
                let original = server.isRender ? reference?.jpegData(compressionQuality:0.92) : nil
                let result = try await server.compare(jpeg,original:original,site:site,method:method)
                complete(result)
            } catch let error as MissionServer.Failure {
                message = error.message
            } catch {
                message = server.isRender
                    ? "Render 서버에 연결할 수 없어요. 인터넷 연결을 확인하고 잠시 후 다시 시도해 주세요."
                    : "시연 서버에 연결할 수 없어요. 같은 Wi-Fi인지, 서버가 실행 중인지 확인해 주세요."
            }
        }
    }

    private func complete(_ comparison: PhotoResult) {
        result = comparison
        guard comparison.matched else {
            message = "기준 사진과 충분히 비슷하지 않아요. 각도와 거리를 맞춰 다시 찍어 주세요."
            return
        }
        if claimed {
            message = "\(method.rawValue) · 일치 판정 (이미 보상 받음)"
            return
        }
        do {
            awarded = try tracker.redeem(LandmarkMatch(site))
            if !awarded && !claimed { message = "위치를 다시 확인한 뒤 촬영해 주세요." }
        } catch { message = "보상을 저장하지 못했어요. 다시 시도해 주세요." }
    }
}

private struct MissionServer {
    let host: String
    let token: String
    let pin: String
    struct Failure: Error, Decodable { let message: String }
    private struct Decision: Decodable {
        let matched: Bool
        let verdict: String?
        let score: Double?
    }

    var isRender: Bool { host.hasSuffix(".onrender.com") }

    static var configured: MissionServer? {
        let info = Bundle.main.infoDictionary
        if let cloud = info?["LandmarkRenderHost"] as? String, !cloud.isEmpty {
            guard cloud.range(of:"^[a-z0-9][a-z0-9-]*[.]onrender[.]com$",options:.regularExpression) != nil,
                  let access = info?["LandmarkRenderAccess"] as? String, access.count == 64 else { return nil }
            return MissionServer(host:cloud,token:access,pin:"")
        }
        guard let host = info?["LandmarkHost"] as? String, host.hasSuffix(".local"),
              let token = info?["LandmarkAccess"] as? String, token.count == 64,
              let pin = info?["LandmarkPin"] as? String, pin.count == 64 else { return nil }
        return MissionServer(host:host,token:token,pin:pin)
    }

    func compare(_ jpeg: Data, original: Data?, site: Landmark, method: PhotoMethod) async throws -> PhotoResult {
        let action = method == .vision ? "verify-vision" : "verify"
        let authority = isRender ? host : host + ":8443"
        guard let url = URL(string:"https://\(authority)/demo/landmarks/\(site.id)/\(action)"),
              url.host == host else { throw URLError(.badURL) }
        let delegate = DemoTrust(host:host,pin:pin)
        let session = URLSession(configuration:.ephemeral,delegate:delegate,delegateQueue:nil)
        defer { session.finishTasksAndInvalidate() }
        var request = URLRequest(url:url,timeoutInterval:isRender ? 150 : 45)
        request.httpMethod = "POST"
        request.setValue("Bearer \(token)",forHTTPHeaderField:"Authorization")
        var payload = Data()
        if isRender {
            guard let original, !original.isEmpty, original.count <= 2 * 1024 * 1024 else {
                throw Failure(message:"기준 사진을 준비할 수 없어요.")
            }
            var length = UInt32(original.count).bigEndian
            withUnsafeBytes(of:&length) { payload.append(contentsOf:$0) }
            payload.append(original)
        }
        payload.append(jpeg)
        request.setValue(isRender ? "application/octet-stream" : "image/jpeg",forHTTPHeaderField:"Content-Type")
        let (body,response) = try await session.upload(for:request,from:payload)
        let status = (response as? HTTPURLResponse)?.statusCode
        if status == 404 {
            throw Failure(message:isRender ? "Render 배포 주소와 서버 버전을 확인해 주세요." : "Mac에서 최신 시연 서버를 다시 시작해 주세요.")
        }
        guard status == 200 else {
            throw (try? JSONDecoder().decode(Failure.self,from:body))
                ?? Failure(message:"서버가 사진을 처리하지 못했어요.")
        }
        guard let decision = try? JSONDecoder().decode(Decision.self,from:body) else {
            throw Failure(message:"사진 판정 결과를 읽을 수 없어요.")
        }
        if method == .vision {
            switch decision.verdict {
            case "MATCH" where decision.matched: break
            case "DIFFERENT" where !decision.matched: break
            case "UNCERTAIN":
                throw Failure(message:"판단하기 어려워요. 랜드마크의 특징이 잘 보이도록 다시 촬영해 주세요.")
            default: throw Failure(message:"Gemini Vision 판정 결과를 확인할 수 없어요.")
            }
        }
        let detail = decision.score.map { String(format:"코사인 유사도 %.3f",$0) }
            ?? "이 방식은 숫자 점수를 제공하지 않아요."
        return PhotoResult(matched:decision.matched,detail:detail)
    }
}

// Trust exactly the local demo certificate. Never follow a redirect with the image.
private final class DemoTrust: NSObject, URLSessionTaskDelegate {
    let host: String
    let pin: String
    init(host:String,pin:String) { self.host = host; self.pin = pin }

    func urlSession(_ session:URLSession,didReceive challenge:URLAuthenticationChallenge,
                    completionHandler:@escaping (URLSession.AuthChallengeDisposition,URLCredential?) -> Void) {
        if host.hasSuffix(".onrender.com") {
            completionHandler(.performDefaultHandling,nil)
            return
        }
        let space = challenge.protectionSpace
        guard space.authenticationMethod == NSURLAuthenticationMethodServerTrust,
              space.host.lowercased() == host.lowercased(), space.port == 8443,
              let trust = space.serverTrust,
              let chain = SecTrustCopyCertificateChain(trust) as? [SecCertificate],
              let leaf = chain.first else {
            completionHandler(.cancelAuthenticationChallenge,nil)
            return
        }
        let digest = SHA256.hash(data:SecCertificateCopyData(leaf) as Data)
        guard digest.map({ String(format:"%02x",$0) }).joined() == pin else {
            completionHandler(.cancelAuthenticationChallenge,nil)
            return
        }
        completionHandler(.useCredential,URLCredential(trust:trust))
    }

    func urlSession(_ session:URLSession,task:URLSessionTask,
                    willPerformHTTPRedirection response:HTTPURLResponse,newRequest request:URLRequest,
                    completionHandler:@escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}
