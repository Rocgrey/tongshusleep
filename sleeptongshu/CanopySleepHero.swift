import SwiftUI

struct CanopyNightHero: View {
    var embedded = false
    @EnvironmentObject private var routes: AppRoutes
    @Environment(\.dynamicTypeSize) private var dynamicType
    var body: some View {
        Button { routes.receive("assessment") } label: {
            AnyLayout(dynamicType.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12)) : AnyLayout(HStackLayout(spacing: 16))) {
                VStack(alignment: .leading,spacing: 8) {
                    Text("认识我的睡眠").font(.headline)
                }.frame(maxWidth: .infinity,alignment: .leading)
                CanopyTreeArt().frame(width: 120,height: 120)
                Image(systemName: "arrow.right").font(.subheadline)
            }.foregroundStyle(SleepPalette.ink).padding(embedded ? 0 : 14)
                .background { if !embedded { CanopyCardSurface() } }
        }.buttonStyle(GrovePressStyle()).accessibilityIdentifier("homeAssessment")
    }
}

struct CanopyTreeArt: View {
    @Environment(\.canopyRevision) private var revision
    var body: some View {
        let p = CanopyTheme.palette.pigments
        Canvas { c,size in
            let w = size.width, h = size.height
            c.fill(Path(ellipseIn: CGRect(x: w*0.12,y: h*0.80,width: w*0.76,height: h*0.12)),with: .color(p[2].color.opacity(0.12)))
            var stem = Path(); stem.move(to: CGPoint(x: w/2,y: h*0.85)); stem.addQuadCurve(to: CGPoint(x: w*0.49,y: h*0.2),control: CGPoint(x: w*0.59,y: h*0.53))
            c.stroke(stem,with: .color(p[3].color),style: StrokeStyle(lineWidth: 5,lineCap: .round))
            for i in 0..<6 {
                let x = i%2 == 0 ? w*0.16 : w*0.52, y = h*(0.29+Double(i/2)*0.17)
                c.fill(Path(roundedRect: CGRect(x: x,y: y,width: w*0.32,height: h*0.16),cornerRadius: h*0.10),with: .color(p[i%2 == 0 ? 0 : 3].mix(p[2],0.18).color))
            }
            for i in 0..<5 {
                let x = w*[0.1,0.84,0.18,0.9,0.65][i], y = h*[0.19,0.11,0.63,0.55,0.02][i]
                c.fill(Path(ellipseIn: CGRect(x: x,y: y,width: 3,height: 3)),with: .color(p[3].color.opacity(0.65)))
            }
        }.id(revision).accessibilityHidden(true)
    }
}
