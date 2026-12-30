import SwiftUI

extension Color {
    static let ink = Color(red:245/255,green:247/255,blue:248/255)
    static let lime = Color(red:10/255,green:122/255,blue:74/255)
}

// Only confirmed walking cells cut holes in the fog.
struct Fog {
    static let opacity = 0.62
    let unlocked: Set<UInt64>
    let cells: [[Point]]
    init(_ ids: Set<UInt64> = []) {
        unlocked = ids.filter { getResolution($0) == 10 }
        cells = unlocked.map(Point.boundary)
    }
    func draw(_ g: CGContext, in rect: CGRect, grid: [[Point]], projectRing: ([Point]) -> [CGPoint]) {
        func polygon(_ points: [Point]) -> CGPath {
            let p = CGMutablePath()
            let vertices = projectRing(points)
            guard vertices.count >= 3, vertices.allSatisfy({ $0.x.isFinite && $0.y.isFinite }) else { return p }
            p.addLines(between: vertices)
            p.closeSubpath()
            return p
        }
        g.saveGState()
        g.beginTransparencyLayer(auxiliaryInfo:nil)
        g.setFillColor(UIColor(red:180/255,green:192/255,blue:203/255,alpha:CGFloat(Self.opacity)).cgColor)
        g.fill(rect)
        // Stroke once so shared edges don't get darker.
        g.setStrokeColor(UIColor(red:0.42,green:0.63,blue:0.72,alpha:0.26).cgColor)
        g.setLineWidth(1)
        g.setLineJoin(.round)
        for ring in grid {
            let path = polygon(ring)
            if path.boundingBox.intersects(rect) { g.addPath(path) }
        }
        g.strokePath()
        g.setBlendMode(.destinationOut)
        g.setFillColor(UIColor.white.cgColor)
        let paths = cells.map(polygon).filter { $0.boundingBox.intersects(rect) }
        for path in paths {
            g.addPath(path)
            g.fillPath()
        }
        g.setBlendMode(.normal)
        g.setStrokeColor(UIColor(red:10/255,green:122/255,blue:74/255,alpha:0.32).cgColor)
        g.setLineWidth(1.6)
        for path in paths { g.addPath(path); g.strokePath() }
        g.endTransparencyLayer()
        g.restoreGState()
    }
}

extension Color {
    static let paper = Color(red:23/255,green:32/255,blue:42/255)
    static let panel = Color(red:255/255,green:255/255,blue:255/255)
    static let raised = Color(red:235/255,green:238/255,blue:241/255)
    static let edge = Color(red:220/255,green:225/255,blue:230/255)
    static let muted = Color(red:95/255,green:107/255,blue:118/255)
    static let amber = Color(red:154/255,green:91/255,blue:0/255)
}

extension Font {
    static func walkNumber(_ size: CGFloat) -> Font {
        .custom("BarlowCondensed-Bold",size:size,relativeTo:.body)
    }
}

struct WalkButton: ButtonStyle {
    var primary = true
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduced
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.body.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.75)
            .frame(maxWidth:.infinity,minHeight:56)
            .foregroundStyle(primary ? Color.white : .paper)
            .background(primary ? Color.lime : .raised,in:RoundedRectangle(cornerRadius:16))
            .opacity(!enabled ? 0.52 : configuration.isPressed ? 0.72 : 1)
            .animation(reduced ? nil : .easeOut(duration:0.16),value:configuration.isPressed)
    }
}

// The portrait and the 3D head share a single front projection.
@MainActor private enum HachiArt {
    static let blue = UIColor(red:0.32,green:0.64,blue:0.99,alpha:1)
    static let ink = UIColor(red:0.045,green:0.05,blue:0.08,alpha:1)
    static func render(_ size: CGSize, _ draw: (CGContext) -> Void) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size:size,format:format).image { draw($0.cgContext) }
    }
    static let face = render(CGSize(width:768,height:600)) { g in
        g.scaleBy(x:768/288.0,y:600/225.0)
        g.setFillColor(UIColor.white.cgColor)
        g.fill(CGRect(x:0,y:0,width:288,height:225))
        g.setFillColor(blue.cgColor)
        g.move(to:.zero)
        g.addLine(to:CGPoint(x:288,y:0))
        g.addLine(to:CGPoint(x:288,y:78))
        g.addCurve(to:CGPoint(x:144,y:37),control1:CGPoint(x:228,y:77),control2:CGPoint(x:169,y:62))
        g.addCurve(to:CGPoint(x:0,y:78),control1:CGPoint(x:119,y:62),control2:CGPoint(x:60,y:77))
        g.fillPath()
        func oval(_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat,_ color:UIColor) {
            g.setFillColor(color.cgColor)
            g.fillEllipse(in:CGRect(x:x-w/2,y:y-h/2,width:w,height:h))
        }
        let pink = UIColor(red:1,green:0.66,blue:0.73,alpha:1)
        g.setLineCap(.round)
        for side:CGFloat in [-1,1] {
            let eye = 144+side*46, cheek = 144+side*74
            oval(eye,88,14,11,ink)
            oval(eye,122,38,40,ink)
            oval(eye,116,16,11,.white)
            oval(eye,129,14,7,.white)
            oval(eye,126,16,7,ink)
            oval(cheek,162,48,41,pink)
            g.setStrokeColor(UIColor(red:0.42,green:0.19,blue:0.27,alpha:1).cgColor)
            g.setLineWidth(4.5)
            for i in -1...1 {
                let x = cheek+CGFloat(i)*11
                g.move(to:CGPoint(x:x+2,y:155))
                g.addLine(to:CGPoint(x:x-3,y:168))
                g.strokePath()
            }
        }
        oval(144,164,30,35,ink)
        oval(144,164,15,19,pink)
        g.setStrokeColor(ink.cgColor)
        g.setLineWidth(8)
        g.move(to:CGPoint(x:124,y:147))
        g.addCurve(to:CGPoint(x:144,y:144),control1:CGPoint(x:132,y:160),control2:CGPoint(x:143,y:157))
        g.addCurve(to:CGPoint(x:164,y:147),control1:CGPoint(x:145,y:157),control2:CGPoint(x:156,y:160))
        g.strokePath()
        oval(144,144,11,10,ink)
        oval(144,190,17,10,ink)
    }
    static let portrait = render(CGSize(width:360,height:420)) { g in
        g.setFillColor(ink.cgColor)
        g.fillEllipse(in:CGRect(x:67,y:370,width:226,height:46))
        g.setStrokeColor(UIColor(Color.lime).cgColor)
        g.setLineWidth(8)
        g.strokeEllipse(in:CGRect(x:78,y:373,width:204,height:37))
        g.setShadow(offset:CGSize(width:0,height:3),blur:6,color:ink.withAlphaComponent(0.35).cgColor)
        g.setFillColor(UIColor.white.cgColor)
        for x in [137,193] { g.fillEllipse(in:CGRect(x:x,y:342,width:31,height:52)) }
        for x in [57,273] { g.fillEllipse(in:CGRect(x:x,y:250,width:30,height:61)) }
        g.fillEllipse(in:CGRect(x:86,y:189,width:188,height:178))
        g.setFillColor(blue.cgColor)
        for x in [66,206] {
            let p = UIBezierPath()
            p.move(to:CGPoint(x:x,y:119))
            p.addCurve(to:CGPoint(x:x+88,y:98),controlPoint1:CGPoint(x:x+1,y:6),controlPoint2:CGPoint(x:x+27,y:3))
            p.fill()
        }
        let rect = CGRect(x:36,y:55,width:288,height:225)
        g.fillEllipse(in:rect)
        g.addEllipse(in:rect)
        g.clip()
        face.draw(in:rect)
    }
}

