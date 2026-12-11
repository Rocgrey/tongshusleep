import SwiftUI

/// Original cover art: each track has a separate scene, palette and composition.
/// Canvas is static, so scrolling the 24-cover library has no animation clock or network work.
struct NoiseArtwork: View {
    let sound: GroveNoise
    private static let skies: [UInt32] = [
        0x383C70,0xC3747C,0x366E89,0xB37950,0x686BA6,0x59958C,
        0xAD705D,0x526BA0,0x568A88,0x775789,0x526B7E,0x627CA7,
        0x9B748F,0x658690,0x7D82B0,0xAF7770,0x75745B,0x576C77,
        0x456F87,0x427F96,0x529783,0x4B7A6D,0x9AA8BA,0x635553
    ]
    var body: some View {
        Canvas { c,size in
            let id = max(0,min(23,sound.id)), w = size.width, h = size.height
            let sky = CanopyRGB(Self.skies[id]), cream = CanopyRGB(0xFFF0D3)
            let accent = sky.mix(cream,0.55), deep = sky.mix(CanopyRGB(0x161D34),0.50)
            let paper = cream.color
            c.fill(Path(CGRect(origin: .zero,size: size)),with: .linearGradient(Gradient(colors: [sky.color,deep.color]),startPoint: .zero,endPoint: CGPoint(x: w,y: h)))
            func ellipse(_ x: Double,_ y: Double,_ rw: Double,_ rh: Double,_ color: Color) {
                c.fill(Path(ellipseIn: CGRect(x: x*w,y: y*h,width: rw*w,height: rh*h)),with: .color(color))
            }
            func box(_ x: Double,_ y: Double,_ rw: Double,_ rh: Double,_ color: Color,_ radius: Double = 0.035) {
                c.fill(Path(roundedRect: CGRect(x: x*w,y: y*h,width: rw*w,height: rh*h),cornerRadius: radius*w),with: .color(color))
            }
            func line(_ points: [CGPoint],_ color: Color,_ width: CGFloat = 1.5) {
                var p = Path(); for (i,point) in points.enumerated() { let q = CGPoint(x: point.x*w,y: point.y*h); if i == 0 { p.move(to: q) } else { p.addLine(to: q) } }
                c.stroke(p,with: .color(color),style: StrokeStyle(lineWidth: width,lineCap: .round,lineJoin: .round))
            }
            func hill(_ y: Double,_ phase: Double,_ color: Color) {
                var p = Path(); p.move(to: CGPoint(x: 0,y: h))
                for i in 0...40 { let x = Double(i)/40; p.addLine(to: CGPoint(x: x*w,y: (y+sin(x*5+phase)*0.07)*h)) }
                p.addLine(to: CGPoint(x: w,y: h)); p.closeSubpath(); c.fill(p,with: .color(color))
            }
            func stars(_ count: Int) {
                for i in 0..<count {
                    let x = Double((i*37+id*11)%97)/100, y = Double((i*23+id*7)%53)/100
                    ellipse(x,y,0.008,0.011,paper.opacity(0.25+Double(i%3)*0.16))
                }
            }
            func moon(_ x: Double,_ y: Double) { ellipse(x,y,0.17,0.22,paper.opacity(0.9)); ellipse(x+0.055,y-0.03,0.17,0.22,sky.color) }
            func keys(_ x: Double,_ y: Double,_ count: Int) {
                for i in 0..<count {
                    let px = x + Double(i)*0.062
                    box(px,y,0.055,0.28,paper,0.008)
                    if i%3 != 2 && i < count-1 { box(px+0.039,y,0.026,0.16,deep.color,0.005) }
                }
            }
            func tree(_ x: Double,_ y: Double,_ scale: Double) {
                line([CGPoint(x: x,y: y),CGPoint(x: x,y: y-0.38*scale)],paper.opacity(0.5),2)
                for j in 0..<3 {
                    let y0 = y-Double(j)*0.09*scale
                    var p = Path(); p.move(to: CGPoint(x: x*w,y: (y0-0.22*scale)*h)); p.addLine(to: CGPoint(x: (x-0.13*scale)*w,y: y0*h)); p.addLine(to: CGPoint(x: (x+0.13*scale)*w,y: y0*h)); p.closeSubpath()
                    c.fill(p,with: .color(j%2 == 0 ? accent.color : deep.color))
                }
            }
            stars(id < 18 ? 12 : 5)
            switch id >= 12 && id <= 17 ? id + 16 : id {
            case 0: // Moonlit piano.
                moon(0.71,0.12); hill(0.79,0.2,accent.color.opacity(0.16)); box(0.12,0.50,0.66,0.30,deep.color); keys(0.17,0.48,9)
            case 1: // Felt piano by a warm window.
                box(0.59,0.12,0.28,0.44,paper.opacity(0.18)); line([.init(x: 0.73,y: 0.13),.init(x: 0.73,y: 0.56)],paper.opacity(0.6)); ellipse(0.66,0.2,0.1,0.13,paper); keys(0.13,0.57,10)
            case 2: // Harp and stars.
                line([.init(x: 0.25,y: 0.24),.init(x: 0.78,y: 0.3),.init(x: 0.67,y: 0.79),.init(x: 0.25,y: 0.24)],paper,5)
                for i in 0..<8 { let x = 0.30+Double(i)*0.052; line([.init(x: x,y: 0.25),.init(x: x,y: 0.35+Double(i)*0.056)],paper.opacity(0.6),1) }
                moon(0.08,0.09)
            case 3: // Thumb piano.
                box(0.26,0.23,0.48,0.63,accent.color,0.09); ellipse(0.44,0.59,0.12,0.16,deep.color)
                for i in 0..<7 { box(0.32+Double(i)*0.052,0.29,0.027,0.20+Double(3-abs(i-3))*0.04,paper,0.009) }
            case 4: // Music box on a hill.
                hill(0.83,1.1,accent.color.opacity(0.28)); box(0.23,0.59,0.55,0.18,accent.color); box(0.30,0.43,0.41,0.12,paper)
                ellipse(0.45,0.19,0.10,0.13,paper); line([.init(x: 0.5,y: 0.30),.init(x: 0.5,y: 0.47)],paper,3); line([.init(x: 0.42,y: 0.37),.init(x: 0.58,y: 0.37)],paper,2)
            case 5: // Xylophone, staggered wooden bars.
                hill(0.85,0.8,accent.color.opacity(0.13))
                for i in 0..<7 { box(0.19+Double(i)*0.085,0.31+Double(i)*0.028,0.065,0.42-Double(i)*0.035,i%2 == 0 ? paper : accent.color,0.015) }
                line([.init(x: 0.19,y: 0.80),.init(x: 0.63,y: 0.18)],paper,3); ellipse(0.6,0.12,0.07,0.09,paper)
            case 6: // Guitar.
                ellipse(0.23,0.40,0.45,0.46,accent.color); ellipse(0.31,0.31,0.30,0.34,accent.color); box(0.43,0.10,0.07,0.52,paper,0.01); ellipse(0.41,0.48,0.12,0.16,deep.color)
                for i in 0..<4 { line([.init(x: 0.44+Double(i)*0.014,y: 0.15),.init(x: 0.44+Double(i)*0.014,y: 0.73)],deep.color.opacity(0.6),0.7) }
            case 7: // Dulcimer, warm strings over a trapezoid.
                var p = Path(); p.move(to: .init(x: w*0.28,y: h*0.29)); p.addLine(to: .init(x: w*0.72,y: h*0.29)); p.addLine(to: .init(x: w*0.85,y: h*0.75)); p.addLine(to: .init(x: w*0.15,y: h*0.75)); p.closeSubpath(); c.fill(p,with: .color(accent.color))
                for i in 0..<9 { let y = 0.34+Double(i)*0.043; line([.init(x: 0.25-Double(i)*0.008,y: y),.init(x: 0.75+Double(i)*0.008,y: y)],paper.opacity(0.8),1) }
            case 8,17: // Bamboo flute in distant mountains, different compositions.
                moon(id == 8 ? 0.73 : 0.16,0.12); hill(0.54,Double(id),accent.color.opacity(0.3)); hill(0.74,Double(id)+1,deep.color)
                line([.init(x: 0.22,y: 0.69),.init(x: 0.79,y: id == 8 ? 0.45 : 0.80)],paper,8)
                for i in 0..<5 { ellipse(0.33+Double(i)*0.07,id == 8 ? 0.635-Double(i)*0.03 : 0.68+Double(i)*0.012,0.018,0.025,deep.color) }
            case 9: // Violin with long bow.
                ellipse(0.31,0.44,0.30,0.36,accent.color); ellipse(0.34,0.30,0.24,0.28,accent.color); box(0.44,0.1,0.04,0.55,paper,0.005)
                line([.init(x: 0.66,y: 0.19),.init(x: 0.76,y: 0.83)],paper,3); line([.init(x: 0.45,y: 0.17),.init(x: 0.45,y: 0.71)],deep.color,1)
            case 10: // Pipe organ.
                for i in 0..<7 { box(0.24+Double(i)*0.075,0.18+Double(abs(i-3))*0.045,0.045,0.45-Double(abs(i-3))*0.045,paper.opacity(0.8),0.02) }; keys(0.24,0.57,8)
            case 11: // Glass chimes.
                line([.init(x: 0.17,y: 0.21),.init(x: 0.83,y: 0.21)],paper,2)
                for i in 0..<5 { let x = 0.22+Double(i)*0.13; line([.init(x: x,y: 0.21),.init(x: x,y: 0.34+Double(i%3)*0.09)],paper.opacity(0.6),1); box(x-0.035,0.34+Double(i%3)*0.09,0.07,0.23,accent.color.opacity(0.9),0.03) }
            case 12: // Wordless harmony, soft ribbon waves.
                moon(0.71,0.11)
                for j in 0..<4 { var p = Path(); for i in 0...50 { let x = Double(i)/50, y = 0.47+Double(j)*0.09+sin(x*6+Double(j)*0.7)*0.08; if i == 0 { p.move(to: .init(x: x*w,y: y*h)) } else { p.addLine(to: .init(x: x*w,y: y*h)) } }; c.stroke(p,with: .color(paper.opacity(0.75-Double(j)*0.12)),style: .init(lineWidth: 5,lineCap: .round)) }
            case 13: // Vibraphone over resonators.
                for i in 0..<8 { let x = 0.16+Double(i)*0.087; box(x,0.55,0.04,0.23,accent.color,0.02); box(x-0.015,0.30+Double(i%2)*0.06,0.07,0.24,paper,0.012) }
            case 14: // Steel tongue drum in snow.
                ellipse(0.20,0.19,0.60,0.66,accent.color); ellipse(0.28,0.28,0.44,0.48,deep.color.opacity(0.5))
                for i in 0..<8 { let a = Double(i)*Double.pi/4; ellipse(0.47+cos(a)*0.15,0.48+sin(a)*0.18,0.04,0.11,paper.opacity(0.8)) }
            case 15: // Warm synth sunset.
                ellipse(0.33,0.18,0.34,0.44,paper.opacity(0.8)); hill(0.59,1.3,sky.color); hill(0.73,2.2,deep.color)
                for i in 0..<5 { line([.init(x: 0.17,y: 0.8+Double(i)*0.035),.init(x: 0.83,y: 0.8+Double(i)*0.035)],accent.color.opacity(0.6),1) }
            case 16: // Singing bowl.
                ellipse(0.24,0.35,0.53,0.43,accent.color); box(0.24,0.34,0.53,0.19,sky.color,0); ellipse(0.24,0.40,0.53,0.14,paper)
                line([.init(x: 0.72,y: 0.27),.init(x: 0.85,y: 0.68)],paper,7)
                for i in 0..<3 { c.stroke(Path(ellipseIn: CGRect(x: (0.14-Double(i)*0.035)*w,y: (0.25-Double(i)*0.05)*h,width: (0.72+Double(i)*0.07)*w,height: 0.19*h)),with: .color(paper.opacity(0.16)),lineWidth: 1) }
            case 18: // Rain at the window.
                box(0.17,0.12,0.66,0.75,deep.color,0.08); box(0.21,0.16,0.58,0.67,sky.color,0.05)
                line([.init(x: 0.5,y: 0.15),.init(x: 0.5,y: 0.85)],paper.opacity(0.65),3); line([.init(x: 0.2,y: 0.49),.init(x: 0.8,y: 0.49)],paper.opacity(0.65),3)
                for i in 0..<15 { let x = 0.24+Double(i*13%48)/100, y = 0.22+Double(i*17%50)/100; line([.init(x: x,y: y),.init(x: x-0.025,y: y+0.07)],paper.opacity(0.5),1.5) }
            case 19: // Coastal waves.
                ellipse(0.69,0.12,0.15,0.20,paper); hill(0.51,2,accent.color.opacity(0.55)); hill(0.68,1,paper.opacity(0.65)); hill(0.80,3,sky.color)
            case 20: // Mountain stream and smooth stones.
                hill(0.47,2,deep.color); hill(0.65,1,accent.color.opacity(0.4))
                var river = Path(); river.move(to: .init(x: w*0.54,y: h*0.38)); river.addCurve(to: .init(x: w*0.55,y: h),control1: .init(x: w*0.12,y: h*0.65),control2: .init(x: w*0.97,y: h*0.7)); c.stroke(river,with: .color(paper.opacity(0.75)),style: .init(lineWidth: w*0.12,lineCap: .round))
                ellipse(0.22,0.75,0.2,0.10,accent.color); ellipse(0.68,0.59,0.14,0.08,deep.color)
            case 21: // Pine grove.
                moon(0.68,0.13); hill(0.75,2,accent.color.opacity(0.2)); tree(0.20,0.88,0.9); tree(0.47,0.91,1.2); tree(0.76,0.93,0.75)
            case 28: // Recorded woodland.
                moon(0.70,0.12); hill(0.75,1,accent.color.opacity(0.25))
                tree(0.18,0.93,0.95); tree(0.48,0.95,1.3); tree(0.81,0.93,0.8)
                for i in 0..<3 { let x = 0.28 + Double(i) * 0.18
                    line([.init(x: x-0.04,y: 0.28),.init(x: x,y: 0.31),.init(x: x+0.04,y: 0.27)],paper.opacity(0.75),2)
                }
            case 29: // River bend.
                hill(0.47,2,deep.color); hill(0.64,0.5,accent.color.opacity(0.5))
                var river = Path(); river.move(to: .init(x: w*0.54,y: h*0.4))
                river.addCurve(to: .init(x: w*0.40,y: h),control1: .init(x: w*0.08,y: h*0.64),control2: .init(x: w*0.91,y: h*0.72))
                c.stroke(river,with: .color(paper.opacity(0.75)),style: .init(lineWidth: w*0.13,lineCap: .round))
            case 30: // A quiet fireplace.
                box(0.15,0.16,0.70,0.70,deep.color,0.08); box(0.20,0.22,0.60,0.57,sky.color,0.04)
                line([.init(x: 0.30,y: 0.73),.init(x: 0.70,y: 0.67)],accent.color,9)
                line([.init(x: 0.31,y: 0.67),.init(x: 0.69,y: 0.75)],paper.opacity(0.6),7)
                ellipse(0.36,0.36,0.30,0.36,accent.color); ellipse(0.45,0.46,0.15,0.25,paper)
            case 31: // Meadow at night.
                moon(0.70,0.12); hill(0.66,1,accent.color.opacity(0.4)); hill(0.85,2,deep.color)
                for i in 0..<9 { let x = 0.12 + Double(i)*0.09
                    line([.init(x: x,y: 0.96),.init(x: x+0.025,y: 0.60+Double(i%3)*0.08)],paper.opacity(0.55),2)
                    ellipse(x,0.48+Double(i%4)*0.07,0.014,0.019,paper.opacity(0.7))
                }
            case 32: // Eaves and falling rain.
                line([.init(x: 0.12,y: 0.31),.init(x: 0.50,y: 0.14),.init(x: 0.88,y: 0.31)],paper,7)
                box(0.20,0.35,0.60,0.05,accent.color,0.02)
                for i in 0..<10 { let x = 0.17+Double(i)*0.07, y = 0.48+Double(i%3)*0.1
                    line([.init(x: x,y: y),.init(x: x-0.02,y: y+0.13)],paper.opacity(0.7),2)
                }
            case 33: // Water drops and ripples.
                ellipse(0.45,0.23,0.08,0.17,paper)
                for i in 0..<4 {
                    c.stroke(Path(ellipseIn: .init(x: (0.16+Double(i)*0.06)*w,y: (0.57+Double(i)*0.02)*h,width: (0.68-Double(i)*0.12)*w,height: (0.25-Double(i)*0.04)*h)),with: .color(paper.opacity(0.6-Double(i)*0.1)),lineWidth: 2)
                }
            case 22: // White-noise clouds.
                for i in 0..<4 { let x = 0.06+Double(i)*0.20, y = 0.34+Double(i%2)*0.16; ellipse(x,y,0.35,0.24,paper.opacity(0.45+Double(i)*0.1)); ellipse(x+0.08,y-0.09,0.22,0.24,paper.opacity(0.6)) }
                hill(0.83,1,accent.color.opacity(0.3))
            default: // Brown-noise earth contours.
                moon(0.67,0.13); for i in 0..<5 { hill(0.49+Double(i)*0.12,Double(i)*0.7,i%2 == 0 ? accent.color.opacity(0.45) : deep.color) }
            }
        }.accessibilityHidden(true)
    }
}
