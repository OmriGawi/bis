import SwiftUI

/// The part of the day, which picks the background scene behind Bis.
enum DayPart: CaseIterable, Equatable {
    /// 05:00 to 10:59: warm peach sunrise.
    case morning
    /// 11:00 to 17:59: sunny day.
    case noon
    /// 18:00 to 04:59: deep blue night.
    case night

    init(hour: Int) {
        switch hour {
        case 5..<11: self = .morning
        case 11..<18: self = .noon
        default: self = .night
        }
    }

    init(date: Date, calendar: Calendar = .autoupdatingCurrent) {
        self.init(hour: calendar.component(.hour, from: date))
    }

    /// Night uses dark glass and light text.
    var isDark: Bool { self == .night }
}

/// A soft scene behind Bis: a sky gradient, the sun or the moon, and rolling hills.
///
/// Only decoration lives here; controls draw their own Liquid Glass on top.
struct DayScene: View {
    let part: DayPart

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            ZStack {
                LinearGradient(colors: palette.sky, startPoint: .top, endPoint: .bottom)

                // A wide, soft glow so the sky is never flat.
                Circle()
                    .fill(palette.glow.opacity(0.55))
                    .frame(width: size.width * 1.3)
                    .blur(radius: 80)
                    .position(x: size.width * palette.lightX, y: size.height * 0.12)

                if part == .night { stars(in: size) }

                light
                    .position(x: size.width * palette.lightX, y: size.height * 0.15)

                hills(in: size)
            }
        }
        // The scene is a picture: the sun keeps its place in Hebrew too.
        .environment(\.layoutDirection, .leftToRight)
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    /// The sun by day, a crescent moon by night.
    @ViewBuilder private var light: some View {
        switch part {
        case .morning, .noon:
            Circle()
                .fill(RadialGradient(colors: palette.sun, center: .center, startRadius: 0, endRadius: 60))
                .frame(width: part == .noon ? 110 : 96)
                .shadow(color: palette.sun[0].opacity(0.8), radius: 40)
        case .night:
            Circle()
                .fill(Color(red: 1.0, green: 0.97, blue: 0.86))
                .frame(width: 64)
                .mask {
                    Rectangle()
                        .overlay {
                            Circle().frame(width: 64).offset(x: 20, y: -12).blendMode(.destinationOut)
                        }
                        .compositingGroup()
                }
                .shadow(color: .white.opacity(0.5), radius: 24)
        }
    }

    private func stars(in size: CGSize) -> some View {
        Canvas { context, canvas in
            // Fixed positions so the sky does not flicker between redraws.
            let points: [(CGFloat, CGFloat, CGFloat)] = [
                (0.10, 0.08, 2.0), (0.22, 0.20, 1.4), (0.34, 0.06, 1.6), (0.48, 0.16, 1.2),
                (0.62, 0.30, 1.8), (0.86, 0.26, 1.4), (0.92, 0.09, 1.2), (0.08, 0.34, 1.4),
                (0.28, 0.40, 1.0), (0.74, 0.44, 1.2), (0.56, 0.05, 1.0), (0.16, 0.52, 1.0),
            ]
            for (x, y, r) in points {
                let rect = CGRect(x: x * canvas.width - r, y: y * canvas.height - r, width: r * 2, height: r * 2)
                context.fill(Path(ellipseIn: rect), with: .color(.white.opacity(0.85)))
            }
        }
        .frame(width: size.width, height: size.height)
    }

    private func hills(in size: CGSize) -> some View {
        ZStack {
            Hill(peak: 0.25, height: 0.30)
                .fill(LinearGradient(colors: palette.farHill, startPoint: .top, endPoint: .bottom))
            Hill(peak: 0.75, height: 0.22)
                .fill(LinearGradient(colors: palette.nearHill, startPoint: .top, endPoint: .bottom))
        }
        .frame(width: size.width, height: size.height)
    }

    private var palette: Palette { Palette(part) }
}

/// The colours of one scene.
private struct Palette {
    let sky: [Color]
    let glow: Color
    let sun: [Color]
    let farHill: [Color]
    let nearHill: [Color]
    /// Where the sun or moon sits across the width, 0 to 1.
    let lightX: CGFloat

    init(_ part: DayPart) {
        switch part {
        case .morning:
            sky = [Color(hex: 0xFFD2B3), Color(hex: 0xFDE6D2), Color(hex: 0xFBEFE3)]
            glow = Color(hex: 0xFFB59E)
            sun = [Color(hex: 0xFFF1D6), Color(hex: 0xFFC48A)]
            farHill = [Color(hex: 0xF6CDB4), Color(hex: 0xF3D9C4)]
            nearHill = [Color(hex: 0xD9E6C6), Color(hex: 0xEDEFD9)]
            lightX = 0.22
        case .noon:
            sky = [Color(hex: 0xBFE3F7), Color(hex: 0xE4F2F6), Color(hex: 0xFFF5E2)]
            glow = Color(hex: 0xFFE59A)
            sun = [Color(hex: 0xFFFBE6), Color(hex: 0xFFD866)]
            farHill = [Color(hex: 0xC5E3BA), Color(hex: 0xDCEDCF)]
            nearHill = [Color(hex: 0xA9D8A0), Color(hex: 0xD3EBC8)]
            lightX = 0.78
        case .night:
            sky = [Color(hex: 0x141A3C), Color(hex: 0x243068), Color(hex: 0x37407A)]
            glow = Color(hex: 0x5C6BC0)
            sun = []
            farHill = [Color(hex: 0x2E3A6E), Color(hex: 0x252E5A)]
            nearHill = [Color(hex: 0x1E5A66), Color(hex: 0x1A2A48)]
            lightX = 0.78
        }
    }
}

/// A gentle hill along the bottom of the screen.
private nonisolated struct Hill: Shape {
    /// Where the top of the hill sits across the width, 0 to 1.
    let peak: CGFloat
    /// How tall the hill is, as a share of the height.
    let height: CGFloat

    func path(in rect: CGRect) -> Path {
        let base = rect.maxY - rect.height * height * 0.45
        let top = rect.maxY - rect.height * height
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: base))
        path.addCurve(
            to: CGPoint(x: rect.minX + rect.width * peak, y: top),
            control1: CGPoint(x: rect.minX + rect.width * peak * 0.4, y: base),
            control2: CGPoint(x: rect.minX + rect.width * peak * 0.6, y: top)
        )
        path.addCurve(
            to: CGPoint(x: rect.maxX, y: base),
            control1: CGPoint(x: rect.minX + rect.width * (peak + (1 - peak) * 0.4), y: top),
            control2: CGPoint(x: rect.minX + rect.width * (peak + (1 - peak) * 0.6), y: base)
        )
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

extension Color {
    /// A colour from a 0xRRGGBB number.
    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}

#Preview("Morning") { DayScene(part: .morning) }
#Preview("Noon") { DayScene(part: .noon) }
#Preview("Night") { DayScene(part: .night) }