struct Explorer: View {
    var body: some View {
        Image(uiImage:HachiArt.portrait).resizable().scaledToFit()
            .frame(width:64,height:64).offset(y:-23)
            .accessibilityLabel("하치와레 탐험가")
    }
}

// Offline development surface. The same H3 mask and GPS trail run without a map provider.
struct LocalGrid: UIViewRepresentable {
    var walker: Walker? = .hachi
    var trailStyle: TrailStyle = .lime
    let center: Point
    let fog: Fog?
    let wide: Bool
    let trail: [Point]
    let walking: Bool

    func makeUIView(context: Context) -> GridView {
        let view = GridView()
        view.attributionSize = .zero
        view.isOpaque = false
        view.backgroundColor = .clear
        return view
    }
    func updateUIView(_ view: GridView, context: Context) {
        view.origin = center
        view.scale = wide ? 0.72 : 2
        view.fog = fog
        view.update(trail,walking:walking,walker:walker,style:trailStyle)
        view.refresh()
    }
    final class GridView: TrackingOverlay {
        var origin = Point(0,0)
        var scale = 2.0
        override func project(_ p: Point) -> CGPoint {
            CGPoint(x:bounds.midX+(p.x-origin.x)*scale,y:bounds.midY-(p.y-origin.y)*scale)
        }
        override func coordinate(_ pixel: CGPoint) -> Point? {
            Point(origin.x+(pixel.x-bounds.midX)/scale,origin.y-(pixel.y-bounds.midY)/scale)
        }
        override func draw(_ rect:CGRect) {
            UIColor(red:0.72,green:0.86,blue:0.78,alpha:1).setFill()
            UIRectFill(rect)
            super.draw(rect)
        }
    }
}

import SceneKit

// A small transparent 3D viewport. Its ground origin follows the map projection.
struct WalkerPreview: UIViewRepresentable {
    let walker: Walker
    func makeUIView(context: Context) -> UIView {
        WalkerMarker(walker:walker, preview:true)
    }
    func updateUIView(_ view: UIView, context: Context) {}
}

@MainActor private final class WalkerMarker: SCNView {
    let walker: Walker
    private let preview: Bool
    private let bodyNode = SCNNode()
    private let tail = SCNNode()
    private var feet = [SCNNode]()
    private var walking = false
    private var facing: Float = 0
    private var arms = [SCNNode]()

    init(walker: Walker, preview: Bool = false) {
        self.walker = walker
        self.preview = preview
        super.init(frame:CGRect(x:0,y:0,width:94,height:94),options:nil)
        isOpaque = false
        backgroundColor = .clear
        isUserInteractionEnabled = false
        isAccessibilityElement = true
        accessibilityLabel = walker.title + " 탐험가"
        preferredFramesPerSecond = 24
        antialiasingMode = .multisampling2X
        let world = SCNScene()
        scene = world
        let root = world.rootNode
        let camera = SCNNode()
        camera.camera = SCNCamera()
        camera.camera?.usesOrthographicProjection = true
        camera.camera?.orthographicScale = 4.65
        camera.position = SCNVector3(0,5.6,9)
        camera.look(at:SCNVector3(0,1.80,0))
        root.addChildNode(camera)
        pointOfView = camera
        for type in [SCNLight.LightType.ambient,.directional] {
            let lamp = SCNNode()
            lamp.light = SCNLight()
            lamp.light?.type = type
            lamp.light?.intensity = type == .ambient ? 510 : 920
            lamp.position = SCNVector3(-4,7,5)
            lamp.look(at:SCNVector3Zero)
            root.addChildNode(lamp)
        }
        let ink = UIColor(red:0.065,green:0.095,blue:0.14,alpha:1)
        let lime = UIColor(red:0.71,green:0.98,blue:0.26,alpha:1)
        @discardableResult
        func part(_ parent:SCNNode,_ geometry:SCNGeometry,_ color:UIColor,
                  _ x:Float,_ y:Float,_ z:Float) -> SCNNode {
            let node = SCNNode(geometry:geometry)
            let material = SCNMaterial()
            material.diffuse.contents = color
            material.lightingModel = .lambert
            geometry.materials = [material]
            node.position = SCNVector3(x,y,z)
            parent.addChildNode(node)
            return node
        }
        let shadow = part(root,SCNCylinder(radius:1.02,height:0.025),ink.withAlphaComponent(0.42),0,0,0)
        shadow.geometry?.firstMaterial?.lightingModel = .constant
        part(root,SCNTorus(ringRadius:0.92,pipeRadius:0.052),lime,0,0.04,0)
        root.addChildNode(bodyNode)
        bodyNode.eulerAngles.y = facing
        if walker == .pikachu {
            buildPikachu()
        } else {
            buildCompanion(part:part,ink:ink)
        }
        refreshMotion()
        NotificationCenter.default.addObserver(self,selector:#selector(refreshMotion),
            name:UIAccessibility.reduceMotionStatusDidChangeNotification,object:nil)
    }

