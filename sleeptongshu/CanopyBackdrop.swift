import SwiftUI

/// Ambient movement runs on Core Animation, independently of SwiftData and chart updates.
struct CanopyBackdrop: View {
    @Environment(\.canopyRevision) private var revision
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.canopyForceStill) private var forceStill
    private var reduceMotion: Bool { systemReduceMotion || forceStill }
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var scheme
    @State private var visible = false
    var body: some View {
        let _ = revision
        CanopyAmbientLayer(palette: CanopyTheme.palette, night: scheme == .dark,
                           moving: visible && !reduceMotion && scenePhase == .active && !ProcessInfo.processInfo.isLowPowerModeEnabled && !ProcessInfo.processInfo.arguments.contains("-ui-testing"))
            .background(SleepPalette.background).ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true)
            .onAppear { visible = true }.onDisappear { visible = false }
    }
}

private struct CanopyAmbientLayer: UIViewRepresentable {
    let palette: CanopyPalette
    let night: Bool
    let moving: Bool
    func makeUIView(context: Context) -> AmbientView { AmbientView() }
    func updateUIView(_ view: AmbientView, context: Context) { view.configure(palette: palette, night: night, moving: moving) }
    final class AmbientView: UIView {
        private var signature = ""
        private let lights = (0..<3).map { _ in CAGradientLayer() }
        override init(frame: CGRect) {
            super.init(frame: frame); isUserInteractionEnabled = false; clipsToBounds = true
            for light in lights { light.type = .radial; light.startPoint = CGPoint(x: 0.5,y: 0.5); light.endPoint = CGPoint(x: 1,y: 1); layer.addSublayer(light) }
        }
        required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
        func configure(palette: CanopyPalette, night: Bool, moving: Bool) {
            let next = "\(palette.id)|\(night)|\(moving)"
            guard next != signature else { return }; signature = next
            let p = palette.pigments
            for (i, light) in lights.enumerated() {
                light.colors = [p[[0,2,3][i]].uiColor.withAlphaComponent(night ? 0.14 : 0.18).cgColor, p[4].uiColor.withAlphaComponent(0).cgColor]
                light.removeAllAnimations()
                if moving {
                    let movement = CABasicAnimation(keyPath: "transform")
                    movement.fromValue = CATransform3DIdentity
                    movement.toValue = CATransform3DConcat(CATransform3DMakeTranslation(i == 1 ? -24 : 24, -30, 0), CATransform3DMakeScale(1.15, 1.15, 1))
                    movement.duration = 12 + Double(i) * 2; movement.autoreverses = true; movement.repeatCount = .infinity
                    movement.timeOffset = Double(i) * 4; movement.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                    light.add(movement, forKey: "canopy.drift")
                }
            }
            setNeedsLayout()
        }
        override func layoutSubviews() {
            super.layoutSubviews()
            CATransaction.begin(); CATransaction.setDisableActions(true)
            let side = max(bounds.width, bounds.height) * 1.15
            for (i, light) in lights.enumerated() {
                light.frame = CGRect(x: bounds.width * [0.0,0.7,0.25][i] - side/2,
                                     y: bounds.height * [0.05,0.45,0.95][i] - side/2, width: side, height: side)
            }
            CATransaction.commit()
        }
    }
}

