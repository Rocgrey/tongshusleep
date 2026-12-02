import SwiftUI

/// Shared decorative surfaces; charts and numbers keep their original semantics.
enum GroveColor: Int, CaseIterable {
    case coral, lavender, mint, honey, sky
    var tint: Color {
        CanopyTheme.color { $0.tint(rawValue) }
    }
    var wash: Color {
        CanopyTheme.color { $0.surface.mix($0.pigments[[3,2,0,3,2][rawValue]], 0.04) }
    }
}

struct GroveSectionBanner: View {
    let title: String
    let subtitle: String
    let symbol: String
    var color: GroveColor = .coral
    var body: some View {
        HStack(spacing: SleepPalette.Layout.inset) {
            CanopyBlockIcon(kind: color.rawValue).frame(width: 60, height: 60)
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(SleepPalette.TypeStyle.heading).foregroundStyle(SleepPalette.ink)
                Text(subtitle).font(.subheadline).foregroundStyle(SleepPalette.muted)
            }
        }.frame(maxWidth: .infinity, alignment: .leading).padding(SleepPalette.Layout.inset)
            .background { CanopyCardSurface(tint: color.tint) }
    }
}

struct GroveProgressRings: View {
    let values: [Double]
    var symbol = "leaf.fill"
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false
    private let colors: [GroveColor] = [.coral, .lavender, .mint]
    var body: some View {
        ZStack {
            ForEach(0..<min(3, values.count), id: \.self) { index in
                Circle().stroke(colors[index].tint.opacity(0.12), lineWidth: 9)
                    .padding(CGFloat(index) * 15)
                Circle().trim(from: 0, to: appeared ? min(1, max(0, values[index])) : 0)
                    .stroke(colors[index].tint, style: StrokeStyle(lineWidth: 9, lineCap: .round))
                    .rotationEffect(.degrees(-90)).padding(CGFloat(index) * 15)
            }
            Image(systemName: symbol).font(.title2).foregroundStyle(GroveColor.mint.tint)
        }.frame(width: 116, height: 116).accessibilityHidden(true)
            .onAppear { withAnimation(reduceMotion ? nil : .easeOut(duration: 0.65)) { appeared = true } }
    }
}

extension View {
    func groveWash(_ color: GroveColor) -> some View {
        padding(SleepPalette.Layout.inset).background { CanopyCardSurface(tint: color.tint) }
            .overlay { RoundedRectangle(cornerRadius: SleepPalette.Layout.radius).strokeBorder(SleepPalette.line, lineWidth: 0.5).allowsHitTesting(false) }
    }
}