    private func buildCompanion(part: (SCNNode,SCNGeometry,UIColor,Float,Float,Float) -> SCNNode, ink: UIColor) {
        // A continuous rounded head with planar UVs. The rear coat has no facial features.
        let head = SCNNode()
        head.position = SCNVector3(0,2.37,0)
        head.eulerAngles.x = -0.24
        bodyNode.addChildNode(head)
        let coat: UIColor
        switch walker {
        case .pikachu: return
        case .hachi: coat = HachiArt.blue
        case .rabbit: coat = UIColor(red:1,green:0.64,blue:0.76,alpha:1)
        case .bear: coat = UIColor(red:0.69,green:0.40,blue:0.22,alpha:1)
        case .fox: coat = UIColor(red:1,green:0.44,blue:0.13,alpha:1)
        }
        let cream = UIColor(red:1,green:0.94,blue:0.81,alpha:1)
        if walker == .hachi {
            let rear = HachiArt.render(CGSize(width:64,height:128)) { g in
                g.setFillColor(HachiArt.blue.cgColor)
                g.fill(CGRect(x:0,y:0,width:64,height:128))
                g.setFillColor(UIColor.white.cgColor)
                g.move(to:CGPoint(x:0,y:44.4))
                g.addQuadCurve(to:CGPoint(x:64,y:44.4),control:CGPoint(x:32,y:136))
                g.addLine(to:CGPoint(x:64,y:128))
                g.addLine(to:CGPoint(x:0,y:128))
                g.fillPath()
            }
            for side:Float in [1,-1] {
                var vertices = [SCNVector3](), normals = [SCNVector3]()
                var uv = [CGPoint](), indices = [Int32]()
                for row in 0...40 {
                    let latitude = Float.pi*(Float(row)/40-0.5)
                    for col in 0...48 {
                        let angle = Float.pi*(Float(col)/48-0.5)
                        let x = cos(latitude)*sin(angle), y = sin(latitude)
                        let z = side*cos(latitude)*cos(angle)
                        vertices.append(SCNVector3(1.44*x,1.125*y,1.04*z))
                        normals.append(SCNVector3(x/1.44,y/1.125,z/1.04))
                        let u = side > 0 ? x : sin(angle)
                        uv.append(CGPoint(x:CGFloat(u+1)/2,y:CGFloat(1-y)/2))
                        if row < 40 && col < 48 {
                            let i = Int32(row*49+col)
                            if side > 0 { indices += [i,i+1,i+49,i+1,i+50,i+49] }
                            else { indices += [i,i+49,i+1,i+1,i+49,i+50] }
                        }
                    }
                }
                let mesh = SCNGeometry(sources:[SCNGeometrySource(vertices:vertices),
                    SCNGeometrySource(normals:normals),SCNGeometrySource(textureCoordinates:uv)],
                    elements:[SCNGeometryElement(indices:indices,primitiveType:.triangles)])
                let skin = part(head,mesh,.white,0,0,0).geometry?.firstMaterial
                skin?.diffuse.contents = side > 0 ? HachiArt.face : rear
                skin?.diffuse.mipFilter = .linear
            }
        } else {
            @discardableResult
            func oval(_ color: UIColor, _ x: Float, _ y: Float, _ z: Float,
                      _ w: Float, _ h: Float, _ depth: Float) -> SCNNode {
                let node = part(head,SCNSphere(radius:1),color,x,y,z)
                node.scale = SCNVector3(w,h,depth)
                return node
            }
            oval(coat,0,0,0,1.33,1.02,0.96)
            for side: Float in [-1,1] {
                switch walker {
                case .rabbit:
                    oval(coat,side*0.56,1.02,0,0.32,0.88,0.28).eulerAngles.z = -side*0.17
                    oval(cream,side*0.56,1.12,0.21,0.17,0.58,0.09).eulerAngles.z = -side*0.17
                case .bear:
                    oval(coat,side*0.91,0.72,0,0.46,0.46,0.31)
                    oval(cream,side*0.91,0.73,0.21,0.28,0.28,0.12)
                case .fox:
                    let ear = SCNCone(topRadius:0.03,bottomRadius:0.51,height:1.17)
                    part(head,ear,coat,side*0.86,0.93,0).eulerAngles.z = -side*0.24
                    oval(cream,side*0.63,-0.38,0.64,0.59,0.35,0.22)
                case .hachi, .pikachu: break
                }
                oval(ink,side*0.48,0.07,0.90,0.113,0.15,0.08)
                oval(.white,side*0.48-0.026,0.12,0.975,0.034,0.038,0.02)
                oval(.systemPink,side*0.76,-0.16,0.79,0.14,0.07,0.045)
            }
            oval(cream,0,-0.31,0.91,0.45,0.33,0.20)
            oval(ink,0,-0.20,1.10,0.14,0.10,0.065)
            oval(ink,0,-0.43,1.10,0.085,0.055,0.03)
            _ = part(bodyNode,SCNTorus(ringRadius:0.80,pipeRadius:0.14),
                 walker == .bear ? .systemYellow : .systemTeal,0,1.43,0)
        }
        let fur: UIColor = walker == .hachi ? .white : coat
        let torso = part(bodyNode,SCNSphere(radius:1),fur,0,1.13,0)
        torso.scale = SCNVector3(0.92,0.85,0.76)
        for s:Float in [-1,1] {
            if walker == .hachi {
                let outline = UIBezierPath()
                outline.move(to:CGPoint(x:-0.39,y:0))
                outline.addCurve(to:CGPoint(x:-0.12,y:0.80),
                                 controlPoint1:CGPoint(x:-0.40,y:0.27),controlPoint2:CGPoint(x:-0.24,y:0.70))
                outline.addQuadCurve(to:CGPoint(x:0.12,y:0.80),controlPoint:CGPoint(x:0,y:0.92))
                outline.addCurve(to:CGPoint(x:0.39,y:0),
                                 controlPoint1:CGPoint(x:0.24,y:0.70),controlPoint2:CGPoint(x:0.40,y:0.27))
                outline.close()
                let earShape = SCNShape(path:outline,extrusionDepth:0.45)
                earShape.chamferRadius = 0.085
                let ear = part(head,earShape,HachiArt.blue,s*0.77,0.55,-0.04)
                ear.eulerAngles.z = -s*0.34
            }
            let arm = part(bodyNode,SCNCapsule(capRadius:0.13,height:0.61),fur,s*1.025,1.09,0)
            arm.eulerAngles.z = s*0.48
            arms.append(arm)
            let foot = part(bodyNode,SCNCapsule(capRadius:0.16,height:0.48),fur,s*0.29,0.27,0.04)
            foot.eulerAngles.z = -s*0.12
            feet.append(foot)
        }
        bodyNode.addChildNode(tail)
        tail.position = SCNVector3(0,0.88,-0.58)
        if walker == .fox || walker == .hachi {
            part(tail,SCNCapsule(capRadius:walker == .fox ? 0.30 : 0.115,
                                 height:walker == .fox ? 0.88 : 0.68),coat,0,0.12,-0.29).eulerAngles.x = -1.15
        } else {
            _ = part(tail,SCNSphere(radius:0.29),cream,0,0,-0.30)
        }
    }