struct CanopyCardSurface: View {
    @Environment(\.canopyRevision) private var revision
    var tint: Color = SleepPalette.teal
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    var body: some View {
        let _ = revision
        let texture = CanopyTheme.texture
        let shape = RoundedRectangle(cornerRadius: SleepPalette.Layout.radius)
        ZStack {
            if texture != .standard && !reduceTransparency {
                shape.fill(texture == .frost ? .regularMaterial : .ultraThinMaterial)
            }
            // Text contrast is checked against both extrema of this material tint floor.
            shape.fill(SleepPalette.surface.opacity(reduceTransparency ? 1 : texture.pigmentOpacity))
            shape.fill(LinearGradient(colors: [tint.opacity(0.035), .clear], startPoint: .topLeading, endPoint: .bottomTrailing))
            shape.strokeBorder(LinearGradient(colors: [SleepPalette.ink.opacity(0.15), SleepPalette.line.opacity(0.45)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 0.7)
        }.shadow(color: SleepPalette.ink.opacity(0.045), radius: 15, y: 5)
            .allowsHitTesting(false)
    }
}

/// Original 32-point block tiles; utility commands retain their standard system symbols.
struct CanopyBlockIcon: View {
    @Environment(\.canopyRevision) private var themeRevision
    var kind: Int = 0
    var body: some View {
        let _ = themeRevision
        GeometryReader { geometry in
            let unit = min(geometry.size.width, geometry.size.height) / 32
            ZStack {
                RoundedRectangle(cornerRadius: 9 * unit).fill(CanopyTheme.color { $0.pigments[4] }).frame(width: 30 * unit,height: 30 * unit)
                Group {
                    if kind % 4 == 0 {
                        Capsule().fill(CanopyTheme.color { $0.pigments[0].mix($0.pigments[3], 0.25) }).frame(width: 17*unit,height: 9*unit).rotationEffect(.degrees(-28)).offset(x: -2*unit,y: -3*unit)
                        Circle().fill(CanopyTheme.color { $0.pigments[3] }).frame(width: 7*unit,height: 7*unit).offset(x: 6*unit,y: 5*unit)
                    } else if kind % 4 == 1 {
                        RoundedRectangle(cornerRadius: 3*unit).fill(CanopyTheme.color { $0.pigments[0].mix($0.pigments[3], 0.25) }).frame(width: 10*unit,height: 18*unit).offset(x: -5*unit)
                        RoundedRectangle(cornerRadius: 3*unit).fill(CanopyTheme.color { $0.pigments[3] }).frame(width: 8*unit,height: 14*unit).offset(x: 5*unit,y: 2*unit)
                    } else if kind % 4 == 2 {
                        Circle().trim(from: 0.1,to: 0.88).fill(CanopyTheme.color { $0.pigments[0].mix($0.pigments[3], 0.3) }).frame(width: 19*unit,height: 19*unit).rotationEffect(.degrees(-30))
                        Circle().fill(CanopyTheme.color { $0.pigments[3] }).frame(width: 5*unit,height: 5*unit).offset(x: 7*unit,y: -7*unit)
                    } else {
                        Capsule().fill(CanopyTheme.color { $0.pigments[0].mix($0.pigments[3], 0.25) }).frame(width: 20*unit,height: 12*unit).offset(y: 4*unit)
                        Circle().fill(CanopyTheme.color { $0.pigments[3] }).frame(width: 10*unit,height: 10*unit).offset(y: -6*unit)
                    }
                }
            }.frame(maxWidth: .infinity,maxHeight: .infinity)
        }.accessibilityHidden(true)
    }
}

enum CanopyNavigationIcon {
    @MainActor static func image(kind: Int) -> UIImage {
        let p = CanopyTheme.palette.pigments
        return UIGraphicsImageRenderer(size: CGSize(width: 32,height: 32)).image { renderer in
            let c = renderer.cgContext
            func fill(_ rect: CGRect,_ radius: CGFloat,_ pigment: CanopyRGB) {
                pigment.uiColor.setFill(); UIBezierPath(roundedRect: rect,cornerRadius: radius).fill()
            }
            fill(CGRect(x: 1,y: 1,width: 30,height: 30),9,p[4])
            let main = p[0].mix(p[3],0.28)
            switch kind {
            case 0:
                fill(CGRect(x: 7,y: 7,width: 18,height: 18),9,main)
                fill(CGRect(x: 14,y: 4,width: 14,height: 14),7,p[4])
                fill(CGRect(x: 22,y: 8,width: 4,height: 4),2,p[3])
            case 1:
                fill(CGRect(x: 6,y: 7,width: 10,height: 18),3,main)
                fill(CGRect(x: 18,y: 9,width: 8,height: 16),3,p[3])
            case 2:
                fill(CGRect(x: 6,y: 11,width: 20,height: 10),4,main)
                fill(CGRect(x: 12,y: 6,width: 8,height: 20),4,p[3])
            case 3:
                c.saveGState(); c.translateBy(x: 16,y: 16); c.rotate(by: -.pi/8)
                fill(CGRect(x: -10,y: -8,width: 20,height: 7),3.5,main)
                fill(CGRect(x: -7,y: 2,width: 14,height: 7),3.5,p[3]); c.restoreGState()
            default:
                fill(CGRect(x: 11,y: 5,width: 10,height: 10),5,p[3])
                fill(CGRect(x: 6,y: 18,width: 20,height: 9),4.5,main)
            }
        }.withRenderingMode(.alwaysOriginal)
    }
}
