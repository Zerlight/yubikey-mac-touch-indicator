import SwiftUI

struct YubiKeyTouchView: View {
    static let title = String(localized: "touch.title", defaultValue: "Touch your YubiKey")
    let size: TouchSize
    let isPreview: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var lit = false

    private var scale: CGFloat {
        switch size {
        case .small: return 0.82
        case .medium: return 1
        case .large: return 1.25
        }
    }

    var body: some View {
        let outline = RoundedRectangle(cornerRadius: 22 * scale, style: .continuous)
        let title = isPreview ? String(localized: "touch.preview.title", defaultValue: "YubiKey Preview") : Self.title
        VStack(spacing: 5 * scale) {
            YubiKeyDrawing(lit: reduceMotion || lit)
                .compositingGroup()
                .frame(width: 180 * scale, height: 148 * scale)
                .accessibilityHidden(true)
            Text(title).font(.system(size: 17 * scale, weight: .semibold))
        }
        .lineLimit(1)
        .minimumScaleFactor(0.9)
        .frame(width: 208 * scale)
        .fixedSize()
        .padding(.horizontal, 8 * scale)
        .padding(.bottom, 20 * scale)
        .background(.regularMaterial, in: outline)
        .overlay(outline.strokeBorder(.primary.opacity(0.12)))
        .task(id: reduceMotion) {
            guard !reduceMotion else { return }
            while !Task.isCancelled {
                do { try await Task.sleep(for: .milliseconds(400), tolerance: .zero) }
                catch { return }
                lit.toggle()
            }
        }
    }
}

private struct YubiKeyDrawing: View {
    let lit: Bool

    var body: some View {
        Canvas { canvas, size in
            canvas.clip(to: Path(CGRect(origin: .zero, size: size)))
            let scale = size.width / 180
            canvas.translateBy(x: size.width / 2, y: 80 * scale)
            canvas.scaleBy(x: scale, y: scale)
            let ink = Color(red: 0.063, green: 0.073, blue: 0.082)
            let silver = Color(red: 0.88, green: 0.90, blue: 0.91)
            let lime = Color(red: 0.78, green: 0.98, blue: 0.05)
            let gold = Color(red: 1, green: 0.82, blue: 0.39)
            // Orthographic view from 45 degrees above the contact surface.
            let plane = CGAffineTransform(a: 0.8165, b: -0.40825, c: 0.57735, d: 0.57735, tx: 0, ty: 0)
            func polygon(_ points: [(CGFloat, CGFloat)]) -> Path {
                Path { p in p.addLines(points.map { CGPoint(x: $0.0, y: $0.1) }) }
            }
            func draw(_ path: Path, _ fill: Color? = nil, _ width: CGFloat = 1.4, offset: CGFloat = 0) {
                var path = path.applying(plane).offsetBy(dx: 0, dy: offset)
                if let fill {
                    path.closeSubpath()
                    canvas.fill(path, with: .color(fill))
                }
                canvas.stroke(path, with: .color(ink), style: StrokeStyle(lineWidth: width, lineJoin: .miter))
            }
            func circle(_ y: CGFloat, _ radius: CGFloat) -> Path {
                Path(ellipseIn: CGRect(x: -radius, y: y - radius, width: radius * 2, height: radius * 2))
            }

            func wall(_ edge: [(CGFloat, CGFloat)], from: CGFloat = 0, to: CGFloat, fill: Color) {
                let points = edge.map { CGPoint(x: $0.0, y: $0.1).applying(plane) }
                var side = polygon(points.map { ($0.x, $0.y + from) } + points.reversed().map { ($0.x, $0.y + to) })
                side.closeSubpath()
                canvas.fill(side, with: .color(fill))
                canvas.stroke(side, with: .color(ink), style: StrokeStyle(lineWidth: 1.6, lineJoin: .bevel))
                for p in points.dropFirst().dropLast() {
                    canvas.stroke(polygon([(p.x, p.y + from), (p.x, p.y + to)]), with: .color(ink), lineWidth: 0.95)
                }
            }

            draw(polygon([(-83, -49), (110, -49), (110, -145), (-83, -145)]), .white, 1.5, offset: -6)
            wall([(-83, -49), (110, -49)], from: -6, to: 10, fill: silver)
            draw(polygon([(-83, -49), (110, -49)]), nil, 0.7, offset: -3)
            for x in stride(from: -62, to: 90, by: 25) {
                for y in [-85, -110, -135] {
                    draw(Path(roundedRect: CGRect(x: x, y: y, width: 21, height: 20), cornerRadius: 2), nil, 1, offset: -6)
                }
            }
            wall([(-23, -49), (23, -49)], from: -1, to: 7, fill: ink)
            draw(polygon([(36, -49), (62, -49)]), nil, 2.6, offset: 4)
            let fade = Gradient(stops: [.init(color: .white, location: 0.58), .init(color: .clear, location: 1)])
            canvas.blendMode = .destinationIn
            canvas.fill(Path(CGRect(x: -100, y: -90, width: 200, height: 180)),
                        with: .radialGradient(fade, center: CGPoint(x: -9, y: -30), startRadius: 0, endRadius: 67))
            canvas.blendMode = .normal
            wall([(-20, -49), (-20, -37)], to: 3.8, fill: silver)
            draw(polygon([(-20, -49), (20, -49), (20, -37), (-20, -37)]), ink)
            for x in [-15, -7, 1, 9] {
                draw(Path(CGRect(x: x, y: -49, width: 7, height: 8)), gold, 0.7)
            }

            let depth: CGFloat = 5.5
            let edge: [(CGFloat, CGFloat)] = [(-30, -35), (-30, 71), (-27, 74), (27, 74), (30, 71)]
            wall(edge, to: depth, fill: silver)
            draw(polygon(edge + [(30, -35), (27, -38), (-27, -38)]), .white, 1.8)

            // The two rims of the through-hole share a vertical axis in screen space.
            let rim = circle(58, 8.5).applying(plane)
            canvas.fill(rim, with: .color(silver))
            let lowerRim = rim.offsetBy(dx: 0, dy: depth)
            var hole = canvas
            hole.clip(to: rim)
            hole.blendMode = .destinationOut
            hole.fill(lowerRim, with: .color(.white))
            hole.blendMode = .normal
            hole.stroke(lowerRim, with: .color(ink), lineWidth: 1)
            canvas.stroke(rim, with: .color(ink), lineWidth: 1.55)

            draw(circle(10, 16), lit ? lime : gold, 1.65)
            draw(circle(10, 13), lit ? lime : .white, 1.0)
            draw(polygon([(-6.5, 4), (0, 11), (6.5, 4)]), nil, 2.8)
            draw(polygon([(0, 10), (0, 19)]), nil, 2.8)

            if lit {
                let center = CGPoint(x: 0, y: 10).applying(plane)
                canvas.translateBy(x: center.x, y: center.y + depth / 2)
                canvas.rotate(by: .degrees(45))
                let wave = polygon([(-16.5, 35), (-11, 44), (-5.5, 35), (0, 44), (5.5, 35), (11, 44), (16.5, 35)])
                for _ in 0..<2 {
                    canvas.stroke(wave, with: .color(Color(red: 1, green: 0.41, blue: 0)), lineWidth: 3)
                    canvas.scaleBy(x: 1, y: -1)
                }
            }
        }
    }
}