    private func buildPikachu() {
        let gold = UIColor(red:1,green:0.79,blue:0.075,alpha:1)
        let dark = UIColor(red:0.095,green:0.055,blue:0.045,alpha:1)
        let red = UIColor(red:0.99,green:0.11,blue:0.075,alpha:1)
        let brown = UIColor(red:0.47,green:0.21,blue:0.06,alpha:1)

        @discardableResult
        func node(_ parent: SCNNode, _ geometry: SCNGeometry, _ color: UIColor,
                  _ x: Float, _ y: Float, _ z: Float) -> SCNNode {
            let material = SCNMaterial()
            material.diffuse.contents = color
            material.lightingModel = .blinn
            material.specular.contents = UIColor(white:0.26,alpha:1)
            material.shininess = 0.42
            geometry.materials = [material]
            let result = SCNNode(geometry:geometry)
            result.position = SCNVector3(x,y,z)
            parent.addChildNode(result)
            return result
        }
        @discardableResult
        func oval(_ parent: SCNNode, _ color: UIColor, _ x: Float, _ y: Float, _ z: Float,
                  _ w: Float, _ h: Float, _ d: Float) -> SCNNode {
            let result = node(parent,SCNSphere(radius:1),color,x,y,z)
            result.scale = SCNVector3(w,h,d)
            return result
        }
        let head = SCNNode()
        head.position = SCNVector3(0,2.48,0.06)
        head.eulerAngles.x = -0.27
        bodyNode.addChildNode(head)
        oval(bodyNode,gold,0,1.29,0,1.01,1.13,0.85)
        oval(bodyNode,gold,0,1.80,0,0.89,0.85,0.76)
        oval(head,gold,0,0,0,1.03,0.99,0.92)
        oval(head,gold,0,-0.22,0.12,1.04,0.72,0.87)
        oval(head,dark,0,-0.06,0.989,0.052,0.032,0.029)
        for side: Float in [-1,1] {
            let ear = SCNNode()
            head.addChildNode(ear)
            ear.position = SCNVector3(side*0.56,0.61,0)
            ear.eulerAngles.z = -side*0.90
            ear.eulerAngles.x = -0.12
            let base = SCNCone(topRadius:0.184,bottomRadius:0.135,height:0.85)
            node(ear,base,gold,0,0.425,0).scale.z = 0.78
            oval(ear,gold,0,0.47,0,0.219,0.56,0.157)
            node(ear,SCNCone(topRadius:0.012,bottomRadius:0.19,height:0.52),
                 dark,0,1.10,0).scale.z = 0.80

            oval(head,dark,side*0.47,0.13,0.824,0.184,0.19,0.108)
            oval(head,.white,side*0.47+0.05,0.193,0.921,0.061,0.068,0.023)
            let cheek = oval(head,red,side*0.81,-0.27,0.665,0.24,0.25,0.092)
            cheek.eulerAngles.y = side*0.76
            let lip = node(head,SCNCapsule(capRadius:0.016,height:0.195),dark,
                           side*0.087,-0.267,0.985)
            lip.eulerAngles.z = .pi/2 - side*0.29
            oval(bodyNode,gold,side*0.59,0.87,0,0.52,0.62,0.68)
            let arm = oval(bodyNode,gold,side*0.65,1.29,0.64,0.237,0.51,0.24)
            arm.eulerAngles.z = -side*0.37
            arms.append(arm)
            let foot = SCNNode()
            foot.position = SCNVector3(side*0.64,0.27,0.04)
            bodyNode.addChildNode(foot)
            oval(foot,gold,0,-0.08,0.19,0.22,0.13,0.43)
            for finger in -1...1 {
                let x = Float(finger)*0.088
                oval(foot,gold,x,-0.096,0.53,0.061,0.079,0.14)
                oval(arm,gold,x*3.6,-0.90,0.24,0.19,0.16,0.34)
            }
            oval(bodyNode,brown,0,1.46+side*0.18,-0.735,0.66,0.083,0.12)
        }
        bodyNode.addChildNode(tail)
        tail.position = SCNVector3(0.46,0.68,-0.50)
        tail.eulerAngles.x = -0.32
        let path = UIBezierPath()
        path.move(to:.zero)
        for point in [CGPoint(x:0.58,y:0.48),CGPoint(x:0.31,y:0.62),
                      CGPoint(x:1.18,y:1.52),CGPoint(x:1.51,y:1.07),
                      CGPoint(x:0.80,y:0.63),CGPoint(x:1.02,y:0.45),CGPoint(x:0.11,y:-0.11)] {
            path.addLine(to:point)
        }
        path.close()
        let bolt = SCNShape(path:path,extrusionDepth:0.12)
        bolt.chamferRadius = 0.025
        node(tail,bolt,gold,0,0,0)
        oval(tail,brown,0.19,0.10,0,0.11,0.34,0.09).eulerAngles.z = -0.98
    }
    required init?(coder:NSCoder) { fatalError() }

