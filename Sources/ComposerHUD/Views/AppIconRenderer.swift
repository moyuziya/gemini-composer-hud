import AppKit
import SwiftUI

/// Renders a bespoke 1024×1024 jewel-like macOS squircle App Icon representing
/// Gemini + Antigravity + the Four Seasons × Dawn/Day/Dusk/Night prism.
@MainActor
enum AppIconRenderer {
    static func renderIconPNG(to url: URL) throws {
        let view = GeminiComposerAppIconView()
            .frame(width: 1024, height: 1024)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 1.0
        guard let cgImage = renderer.cgImage else {
            throw NSError(domain: "AppIconRenderer", code: 1, userInfo: [NSLocalizedDescriptionKey: "Failed to rasterize icon"])
        }
        let rep = NSBitmapImageRep(cgImage: cgImage)
        guard let png = rep.representation(using: .png, properties: [:]) else {
            throw NSError(domain: "AppIconRenderer", code: 2, userInfo: [NSLocalizedDescriptionKey: "Failed to encode icon PNG"])
        }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try png.write(to: url)
    }
}

private struct GeminiComposerAppIconView: View {
    var body: some View {
        ZStack {
            // Transparent padding canvas (standard macOS icon safe inset ~100px around 824px squircle)
            Color.clear

            // Main macOS continuous squircle plate
            ZStack {
                // Deep twilight-to-midnight sapphire sky gradient
                RoundedRectangle(cornerRadius: 190, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(hex: 0x101935),
                                Color(hex: 0x162447),
                                Color(hex: 0x0B1328)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )

                // Soft aurora ambient blooms (winter cyan top-left, spring sakura bottom-left, autumn gold bottom-right, summer emerald top-right)
                Canvas { ctx, size in
                    let blooms: [(CGPoint, CGFloat, UInt32, Double)] = [
                        (CGPoint(x: size.width * 0.22, y: size.height * 0.22), 340, 0x60B8FF, 0.36),
                        (CGPoint(x: size.width * 0.80, y: size.height * 0.26), 310, 0x34D399, 0.30),
                        (CGPoint(x: size.width * 0.24, y: size.height * 0.80), 310, 0xF48FB1, 0.28),
                        (CGPoint(x: size.width * 0.78, y: size.height * 0.78), 320, 0xFBBF24, 0.28)
                    ]
                    for (center, r, hex, alpha) in blooms {
                        let rect = CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)
                        ctx.fill(
                            Path(ellipseIn: rect),
                            with: .radialGradient(
                                Gradient(colors: [Color(hex: hex, alpha: alpha), Color(hex: hex, alpha: 0)]),
                                center: center,
                                startRadius: 10,
                                endRadius: r
                            )
                        )
                    }

                    // Delicate frost & stardust constellation dots
                    let stars: [(CGFloat, CGFloat, CGFloat, Double)] = [
                        (0.20, 0.26, 7, 0.85), (0.31, 0.17, 4.5, 0.65), (0.76, 0.20, 6.5, 0.80),
                        (0.84, 0.36, 4.5, 0.60), (0.18, 0.68, 5, 0.65), (0.80, 0.74, 7.5, 0.85),
                        (0.65, 0.83, 4.5, 0.55), (0.36, 0.82, 5.5, 0.70)
                    ]
                    for (fx, fy, sr, op) in stars {
                        let p = CGPoint(x: size.width * fx, y: size.height * fy)
                        ctx.fill(
                            Path(ellipseIn: CGRect(x: p.x - sr, y: p.y - sr, width: sr * 2, height: sr * 2)),
                            with: .color(Color.white.opacity(op))
                        )
                    }
                }

                // Four-Season Chromatic Ring (luminous circular halo inspired by Quota Halo + Four Seasons)
                ZStack {
                    Circle()
                        .stroke(
                            AngularGradient(
                                gradient: Gradient(colors: [
                                    Color(hex: 0x7DD3FC), // Winter Ice
                                    Color(hex: 0xF9A8D4), // Spring Sakura
                                    Color(hex: 0x34D399), // Summer Jade
                                    Color(hex: 0xFBBF24), // Autumn Gold
                                    Color(hex: 0x7DD3FC)
                                ]),
                                center: .center
                            ),
                            lineWidth: 44
                        )
                        .blur(radius: 24)
                        .opacity(0.65)
                        .frame(width: 520, height: 520)

                    Circle()
                        .stroke(
                            AngularGradient(
                                gradient: Gradient(colors: [
                                    Color(hex: 0xBAE6FD), // Winter Ice
                                    Color(hex: 0xFBCFE8), // Spring Sakura
                                    Color(hex: 0x6EE7B7), // Summer Jade
                                    Color(hex: 0xFDE68A), // Autumn Gold
                                    Color(hex: 0xBAE6FD)
                                ]),
                                center: .center
                            ),
                            style: StrokeStyle(lineWidth: 26, lineCap: .round)
                        )
                        .frame(width: 520, height: 520)

                    // Inner sculpted frosted glass disc
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [Color.white.opacity(0.16), Color.white.opacity(0.04)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .overlay(
                            Circle()
                                .strokeBorder(Color.white.opacity(0.28), lineWidth: 2.5)
                        )
                        .frame(width: 440, height: 440)

                    // Crisp Luminous Gemini 4-Point Sparkle Star at Center
                    GeminiFourPointStar()
                        .fill(
                            LinearGradient(
                                colors: [Color.white, Color(hex: 0xE0F2FE), Color(hex: 0xC7D2FE)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .shadow(color: Color(hex: 0x93C5FD, alpha: 0.75), radius: 28, x: 0, y: 0)
                        .frame(width: 268, height: 268)

                    // Delicate top mini snow/dew glint spark
                    GeminiFourPointStar()
                        .fill(Color(hex: 0xFDE68A))
                        .frame(width: 54, height: 54)
                        .offset(x: 132, y: -124)
                }

                // Specular glass edge highlight on squircle rim
                RoundedRectangle(cornerRadius: 190, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [Color.white.opacity(0.45), Color.white.opacity(0.08), Color.white.opacity(0.18)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 5
                    )
            }
            .frame(width: 824, height: 824)
            .shadow(color: Color.black.opacity(0.38), radius: 34, x: 0, y: 18)
        }
    }
}

private struct GeminiFourPointStar: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let cx = rect.midX
        let cy = rect.midY
        let rx = rect.width * 0.5
        let ry = rect.height * 0.5
        let ctrl: CGFloat = 0.16

        p.move(to: CGPoint(x: cx, y: rect.minY))
        p.addQuadCurve(to: CGPoint(x: rect.maxX, y: cy), control: CGPoint(x: cx + rx * ctrl, y: cy - ry * ctrl))
        p.addQuadCurve(to: CGPoint(x: cx, y: rect.maxY), control: CGPoint(x: cx + rx * ctrl, y: cy + ry * ctrl))
        p.addQuadCurve(to: CGPoint(x: rect.minX, y: cy), control: CGPoint(x: cx - rx * ctrl, y: cy + ry * ctrl))
        p.addQuadCurve(to: CGPoint(x: cx, y: rect.minY), control: CGPoint(x: cx - rx * ctrl, y: cy - ry * ctrl))
        p.closeSubpath()
        return p
    }
}