    func update(walking value:Bool) {
        guard walking != value else { return }
        walking = value
        refreshMotion()
    }

    func face(dx:CGFloat,dy:CGFloat) {
        let angle = Float(atan2(dx,dy))
        let delta = atan2(sin(angle-facing),cos(angle-facing))
        guard abs(delta) > 0.09 else { return }
        facing += delta
        SCNTransaction.begin()
        SCNTransaction.animationDuration = UIAccessibility.isReduceMotionEnabled ? 0 : 0.18
        bodyNode.eulerAngles.y = facing
        SCNTransaction.commit()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        refreshMotion()
    }
    override var isHidden: Bool {
        didSet { if oldValue != isHidden { refreshMotion() } }
    }
    @objc private func refreshMotion() {
        for node in feet + arms + [tail,bodyNode] { node.removeAllActions() }
        bodyNode.position.y = 0
        tail.eulerAngles.y = 0
        for foot in feet { foot.position.z = 0.04; foot.position.y = 0.27 }
        for arm in arms { arm.eulerAngles.x = 0 }
        isPlaying = !preview && window != nil && !isHidden && !UIAccessibility.isReduceMotionEnabled
        guard isPlaying else { return }
        guard walking else {
            let breath = SCNAction.moveBy(x:0,y:0.035,z:0,duration:1.35)
            breath.timingMode = .easeInEaseOut
            bodyNode.runAction(.repeatForever(.sequence([breath,breath.reversed()])))
            return
        }
        for (index,foot) in feet.enumerated() {
            let swing = SCNAction.rotateBy(x:index == 0 ? 0.52 : -0.52,y:0,z:0,duration:0.16)
            arms[index].runAction(.repeatForever(.sequence([swing,swing.reversed(),swing.reversed(),swing])))
            let step = SCNAction.moveBy(x:0,y:0,z:index == 0 ? 0.24 : -0.24,duration:0.16)
            foot.runAction(.repeatForever(.sequence([step,step.reversed(),step.reversed(),step])))
        }
        let hop = SCNAction.moveBy(x:0,y:0.09,z:0,duration:0.16)
        bodyNode.runAction(.repeatForever(.sequence([hop,hop.reversed()])))
        let wag = SCNAction.rotateBy(x:0,y:0.32,z:0,duration:0.32)
        tail.runAction(.repeatForever(.sequence([wag,wag.reversed()])))
    }
}

// Each heart floats relative to its geographic anchor, even while the map pans.
@MainActor private final class TrailHeart: UIView {
    let origin: Point
    private let icon = UIImageView(image:UIImage(systemName:"heart.fill"))

    init(origin: Point) {
        self.origin = origin
        super.init(frame:.zero)
        isUserInteractionEnabled = false
        accessibilityElementsHidden = true
        let size = CGFloat.random(in:10...17)
        icon.bounds.size = CGSize(width:size,height:size)
        icon.contentMode = .scaleAspectFit
        icon.tintColor = UIColor(red:1,green:CGFloat.random(in:0.20...0.55),blue:0.68,alpha:1)
        icon.layer.shadowColor = UIColor.white.cgColor
        icon.layer.shadowRadius = 2
        icon.layer.shadowOpacity = 0.9
        icon.layer.shadowOffset = .zero
        icon.alpha = 0
        icon.transform = CGAffineTransform(scaleX:0.35,y:0.35)
        addSubview(icon)
    }

    required init?(coder:NSCoder) { fatalError() }

    func floatUp() {
        let drift = CGFloat.random(in:10...24) * (Bool.random() ? 1 : -1)
        let height = CGFloat.random(in:38...65)
        UIView.animateKeyframes(withDuration:Double.random(in:1.25...1.7),delay:0,options:[.calculationModeCubic]) {
            UIView.addKeyframe(withRelativeStartTime:0,relativeDuration:0.2) {
                self.icon.alpha = 1
                self.icon.center = CGPoint(x:drift*0.45,y:-height*0.25)
                self.icon.transform = CGAffineTransform(rotationAngle:drift*0.012)
            }
            UIView.addKeyframe(withRelativeStartTime:0.2,relativeDuration:0.38) {
                self.icon.center = CGPoint(x:-drift*0.25,y:-height*0.62)
                self.icon.transform = CGAffineTransform(rotationAngle:-drift*0.01)
            }
            UIView.addKeyframe(withRelativeStartTime:0.58,relativeDuration:0.42) {
                self.icon.center = CGPoint(x:drift,y:-height)
                self.icon.alpha = 0
                self.icon.transform = CGAffineTransform(scaleX:0.65,y:0.65)
            }
        } completion: { _ in self.removeFromSuperview() }
    }
}

// The outer view follows the trail. Only the inner sprite hovers and flaps.
@MainActor private final class TrailBee: UIView {
    private static let bodyImage = UIGraphicsImageRenderer(size:CGSize(width:24,height:18)).image { _ in
        let brown = UIColor(red:0.22,green:0.12,blue:0.06,alpha:1)
        func oval(_ rect: CGRect, _ color: UIColor) {
            color.setFill()
            UIBezierPath(ovalIn:rect).fill()
        }
        oval(CGRect(x:0,y:7,width:7,height:4),brown)
        let body = UIBezierPath(ovalIn:CGRect(x:2,y:2,width:21,height:14))
        UIColor(red:1,green:0.79,blue:0.07,alpha:1).setFill()
        body.fill()
        brown.setStroke()
        body.lineWidth = 1.4
        body.stroke()
        body.addClip()
        for x: CGFloat in [8,13] {
            let stripe = UIBezierPath()
            stripe.move(to:CGPoint(x:x,y:1))
            stripe.addQuadCurve(to:CGPoint(x:x,y:17),controlPoint:CGPoint(x:x-4,y:8))
            stripe.lineWidth = 2.8
            stripe.stroke()
        }
        oval(CGRect(x:17,y:6,width:3,height:3.5),brown)
        oval(CGRect(x:16,y:10,width:4,height:2.5),.systemPink)
    }

    private let sprite = UIView()
    let distance: CGFloat

    init(index: Int) {
        distance = 28 + CGFloat(index)*35
        super.init(frame:.zero)
        isUserInteractionEnabled = false
        accessibilityElementsHidden = true
        addSubview(sprite)
        let size = 0.50 * (1 - CGFloat(index)*0.1)
        sprite.layer.shadowColor = UIColor.black.cgColor
        sprite.layer.shadowOpacity = 0.3
        sprite.layer.shadowRadius = 1.5
        sprite.layer.shadowOffset = CGSize(width:0,height:1)
        for side: CGFloat in [-1,1] {
            let wing = CALayer()
            wing.bounds = CGRect(x:0,y:0,width:8,height:12)
            wing.cornerRadius = 4
            wing.anchorPoint = CGPoint(x:0.5,y:1)
            wing.position = CGPoint(x:-1,y:-3)
            wing.backgroundColor = UIColor(white:1,alpha:0.93).cgColor
            wing.borderColor = UIColor.systemCyan.withAlphaComponent(0.7).cgColor
            wing.borderWidth = 0.8
            sprite.layer.addSublayer(wing)
            let flap = CABasicAnimation(keyPath:"transform.rotation.z")
            flap.fromValue = side*0.3
            flap.toValue = side*1.35
            flap.duration = 0.065 + Double(index)*0.008
            flap.autoreverses = true
            flap.repeatCount = .infinity
            wing.add(flap,forKey:"flap")
        }
        let body = UIImageView(image:Self.bodyImage)
        body.center = .zero
        sprite.addSubview(body)
        sprite.transform = CGAffineTransform(scaleX:size,y:size)
        let sway = CAKeyframeAnimation(keyPath:"position")
        let side: CGFloat = index == 1 ? -1 : 1
        let offsets: [CGPoint] = [CGPoint(x:0,y:-13),CGPoint(x:15*side,y:-24),
                                  CGPoint(x:5*side,y:-32),CGPoint(x:-12*side,y:-18),
                                  CGPoint(x:0,y:-13)]
        sway.values = offsets.map { NSValue(cgPoint:$0) }
        sway.calculationMode = .cubic
        sway.duration = 1.65 + Double(index)*0.31
        sway.repeatCount = .infinity
        sprite.layer.add(sway,forKey:"hover")
    }
    required init?(coder:NSCoder) { fatalError() }

    func follow(_ point: CGPoint, toward target: CGPoint) {
        isHidden = false
        let dx = target.x-point.x
        if abs(dx) > 2 {
            transform = CGAffineTransform(scaleX:dx < 0 ? -1 : 1,y:1)
        }
        center = point
    }
}

// The same map projection positions the fog, temporary GPS trail and explorer.
class TrackingOverlay: UIView {
    // Keep attribution readable without exposing a full-width strip of unvisited map.
    var attributionSize = CGSize(width:128,height:40)
    var fog: Fog?
    private var grid = WalkGrid()
    func coordinate(_ pixel: CGPoint) -> Point? { nil }
    private var trail: [Point] = []
    private var marker: WalkerMarker?
    private var moving = false
    func project(_ p: Point) -> CGPoint { .zero }
    func groundClip() -> GroundClip? { nil }
    private var style: TrailStyle = .lime
    private var heartTask: Task<Void,Never>?

    private var bees: [TrailBee] = []
    private var sparks: CAEmitterLayer?

    private func syncSparks() {
        guard style == .sparks, window != nil, !isHidden, trail.count > 1,
              !UIAccessibility.isReduceMotionEnabled, let marker else {
            sparks?.removeFromSuperlayer()
            sparks = nil
            return
        }
        guard moving else {
            sparks?.birthRate = 0
            return
        }
        guard sparks == nil else { setNeedsLayout(); return }
        let emitter = CAEmitterLayer()
        emitter.birthRate = 0
        emitter.emitterShape = .point
        emitter.emitterCells = [true,false].map { bolt in
            let cell = CAEmitterCell()
            let renderer = UIGraphicsImageRenderer(size:CGSize(width:18,height:18))
            let texture = renderer.image { context in
                let g = context.cgContext
                let color: UIColor = bolt ? .systemYellow : .cyan
                g.setShadow(offset:.zero,blur:3,color:color.cgColor)
                g.setStrokeColor(color.cgColor)
                g.setLineCap(.round)
                g.setLineJoin(.round)
                let path = UIBezierPath()
                path.move(to:CGPoint(x:bolt ? 6 : 9,y:15))
                if bolt {
                    path.addLine(to:CGPoint(x:11,y:8))
                    path.addLine(to:CGPoint(x:7,y:10))
                }
                path.addLine(to:CGPoint(x:bolt ? 12 : 9,y:3))
                g.setLineWidth(3.6)
                g.addPath(path.cgPath)
                g.strokePath()
                g.setStrokeColor(UIColor.white.cgColor)
                g.setLineWidth(1.35)
                g.addPath(path.cgPath)
                g.strokePath()
            }
            cell.contents = texture.cgImage
            cell.contentsScale = texture.scale
            cell.birthRate = bolt ? 11 : 19
            cell.lifetime = bolt ? 0.70 : 0.53
            cell.lifetimeRange = 0.07
            cell.emissionLongitude = -.pi / 2
            cell.emissionRange = .pi * 0.16
            cell.velocity = bolt ? 94 : 120
            cell.velocityRange = 15
            cell.scale = bolt ? 1.05 : 0.59
            cell.scaleRange = 0.17
            cell.scaleSpeed = -0.74
            cell.alphaSpeed = bolt ? -1.43 : -1.89
            cell.spinRange = 0.9
            cell.yAcceleration = 42
            return cell
        }
        layer.insertSublayer(emitter,below:marker.layer)
        sparks = emitter
        setNeedsLayout()
    }

    private var sparkSide: CGFloat = 1

    private func placeSparks(behind current: Point, target: CGPoint) {
        guard let sparks else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        guard moving, bounds.contains(target),
              let anchor = trailPoint(behind:current,distance:19,allowShort:true) else {
            sparks.birthRate = 0
            return
        }
        let from = project(anchor)
        guard bounds.contains(from) else { sparks.birthRate = 0; return }
        // Tilt the upward-facing sprite back along the trail. Keep the same
        // side during nearly vertical travel so GPS jitter doesn't flip it.
        let dx = from.x - target.x
        let dy = from.y - target.y
        if abs(dx) > 4 { sparkSide = dx > 0 ? 1 : -1 }
        let rear = atan2(dy, dx)
        let angle = rear + .pi / 2 - sparkSide * .pi / 4
        sparks.setAffineTransform(CGAffineTransform(rotationAngle:angle))
        sparks.position = CGPoint(x:from.x,y:from.y-18)
        sparks.birthRate = 1
    }

    private func syncEffects() {
        syncSparks()
        let fly = style == .bees && moving && trail.count > 1 && window != nil &&
            !isHidden && !UIAccessibility.isReduceMotionEnabled
        if fly && bees.isEmpty, let marker {
            for index in 0..<3 {
                let bee = TrailBee(index:index)
                bee.isHidden = true
                insertSubview(bee,belowSubview:marker)
                bees.append(bee)
            }
            setNeedsLayout()
        } else if !fly && !bees.isEmpty {
            let leaving = bees
            bees.removeAll()
            if style == .bees && !moving && window != nil && !UIAccessibility.isReduceMotionEnabled {
                UIView.animate(withDuration:0.35) {
                    leaving.forEach { $0.alpha = 0 }
                } completion: { _ in leaving.forEach { $0.removeFromSuperview() } }
            } else {
                leaving.forEach { $0.removeFromSuperview() }
            }
        }
        let visible = window != nil && !isHidden && trail.count > 1 &&
            style == .hearts && !UIAccessibility.isReduceMotionEnabled
        guard visible && moving else {
            heartTask?.cancel()
            heartTask = nil
            if !visible {
                for case let heart as TrailHeart in subviews { heart.removeFromSuperview() }
            }
            return
        }
        guard heartTask == nil else { return }
        heartTask = Task { @MainActor [weak self] in
            while !Task.isCancelled, self != nil {
                self?.emitHeart()
                do { try await Task.sleep(for:.milliseconds(320)) } catch { return }
            }
        }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        NotificationCenter.default.removeObserver(self,name:UIAccessibility.reduceMotionStatusDidChangeNotification,object:nil)
        if window != nil {
            NotificationCenter.default.addObserver(self,selector:#selector(motionPreferenceChanged),
                name:UIAccessibility.reduceMotionStatusDidChangeNotification,object:nil)
        }
        syncEffects()
    }

    @objc private func motionPreferenceChanged() { syncEffects() }

    private func emitHeart() {
        guard let current = trail.last, let marker, !bounds.isEmpty,
              window?.windowScene?.activationState == .foregroundActive else { return }
        guard let anchor = trailPoint(behind:current,distance:CGFloat.random(in:22...140),allowShort:true) else { return }
        let point = project(anchor)
        guard bounds.contains(point) else { return }
        let heart = TrailHeart(origin:anchor)
        heart.center = point
        insertSubview(heart,belowSubview:marker)
        heart.floatUp()
    }

    private func trailPoint(behind current: Point, distance wanted: CGFloat, allowShort: Bool) -> Point? {
        var end = current
        var pixel = project(end)
        var length: CGFloat = 0
        var anchor: Point?
        for start in trail.dropLast().reversed() {
            let from = project(start)
            let span = hypot(from.x-pixel.x,from.y-pixel.y)
            guard span.isFinite else { break }
            if span > 0 && length + span >= wanted {
                let t = Double((wanted-length)/span)
                anchor = Point(end.x+(start.x-end.x)*t,end.y+(start.y-end.y)*t)
                break
            }
            length += span
            if allowShort && length >= 8 { anchor = start }
            end = start
            pixel = from
        }
        return anchor
    }

    func update(_ points: [Point], walking: Bool, walker: Walker? = .hachi, style: TrailStyle = .lime) {
        self.style = style
        trail = points
        moving = walking
        defer { refresh() }
        guard let walker else {
            marker?.removeFromSuperview()
            marker = nil
            syncEffects()
            return
        }
        if marker?.walker != walker {
            marker?.removeFromSuperview()
            marker = WalkerMarker(walker:walker)
        }
        guard let player = marker else { return }
        player.update(walking:walking)
        if player.superview == nil {
            player.backgroundColor = .clear
            addSubview(player)
        }
        player.isHidden = points.isEmpty
        syncEffects()
    }
    func refresh() {
        setNeedsDisplay()
        setNeedsLayout()
    }
    override func layoutSubviews() {
        super.layoutSubviews()
        for case let heart as TrailHeart in subviews {
            let point = project(heart.origin)
            heart.isHidden = !point.x.isFinite || !point.y.isFinite || !bounds.contains(point)
            if !heart.isHidden { heart.center = point }
        }
        if let player = marker, let current = trail.last {
            let target = project(current)
            placeSparks(behind:current,target:target)
            for bee in bees {
                guard target.x.isFinite, target.y.isFinite,
                      let anchor = trailPoint(behind:current,distance:bee.distance,allowShort:bee === bees.first) else {
                    bee.isHidden = true
                    continue
                }
                let pixel = project(anchor)
                guard bounds.contains(pixel) else { bee.isHidden = true; continue }
                bee.follow(pixel,toward:target)
            }
            player.isHidden = !target.x.isFinite || !target.y.isFinite ||
                !bounds.insetBy(dx:-64,dy:-64).contains(target)
            if !player.isHidden {
                player.center = CGPoint(x:target.x,y:target.y-33)
                if moving, let previous = trail.dropLast().reversed().first(where:{
                    hypot($0.x-current.x,$0.y-current.y) >= 4
                }) {
                    let from = project(previous)
                    if from.x.isFinite && from.y.isFinite {
                        player.face(dx:target.x-from.x,dy:target.y-from.y)
                    }
                }
            }
        }
    }
    override func draw(_ rect: CGRect) {
        guard let g = UIGraphicsGetCurrentContext() else { return }
        let area = bounds
        guard !area.isEmpty else { return }
        let mask = UIBezierPath(rect:area)
        if attributionSize != .zero {
            let attribution = CGRect(x:area.minX, y:area.maxY-attributionSize.height,
                                     width:attributionSize.width, height:attributionSize.height)
            mask.append(UIBezierPath(roundedRect:attribution,byRoundingCorners:.topRight,
                                     cornerRadii:CGSize(width:12,height:12)))
            g.addPath(mask.cgPath)
            g.clip(using:.evenOdd)
        }
        if let fog {
            var rings = [[Point]]()
            if let center = coordinate(CGPoint(x:area.midX,y:area.midY)) {
                let corners = [CGPoint(x:area.minX,y:area.minY),CGPoint(x:area.maxX,y:area.minY),
                               CGPoint(x:area.maxX,y:area.maxY),CGPoint(x:area.minX,y:area.maxY)]
                rings = grid.visible(center:center,corners:corners.compactMap(coordinate))
            }
            let clip = groundClip()
            fog.draw(g,in:bounds,grid:rings) { ring in
                clip?.polygon(ring) ?? ring.map(project)
            }
        }
        defer {
            if marker == nil, let current = trail.last {
                let p = project(current)
                if p.x.isFinite && p.y.isFinite && bounds.contains(p) {
                    let green = UIColor(Color.lime)
                    for (radius, color) in [(CGFloat(21),green.withAlphaComponent(0.15)),(10,UIColor.white),(7,green)] {
                        g.setFillColor(color.cgColor)
                        g.fillEllipse(in:CGRect(origin:p,size:.zero).insetBy(dx:-radius,dy:-radius))
                    }
                }
            }
        }
        guard trail.count > 1 else { return }
        let line = CGMutablePath()
        var connected = false
        for p in trail {
            let v = project(p)
            guard v.x.isFinite && v.y.isFinite else { connected = false; continue }
            if connected { line.addLine(to:v) } else { line.move(to:v) }
            connected = true
        }
        g.setLineCap(.round)
        g.setLineJoin(.round)
        func stroke(_ color: UIColor, _ width: CGFloat) {
            g.setStrokeColor(color.cgColor)
            g.setLineWidth(width)
            g.addPath(line)
            g.strokePath()
        }
        switch style {
        case .lime:
            stroke(UIColor.white.withAlphaComponent(0.94),7)
            stroke(marker == nil ? UIColor(Color.lime) : UIColor(red:0.76,green:1,blue:0.46,alpha:1),4)
        case .sparks:
            stroke(UIColor(red:0.13,green:0.12,blue:0.39,alpha:0.72),8)
            stroke(UIColor(red:0.18,green:0.81,blue:1,alpha:1),5.5)
            stroke(UIColor(red:1,green:0.91,blue:0.15,alpha:1),3.5)
            stroke(UIColor.white.withAlphaComponent(0.88),1)
        case .bees:
            stroke(UIColor(red:0.44,green:0.24,blue:0.01,alpha:0.65),7.5)
            stroke(UIColor(red:1,green:0.80,blue:0.02,alpha:1),5)
            stroke(UIColor(red:1,green:0.97,blue:0.54,alpha:1),1.6)
        case .hearts:
            stroke(UIColor(red:0.50,green:0.04,blue:0.26,alpha:0.40),7)
            stroke(UIColor(red:1,green:0.22,blue:0.57,alpha:1),4.5)
            stroke(UIColor(red:1,green:0.74,blue:0.88,alpha:1),1.5)
        }
    }
}

// North in screen coordinates is the inverse of the camera's clockwise heading.
final class MapCompass: UIButton {
    private let dial = UIImageView()
    func install(in surface: UIView, reset: @escaping () -> Void) {
        surface.addSubview(self)
        translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant:48),
            heightAnchor.constraint(equalToConstant:48),
            trailingAnchor.constraint(equalTo:surface.trailingAnchor,constant:-16),
            topAnchor.constraint(equalTo:surface.safeAreaLayoutGuide.topAnchor,constant:16)
        ])
        backgroundColor = .white
        layer.cornerRadius = 24
        layer.borderColor = UIColor(Color.paper).withAlphaComponent(0.14).cgColor
        layer.borderWidth = 1
        layer.shadowOpacity = 0.13
        layer.shadowRadius = 4
        layer.shadowOffset = CGSize(width:0,height:2)
        accessibilityLabel = "나침반"
        accessibilityHint = "지도의 북쪽을 위로 맞춥니다"
        addAction(UIAction { _ in reset() }, for:.touchUpInside)
        dial.frame = CGRect(x:0,y:0,width:48,height:48)
        dial.image = UIGraphicsImageRenderer(size:dial.bounds.size).image { context in
            let g = context.cgContext
            g.translateBy(x:24,y:24)
            for i in 0..<24 {
                if i != 0 {
                    g.setFillColor(UIColor(Color.paper).withAlphaComponent(i%6 == 0 ? 0.9 : 0.35).cgColor)
                    g.fill(CGRect(x:-0.55,y:-21,width:1.1,height:i%6 == 0 ? 4 : 2))
                }
                g.rotate(by:.pi/12)
            }
            let label = NSAttributedString(string:"N",attributes:[
                .font:UIFont.systemFont(ofSize:10,weight:.heavy),.foregroundColor:UIColor.systemRed])
            label.draw(at:CGPoint(x:-label.size().width/2,y:-22))
            for color in [UIColor.systemRed,UIColor(Color.paper)] {
                g.setFillColor(color.cgColor)
                g.addLines(between:[CGPoint(x:-5,y:0),CGPoint(x:0,y:-11),CGPoint(x:5,y:0)])
                g.fillPath()
                g.rotate(by:.pi)
            }
        }
        addSubview(dial)
    }
    func update(_ heading: Double) {
        guard heading.isFinite else { return }
        dial.transform = CGAffineTransform(rotationAngle:-heading * .pi / 180)
        accessibilityValue = "지도 방향 \(Int(heading.rounded()) % 360)도"
    }
}
