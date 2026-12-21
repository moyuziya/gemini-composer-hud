import ComposerHUDCore
import SwiftUI

/// Bespoke 16-state (4 Seasons × 4 Dayparts) procedural atmospheric overlay that hugs the composer card:
/// - Sculpted top ridge (snowdrift / sakura mist & blossoms / jade water wave & dew / amber clouds & ginkgo-maple leaves)
/// - Inner-corner translucent botanical & fractal-frost filigree (strictly edge-masked so typing area stays 100% clear)
/// - Time-of-day solar lighting (Dawn rose-gold / Daylight crisp / Dusk sunset rim / Night moonlight, stars & fireflies)
/// - Subtle 30fps animated micro-particles (auto-paused when unfocused or disabled).
struct SeasonalAtmosphereView: View {
    let cardRect: CGRect
    let cornerRadius: CGFloat
    let palette: SeasonalAtmospherePalette
    let animateParticles: Bool
    var intensity: AtmosphereIntensity = .balanced
    /// Optional fixed timestamp for deterministic offscreen showcase rendering.
    var staticTime: TimeInterval? = nil

    var body: some View {
        Group {
            if let fixed = staticTime {
                atmosphereCanvas(time: fixed)
            } else {
                TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !animateParticles)) { timeline in
                    atmosphereCanvas(time: animateParticles ? timeline.date.timeIntervalSinceReferenceDate : 12.0)
                }
            }
        }
        .opacity(min(1.0, intensity.opacityMultiplier))
        .allowsHitTesting(false)
    }

    private func atmosphereCanvas(time: TimeInterval) -> some View {
        Canvas { ctx, _ in
            guard cardRect.width > 120, cardRect.height > 40 else { return }

            // 1. Top outer ridge sculpted along the upper lip of the composer card
            drawTopRidge(in: &ctx, rect: cardRect, cr: cornerRadius, palette: palette, time: time)

            // 2. Inner-corner bezel filigree & mist: strictly Even-Odd masked OUTSIDE the inner typing/button safe rect
            // so placeholder text ("Ask anything..."), `+`, model selector, and dark Send button stay 100% razor-sharp!
            ctx.drawLayer { innerCtx in
                var bezelClip = Path(roundedRect: cardRect, cornerRadius: cornerRadius, style: .continuous)
                let safeRect = cardRect.insetBy(dx: 13.5, dy: 9.5)
                if safeRect.width > 60, safeRect.height > 24 {
                    let innerCR = max(6, cornerRadius - 9.0)
                    bezelClip.addRoundedRect(in: safeRect, cornerSize: CGSize(width: innerCR, height: innerCR), style: .continuous)
                }
                innerCtx.clip(to: bezelClip, style: FillStyle(eoFill: true))
                drawCornerAtmosphere(in: &innerCtx, rect: cardRect, cr: cornerRadius, palette: palette, time: time)
            }

            // 3. Top seasonal botanical / crystalline ornaments perched lightly on the ridge
            drawTopOrnaments(in: &ctx, rect: cardRect, cr: cornerRadius, palette: palette, time: time)

            // 4. Daypart sky glints (dawn warmth / dusk sunset rim / night starlight)
            drawDaypartLighting(in: &ctx, rect: cardRect, cr: cornerRadius, palette: palette, time: time)

            // 5. Drifting micro-particles (petals / dew-fireflies / autumn leaves / snow motes)
            drawMicroParticles(in: &ctx, rect: cardRect, palette: palette, time: time)
        }
    }

    // MARK: - 1. Top Sculpted Ridge (Dual-layer Snow / Sakura Mist / Water Wave / Autumn Cloud)

    private func drawTopRidge(
        in ctx: inout GraphicsContext,
        rect: CGRect,
        cr: CGFloat,
        palette: SeasonalAtmospherePalette,
        time: TimeInterval
    ) {
        let startX = rect.minX + cr * 0.45
        let endX = rect.maxX - cr * 0.45
        let span = max(1, endX - startX)
        let baseY = rect.minY + 1.5

        let phaseShift: Double = {
            switch palette.season {
            case .summer: return time * 0.65
            case .spring: return time * 0.22
            case .autumn: return time * 0.16
            case .winter: return 0.0
            }
        }()

        // Back layer (depth & shadow silhouette — mimics the cool blue ridge behind snow in screenshot)
        let backPath = buildRidgePath(
            startX: startX,
            endX: endX,
            baseY: baseY,
            maxHeight: ridgeHeight(for: palette.season, layer: 0),
            season: palette.season,
            layer: 0,
            phase: phaseShift
        )
        let backGrad = Gradient(colors: [
            Color(rgba: palette.ridgeBack),
            Color(rgba: palette.ridgeBack.withAlpha(palette.ridgeBack.a * 0.55)),
            Color(rgba: palette.ridgeShadow.withAlpha(0.05))
        ])
        ctx.fill(
            backPath,
            with: .linearGradient(
                backGrad,
                startPoint: CGPoint(x: rect.midX, y: baseY - 14),
                endPoint: CGPoint(x: rect.midX, y: baseY + 3)
            )
        )

        // Front layer (luminous snow / pastel sakura / turquoise crest / amber mist)
        let frontPath = buildRidgePath(
            startX: startX + 3,
            endX: endX - 3,
            baseY: baseY + 0.5,
            maxHeight: ridgeHeight(for: palette.season, layer: 1),
            season: palette.season,
            layer: 1,
            phase: phaseShift * 1.15 + 0.8
        )
        let frontGrad = Gradient(colors: [
            Color(rgba: palette.ridgeHighlight),
            Color(rgba: palette.ridgeFront),
            Color(rgba: palette.ridgeFront.withAlpha(palette.ridgeFront.a * 0.25))
        ])
        ctx.fill(
            frontPath,
            with: .linearGradient(
                frontGrad,
                startPoint: CGPoint(x: rect.midX, y: baseY - 10),
                endPoint: CGPoint(x: rect.midX, y: baseY + 3)
            )
        )

        // Crisp luminous rim stroke along the top crest (shifts color with Dawn / Day / Dusk / Night!)
        let crestLine = buildRidgeCrestLine(
            startX: startX + 4,
            endX: endX - 4,
            baseY: baseY + 0.5,
            maxHeight: ridgeHeight(for: palette.season, layer: 1),
            season: palette.season,
            phase: phaseShift * 1.15 + 0.8
        )
        let rimStops: [Gradient.Stop] = {
            switch palette.daypart {
            case .dawn:
                return [
                    .init(color: Color(rgba: palette.ridgeHighlight.withAlpha(0.95)), location: 0.0),
                    .init(color: Color(rgba: palette.accentSecondary.withAlpha(0.85)), location: 0.35),
                    .init(color: Color(rgba: palette.ridgeHighlight.withAlpha(0.50)), location: 1.0)
                ]
            case .dusk:
                return [
                    .init(color: Color(rgba: palette.ridgeBack.withAlpha(0.55)), location: 0.0),
                    .init(color: Color(rgba: palette.ridgeHighlight.withAlpha(0.95)), location: 0.65),
                    .init(color: Color(rgba: palette.accentSecondary.withAlpha(0.90)), location: 1.0)
                ]
            case .night:
                return [
                    .init(color: Color(rgba: palette.ridgeHighlight.withAlpha(0.35)), location: 0.0),
                    .init(color: Color(rgba: palette.ridgeHighlight.withAlpha(0.92)), location: 0.50),
                    .init(color: Color(rgba: palette.ridgeHighlight.withAlpha(0.35)), location: 1.0)
                ]
            case .daylight:
                return [
                    .init(color: Color(rgba: palette.ridgeHighlight.withAlpha(0.65)), location: 0.0),
                    .init(color: Color(rgba: palette.ridgeHighlight.withAlpha(0.96)), location: 0.5),
                    .init(color: Color(rgba: palette.ridgeHighlight.withAlpha(0.65)), location: 1.0)
                ]
            }
        }()
        ctx.stroke(
            crestLine,
            with: .linearGradient(
                Gradient(stops: rimStops),
                startPoint: CGPoint(x: startX, y: baseY),
                endPoint: CGPoint(x: startX + span, y: baseY)
            ),
            style: StrokeStyle(lineWidth: 1.15, lineCap: .round, lineJoin: .round)
        )
    }

    private func ridgeHeight(for season: Season, layer: Int) -> CGFloat {
        switch (season, layer) {
        case (.winter, 0): return 11.5
        case (.winter, _): return 7.6
        case (.spring, 0): return 9.6
        case (.spring, _): return 6.4
        case (.summer, 0): return 8.8
        case (.summer, _): return 5.8
        case (.autumn, 0): return 9.6
        case (.autumn, _): return 6.4
        }
    }

    private func ridgeYOffset(t: Double, season: Season, layer: Int, phase: Double) -> CGFloat {
        // Plateau envelope: rises swiftly over the outer 6% shoulders and holds FULL sculpted width across 88% of the top lip!
        let ramp = 0.065
        let env: Double
        if t < ramp {
            env = 0.5 - 0.5 * cos(Double.pi * (t / ramp))
        } else if t > (1.0 - ramp) {
            env = 0.5 - 0.5 * cos(Double.pi * ((1.0 - t) / ramp))
        } else {
            env = 1.0
        }

        let wave: Double
        switch season {
        case .winter:
            // Full-width sculpted multi-peak snowdrift ridge matching & refining the screenshot's iconic snow lip
            if layer == 0 {
                wave = 0.78 + 0.14 * sin(t * 28.0 + 0.3) + 0.08 * cos(t * 54.0 - 0.8)
            } else {
                wave = 0.72 + 0.17 * sin(t * 34.0 + 1.4) + 0.11 * sin(t * 62.0 + 0.3)
            }
        case .spring:
            // Full-width billowing sakura mist ridge
            wave = 0.74 + 0.16 * abs(sin(t * 22.0 + phase * 0.35)) + 0.10 * sin(t * 42.0 + 0.6)
        case .summer:
            // Full-width silky rippling jade water surface wave
            wave = 0.72 + 0.17 * sin(t * 32.0 + phase) + 0.11 * cos(t * 56.0 - phase * 0.7)
        case .autumn:
            // Full-width sweeping golden cloud & wind drift
            wave = 0.75 + 0.15 * sin(t * 18.0 + 0.7 + phase * 0.3) + 0.10 * cos(t * 36.0 - 0.4)
        }
        return CGFloat(env * max(0.10, wave))
    }

    private func buildRidgePath(
        startX: CGFloat,
        endX: CGFloat,
        baseY: CGFloat,
        maxHeight: CGFloat,
        season: Season,
        layer: Int,
        phase: Double
    ) -> Path {
        let steps = 72
        var path = Path()
        path.move(to: CGPoint(x: startX, y: baseY + 1.5))
        for i in 0 ... steps {
            let t = Double(i) / Double(steps)
            let x = startX + CGFloat(t) * (endX - startX)
            let h = ridgeYOffset(t: t, season: season, layer: layer, phase: phase) * maxHeight
            path.addLine(to: CGPoint(x: x, y: baseY - h))
        }
        path.addLine(to: CGPoint(x: endX, y: baseY + 1.5))
        path.closeSubpath()
        return path
    }

    private func buildRidgeCrestLine(
        startX: CGFloat,
        endX: CGFloat,
        baseY: CGFloat,
        maxHeight: CGFloat,
        season: Season,
        phase: Double
    ) -> Path {
        let steps = 72
        var path = Path()
        for i in 0 ... steps {
            let t = Double(i) / Double(steps)
            let x = startX + CGFloat(t) * (endX - startX)
            let h = ridgeYOffset(t: t, season: season, layer: 1, phase: phase) * maxHeight
            let pt = CGPoint(x: x, y: baseY - h)
            if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
        }
        return path
    }

    // MARK: - 2. Inner-Corner Filigree & Mist (Strictly Edge-Masked so Center Stays Crystal Clear)

    private func drawCornerAtmosphere(
        in ctx: inout GraphicsContext,
        rect: CGRect,
        cr: CGFloat,
        palette: SeasonalAtmospherePalette,
        time: TimeInterval
    ) {
        let cornerRadiusReach = min(rect.width * 0.22, 138)
        let corners: [(origin: CGPoint, dirX: CGFloat, dirY: CGFloat, seed: Int)] = [
            (CGPoint(x: rect.minX, y: rect.minY), 1, 1, 11),
            (CGPoint(x: rect.maxX, y: rect.minY), -1, 1, 23),
            (CGPoint(x: rect.minX, y: rect.maxY), 1, -1, 37),
            (CGPoint(x: rect.maxX, y: rect.maxY), -1, -1, 53)
        ]

        // Soft top-edge cool/warm mist wash (extremely gentle, 18pt band)
        let topWashRect = CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: min(24, rect.height * 0.28))
        ctx.fill(
            Path(topWashRect),
            with: .linearGradient(
                Gradient(colors: [
                    Color(rgba: palette.cornerMist.withAlpha(palette.cornerMist.a * 0.72)),
                    Color(rgba: palette.cornerMist.withAlpha(0.0))
                ]),
                startPoint: CGPoint(x: rect.midX, y: rect.minY),
                endPoint: CGPoint(x: rect.midX, y: topWashRect.maxY)
            )
        )

        for corner in corners {
            // Soft corner mist vignette
            let mistGrad = Gradient(colors: [
                Color(rgba: palette.cornerMist),
                Color(rgba: palette.cornerMist.withAlpha(palette.cornerMist.a * 0.38)),
                Color(rgba: palette.cornerMist.withAlpha(0.0))
            ])
            let mistBox = CGRect(
                x: corner.origin.x - cornerRadiusReach,
                y: corner.origin.y - cornerRadiusReach * 0.75,
                width: cornerRadiusReach * 2,
                height: cornerRadiusReach * 1.5
            )
            ctx.fill(
                Path(ellipseIn: mistBox),
                with: .radialGradient(
                    mistGrad,
                    center: corner.origin,
                    startRadius: 2,
                    endRadius: cornerRadiusReach * 0.92
                )
            )

            // Season-specific corner micro-art
            switch palette.season {
            case .winter:
                drawFractalFrostCorner(in: &ctx, origin: corner.origin, dirX: corner.dirX, dirY: corner.dirY, scale: cornerRadiusReach * 0.56, palette: palette, seed: corner.seed)
            case .spring:
                drawSakuraCornerFiligree(in: &ctx, origin: corner.origin, dirX: corner.dirX, dirY: corner.dirY, scale: cornerRadiusReach * 0.52, palette: palette, seed: corner.seed)
            case .summer:
                drawSummerCausticBambooCorner(in: &ctx, origin: corner.origin, dirX: corner.dirX, dirY: corner.dirY, scale: cornerRadiusReach * 0.54, palette: palette, time: time, seed: corner.seed)
            case .autumn:
                drawAutumnVeinCorner(in: &ctx, origin: corner.origin, dirX: corner.dirX, dirY: corner.dirY, scale: cornerRadiusReach * 0.54, palette: palette, seed: corner.seed)
            }
        }
    }

    /// Winter: rich layered dendritic frost ferns, hairline ice-crack crystals, and glacial corner mist.
    private func drawFractalFrostCorner(
        in ctx: inout GraphicsContext,
        origin: CGPoint,
        dirX: CGFloat,
        dirY: CGFloat,
        scale: CGFloat,
        palette: SeasonalAtmospherePalette,
        seed: Int
    ) {
        let primaryAngles: [Double] = [0.08, 0.24, 0.44, 0.66, 0.88, 1.12, 1.34, 1.48]
        for (idx, baseAngle) in primaryAngles.enumerated() {
            let lengthFactor = (idx % 3 == 0) ? 1.18 : ((idx % 2 == 0) ? 0.92 : 0.68)
            let len = scale * CGFloat(lengthFactor) * (idx == 0 || idx == 7 ? 1.05 : 0.82)
            let angle = baseAngle + Double((seed + idx * 7) % 5 - 2) * 0.025
            let end = CGPoint(
                x: origin.x + dirX * cos(angle) * len,
                y: origin.y + dirY * sin(angle) * len * 0.74
            )

            var stem = Path()
            stem.move(to: origin)
            stem.addLine(to: end)
            ctx.stroke(
                stem,
                with: .linearGradient(
                    Gradient(colors: [
                        Color(rgba: palette.cornerFiligreePrimary.withAlpha(min(0.82, palette.cornerFiligreePrimary.a * 1.25))),
                        Color(rgba: palette.cornerFiligreeSecondary.withAlpha(0.32)),
                        Color(rgba: palette.cornerFiligreePrimary.withAlpha(0.0))
                    ]),
                    startPoint: origin,
                    endPoint: end
                ),
                style: StrokeStyle(lineWidth: idx % 3 == 0 ? 1.1 : 0.72, lineCap: .round)
            )

            // 60-degree dendritic crystalline side spurs + secondary frost needles
            let branchSteps = idx % 2 == 0 ? 5 : 3
            for b in 1 ... branchSteps {
                let frac = CGFloat(b) / CGFloat(branchSteps + 1)
                let p = CGPoint(
                    x: origin.x + (end.x - origin.x) * frac,
                    y: origin.y + (end.y - origin.y) * frac
                )
                let spurLen = len * (1.0 - frac * 0.58) * 0.30
                let alpha = (1.0 - Double(frac) * 0.65) * min(0.78, palette.cornerFiligreePrimary.a * 1.15)
                for sign in [-1.0, 1.0] {
                    let bAngle = angle + sign * 0.54
                    let tip = CGPoint(
                        x: p.x + dirX * cos(bAngle) * spurLen,
                        y: p.y + dirY * sin(bAngle) * spurLen * 0.78
                    )
                    var spur = Path()
                    spur.move(to: p)
                    spur.addLine(to: tip)
                    ctx.stroke(
                        spur,
                        with: .color(Color(rgba: palette.cornerFiligreeSecondary.withAlpha(alpha))),
                        style: StrokeStyle(lineWidth: 0.62, lineCap: .round)
                    )
                }
            }
        }

        // Delicate frosted-glass crystalline facet tucked cleanly in the outer corner bezel spandrel (<= 11pt inward)
        let crystalCenter = CGPoint(x: origin.x + dirX * 9.5, y: origin.y + dirY * 8.5)
        drawSnowCrystal(in: &ctx, center: crystalCenter, radius: 5.0, color: palette.cornerFiligreePrimary.withAlpha(0.80))
        let microCenter = CGPoint(x: origin.x + dirX * 26.0, y: origin.y + dirY * 5.0)
        drawSnowCrystal(in: &ctx, center: microCenter, radius: 3.0, color: palette.cornerFiligreeSecondary.withAlpha(0.68))
    }

    /// Spring: graceful sakura twig & translucent 5-petal blossoms tucked into the corners.
    private func drawSakuraCornerFiligree(
        in ctx: inout GraphicsContext,
        origin: CGPoint,
        dirX: CGFloat,
        dirY: CGFloat,
        scale: CGFloat,
        palette: SeasonalAtmospherePalette,
        seed: Int
    ) {
        // Curved slender branch hugging corner
        var twig = Path()
        let p0 = CGPoint(x: origin.x + dirX * 2, y: origin.y + dirY * 4)
        let ctrl = CGPoint(x: origin.x + dirX * scale * 0.45, y: origin.y + dirY * scale * 0.14)
        let p1 = CGPoint(x: origin.x + dirX * scale * 0.92, y: origin.y + dirY * scale * 0.34)
        twig.move(to: p0)
        twig.addQuadCurve(to: p1, control: ctrl)
        ctx.stroke(
            twig,
            with: .linearGradient(
                Gradient(colors: [
                    Color(rgba: palette.cornerFiligreePrimary.withAlpha(0.55)),
                    Color(rgba: palette.cornerFiligreePrimary.withAlpha(0.05))
                ]),
                startPoint: p0,
                endPoint: p1
            ),
            style: StrokeStyle(lineWidth: 1.0, lineCap: .round)
        )

        // Two translucent sakura blooms + fresh green sprout leaf tucked inside outer corner bezel
        drawSakuraBlossom(
            in: &ctx,
            center: CGPoint(x: origin.x + dirX * 10.5, y: origin.y + dirY * 8.0),
            radius: 5.8,
            rotation: Double(seed) * 0.4,
            petalColor: palette.accentPrimary.withAlpha(0.58),
            coreColor: palette.accentSecondary.withAlpha(0.72)
        )
        drawSakuraBlossom(
            in: &ctx,
            center: CGPoint(x: origin.x + dirX * 26.0, y: origin.y + dirY * 5.2),
            radius: 3.8,
            rotation: Double(seed) * 0.9,
            petalColor: palette.accentPrimary.withAlpha(0.45),
            coreColor: palette.accentSecondary.withAlpha(0.60)
        )
        drawPointedLeaf(
            in: &ctx,
            anchor: CGPoint(x: origin.x + dirX * 18.0, y: origin.y + dirY * 5.5),
            angle: dirX > 0 ? (dirY > 0 ? 0.35 : -0.35) : (dirY > 0 ? 2.75 : -2.75),
            length: 11,
            width: 3.6,
            color: palette.cornerFiligreeSecondary.withAlpha(0.54)
        )
    }

    /// Summer: bamboo leaves + shimmering water caustic arcs in corners.
    private func drawSummerCausticBambooCorner(
        in ctx: inout GraphicsContext,
        origin: CGPoint,
        dirX: CGFloat,
        dirY: CGFloat,
        scale: CGFloat,
        palette: SeasonalAtmospherePalette,
        time: TimeInterval,
        seed: Int
    ) {
        // Concentric water ripple caustic arcs
        for ring in 1 ... 3 {
            let r = CGFloat(ring) * (scale * 0.28) + CGFloat(sin(time * 0.9 + Double(ring + seed))) * 1.4
            let arcRect = CGRect(x: origin.x - r, y: origin.y - r * 0.72, width: r * 2, height: r * 1.44)
            let alpha = max(0.05, 0.28 - Double(ring) * 0.07)
            ctx.stroke(
                Path(ellipseIn: arcRect),
                with: .color(Color(rgba: palette.cornerFiligreeSecondary.withAlpha(alpha))),
                style: StrokeStyle(lineWidth: 0.75, dash: ring == 2 ? [6, 5] : [])
            )
        }

        // Slender bamboo leaves fanning cleanly from corner
        let angles: [Double] = [0.22, 0.52, 0.88]
        for (i, a) in angles.enumerated() {
            let actualAngle = atan2(Double(dirY) * sin(a), Double(dirX) * cos(a))
            drawPointedLeaf(
                in: &ctx,
                anchor: CGPoint(x: origin.x + dirX * 5, y: origin.y + dirY * 5),
                angle: actualAngle,
                length: scale * (i == 1 ? 0.54 : 0.40),
                width: 4.2,
                color: palette.cornerFiligreePrimary.withAlpha(i == 1 ? 0.34 : 0.24)
            )
        }
    }

    /// Autumn: fine etched leaf veins + translucent ginkgo/maple silhouette in corners.
    private func drawAutumnVeinCorner(
        in ctx: inout GraphicsContext,
        origin: CGPoint,
        dirX: CGFloat,
        dirY: CGFloat,
        scale: CGFloat,
        palette: SeasonalAtmospherePalette,
        seed: Int
    ) {
        // Radial golden vein lines
        for i in 0 ..< 5 {
            let a = 0.16 + Double(i) * 0.28
            let len = scale * (i % 2 == 0 ? 0.78 : 0.56)
            let tip = CGPoint(x: origin.x + dirX * cos(a) * len, y: origin.y + dirY * sin(a) * len * 0.74)
            var vein = Path()
            vein.move(to: origin)
            vein.addQuadCurve(
                to: tip,
                control: CGPoint(x: (origin.x + tip.x) * 0.5 + dirX * 4, y: (origin.y + tip.y) * 0.5)
            )
            ctx.stroke(
                vein,
                with: .linearGradient(
                    Gradient(colors: [
                        Color(rgba: palette.cornerFiligreePrimary.withAlpha(0.48)),
                        Color(rgba: palette.cornerFiligreeSecondary.withAlpha(0.0))
                    ]),
                    startPoint: origin,
                    endPoint: tip
                ),
                style: StrokeStyle(lineWidth: 0.75, lineCap: .round)
            )
        }

        // Translucent ginkgo fan tucked cleanly inside the corner bezel spandrel
        drawGinkgoLeaf(
            in: &ctx,
            center: CGPoint(x: origin.x + dirX * 10.5, y: origin.y + dirY * 8.0),
            size: 10.5,
            rotation: dirX > 0 ? (dirY > 0 ? 0.75 : -0.75) : (dirY > 0 ? 2.35 : -2.35),
            color: palette.accentSecondary.withAlpha(0.52)
        )
        _ = seed
    }

    // MARK: - 3. Top Ornaments Perched Gently on the Ridge

    private func drawTopOrnaments(
        in ctx: inout GraphicsContext,
        rect: CGRect,
        cr: CGFloat,
        palette: SeasonalAtmospherePalette,
        time: TimeInterval
    ) {
        let leftX = rect.minX + cr + 18
        let rightX = rect.maxX - cr - 22
        let topY = rect.minY - 1.5

        switch palette.season {
        case .spring:
            // Delicate miniature blossoms nestled on left & right shoulders of the sakura ridge
            drawSakuraBlossom(in: &ctx, center: CGPoint(x: leftX, y: topY - 2), radius: 5.5, rotation: 0.2 + sin(time * 0.5) * 0.06, petalColor: palette.accentPrimary, coreColor: palette.accentSecondary)
            drawSakuraBlossom(in: &ctx, center: CGPoint(x: leftX + 14, y: topY - 4), radius: 3.8, rotation: 1.1, petalColor: palette.ridgeHighlight.withAlpha(0.92), coreColor: palette.accentPrimary)
            drawSakuraBlossom(in: &ctx, center: CGPoint(x: rightX, y: topY - 2.5), radius: 5.2, rotation: -0.4 - sin(time * 0.45) * 0.06, petalColor: palette.accentPrimary, coreColor: palette.accentSecondary)
            drawPointedLeaf(in: &ctx, anchor: CGPoint(x: rightX - 9, y: topY - 1), angle: -2.4, length: 9, width: 3.2, color: palette.accentSecondary.withAlpha(0.75))

        case .summer:
            // Glistening translucent dew beads perched along the jade wave crest
            let dewPositions: [CGFloat] = [0.14, 0.34, 0.62, 0.84]
            for (i, frac) in dewPositions.enumerated() {
                let x = rect.minX + cr + (rect.width - cr * 2) * frac
                let r: CGFloat = i % 2 == 0 ? 2.6 : 1.9
                let y = topY - 2.5 - CGFloat(sin(time * 1.1 + Double(i) * 1.6)) * 0.8
                let bead = Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
                ctx.fill(bead, with: .color(Color(rgba: palette.accentPrimary.withAlpha(0.55))))
                let glint = Path(ellipseIn: CGRect(x: x - r * 0.45, y: y - r * 0.55, width: r * 0.7, height: r * 0.7))
                ctx.fill(glint, with: .color(Color(rgba: palette.ridgeHighlight.withAlpha(0.95))))
            }

        case .autumn:
            // Perched miniature crimson maple & golden ginkgo leaves on top ridge shoulders
            drawGinkgoLeaf(in: &ctx, center: CGPoint(x: leftX + 4, y: topY - 3.5), size: 9.5, rotation: -0.45, color: palette.accentSecondary)
            drawMapleLeaf(in: &ctx, center: CGPoint(x: rightX - 2, y: topY - 3.5), size: 9.0, rotation: 0.35, color: palette.accentPrimary)
            drawGinkgoLeaf(in: &ctx, center: CGPoint(x: rect.minX + rect.width * 0.68, y: topY - 3.0), size: 7.0, rotation: 0.25, color: palette.accentSecondary.withAlpha(0.85))

        case .winter:
            // Subtle sunlit/moonlit crystalline snow stars resting on the peaks
            let sparkleFracs: [CGFloat] = [0.16, 0.46, 0.79]
            for (i, frac) in sparkleFracs.enumerated() {
                let x = rect.minX + cr + (rect.width - cr * 2) * frac
                let pulse = 0.55 + 0.45 * sin(time * 1.8 + Double(i) * 2.1)
                drawFourPointStar(
                    in: &ctx,
                    center: CGPoint(x: x, y: topY - 5.5),
                    radius: i == 1 ? 4.2 : 3.2,
                    color: palette.ridgeHighlight.withAlpha(0.82 * pulse)
                )
            }
        }
    }

    // MARK: - 4. Daypart Solar & Night Lighting

    private func drawDaypartLighting(
        in ctx: inout GraphicsContext,
        rect: CGRect,
        cr: CGFloat,
        palette: SeasonalAtmospherePalette,
        time: TimeInterval
    ) {
        switch palette.daypart {
        case .dawn:
            // Sunrise champagne-gold rim kiss clipped strictly to the upper outer bezel frame (never hazy over text!)
            ctx.drawLayer { layerCtx in
                var bezelClip = Path(roundedRect: rect, cornerRadius: cr, style: .continuous)
                let safeRect = rect.insetBy(dx: 13.5, dy: 9.5)
                if safeRect.width > 60, safeRect.height > 24 {
                    bezelClip.addRoundedRect(in: safeRect, cornerSize: CGSize(width: max(6, cr - 9), height: max(6, cr - 9)), style: .continuous)
                }
                layerCtx.clip(to: bezelClip, style: FillStyle(eoFill: true))
                let sunOrigin = CGPoint(x: rect.minX + cr + 10, y: rect.minY)
                let glowRect = CGRect(x: rect.minX, y: rect.minY, width: min(rect.width * 0.55, 220), height: min(rect.height * 0.55, 42))
                layerCtx.fill(
                    Path(glowRect),
                    with: .radialGradient(
                        Gradient(colors: [
                            Color(hex: 0xFFE3B3, alpha: 0.44),
                            Color(hex: 0xFFD4C4, alpha: 0.16),
                            Color.clear
                        ]),
                        center: sunOrigin,
                        startRadius: 2,
                        endRadius: min(rect.width * 0.45, 165)
                    )
                )
            }

        case .dusk:
            // Sunset apricot-gold rim kiss clipped strictly to the outer bezel frame (zero text haze!)
            ctx.drawLayer { layerCtx in
                var bezelClip = Path(roundedRect: rect, cornerRadius: cr, style: .continuous)
                let safeRect = rect.insetBy(dx: 13.5, dy: 9.5)
                if safeRect.width > 60, safeRect.height > 24 {
                    bezelClip.addRoundedRect(in: safeRect, cornerSize: CGSize(width: max(6, cr - 9), height: max(6, cr - 9)), style: .continuous)
                }
                layerCtx.clip(to: bezelClip, style: FillStyle(eoFill: true))
                let sunsetOrigin = CGPoint(x: rect.maxX - cr - 14, y: rect.minY)
                let rightBand = CGRect(x: rect.midX - 40, y: rect.minY, width: rect.width * 0.5 + 40, height: min(rect.height * 0.58, 44))
                layerCtx.fill(
                    Path(rightBand),
                    with: .radialGradient(
                        Gradient(colors: [
                            Color(hex: 0xFFCE8A, alpha: 0.48),
                            Color(hex: 0xF5A8A0, alpha: 0.18),
                            Color.clear
                        ]),
                        center: sunsetOrigin,
                        startRadius: 2,
                        endRadius: min(rect.width * 0.48, 175)
                    )
                )
            }

        case .night:
            // Delicate crescent moonlight halo tucked cleanly above the ridge + twinkling micro stars
            let moonCenter = CGPoint(x: rect.maxX - cr - 34, y: rect.minY - 11)
            let moonHalo = CGRect(x: moonCenter.x - 36, y: moonCenter.y - 14, width: 72, height: 28)
            ctx.fill(
                Path(ellipseIn: moonHalo),
                with: .radialGradient(
                    Gradient(colors: [
                        Color(rgba: palette.ridgeHighlight.withAlpha(0.30)),
                        Color(rgba: palette.ridgeHighlight.withAlpha(0.0))
                    ]),
                    center: moonCenter,
                    startRadius: 1,
                    endRadius: 34
                )
            )
            // Twinkling stars along upper ridge
            let starCount = Int((palette.starDensity * 8).rounded())
            for i in 0 ..< max(0, starCount) {
                let frac = 0.08 + Double(i) * (0.84 / Double(max(1, starCount)))
                let sx = rect.minX + cr + (rect.width - cr * 2) * CGFloat(frac)
                let sy = rect.minY - 9.0 - CGFloat((i * 5) % 8)
                let twinkle = 0.35 + 0.65 * (0.5 + 0.5 * sin(time * 2.2 + Double(i) * 1.7))
                drawFourPointStar(
                    in: &ctx,
                    center: CGPoint(x: sx, y: sy),
                    radius: (i % 3 == 0) ? 3.2 : 2.1,
                    color: palette.ridgeHighlight.withAlpha(0.85 * twinkle)
                )
            }

        case .daylight:
            break
        }
    }

    // MARK: - 5. Subtle Drifting Micro-Particles (Zero Clutter, Ultra-Delicate)

    private func drawMicroParticles(
        in ctx: inout GraphicsContext,
        rect: CGRect,
        palette: SeasonalAtmospherePalette,
        time: TimeInterval
    ) {
        let isFireflies = (palette.season == .summer && (palette.daypart == .dusk || palette.daypart == .night))
        let baseCount = isFireflies ? 7 : 6
        let count = max(3, Int((Double(baseCount) * intensity.particleCountMultiplier).rounded()))

        for i in 0 ..< count {
            let seed = Double(i) * 1.6180339
            if isFireflies {
                // Softly bobbing warm luminescent fireflies hugging left/right/top margins
                let t = time * (0.45 + Double(i % 3) * 0.14) + seed * 4.0
                let baseFrac = 0.06 + (Double(i) / Double(count)) * 0.88
                let x = rect.minX + rect.width * CGFloat(baseFrac) + CGFloat(sin(t) * 14)
                let y = rect.minY - 4 + CGFloat(cos(t * 1.3) * 8) + (i % 2 == 0 ? 6 : -3)
                let glowPulse = 0.35 + 0.65 * pow(0.5 + 0.5 * sin(time * 2.1 + seed * 5.0), 1.6)
                let haloR: CGFloat = 7.5
                ctx.fill(
                    Path(ellipseIn: CGRect(x: x - haloR, y: y - haloR, width: haloR * 2, height: haloR * 2)),
                    with: .radialGradient(
                        Gradient(colors: [
                            Color(rgba: palette.particleGlow.withAlpha(0.70 * glowPulse)),
                            Color(rgba: palette.particleGlow.withAlpha(0.0))
                        ]),
                        center: CGPoint(x: x, y: y),
                        startRadius: 0.5,
                        endRadius: haloR
                    )
                )
                ctx.fill(
                    Path(ellipseIn: CGRect(x: x - 1.6, y: y - 1.6, width: 3.2, height: 3.2)),
                    with: .color(Color(rgba: palette.particleColor.withAlpha(0.95 * glowPulse)))
                )
            } else {
                // Gentle diagonal drift along the top edge & upper corners (fades before reaching typing line)
                let cycle = 7.5 + Double(i % 3) * 2.2
                let progress = ((time + seed * 3.1).truncatingRemainder(dividingBy: cycle)) / cycle
                let fade = sin(Double.pi * progress)
                let startFrac = 0.08 + Double(i) * 0.15
                let x = rect.minX + rect.width * CGFloat(startFrac) + CGFloat(progress * 38.0 + sin(progress * 6.0 + seed) * 5.0)
                let y = rect.minY - 11.0 + CGFloat(progress * 26.0)
                let alpha = fade * palette.particleColor.a * 0.78
                guard alpha > 0.04 else { continue }

                switch palette.season {
                case .spring:
                    drawSinglePetal(in: &ctx, center: CGPoint(x: x, y: y), length: 5.0, width: 2.8, rotation: progress * 3.2 + seed, color: palette.particleColor.withAlpha(alpha))
                case .summer:
                    let r: CGFloat = 2.0
                    ctx.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .color(Color(rgba: palette.particleColor.withAlpha(alpha))))
                case .autumn:
                    if i % 2 == 0 {
                        drawGinkgoLeaf(in: &ctx, center: CGPoint(x: x, y: y), size: 5.5, rotation: progress * 3.8 + seed, color: palette.accentSecondary.withAlpha(alpha))
                    } else {
                        drawSinglePetal(in: &ctx, center: CGPoint(x: x, y: y), length: 5.5, width: 3.0, rotation: progress * 4.2 + seed, color: palette.accentPrimary.withAlpha(alpha))
                    }
                case .winter:
                    let r: CGFloat = (i % 2 == 0) ? 2.1 : 1.4
                    ctx.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .color(Color(rgba: palette.particleColor.withAlpha(alpha))))
                }
            }
        }
    }

    // MARK: - Botanical & Crystalline Micro-Primitives

    private func drawSakuraBlossom(
        in ctx: inout GraphicsContext,
        center: CGPoint,
        radius: CGFloat,
        rotation: Double,
        petalColor: RGBAColor,
        coreColor: RGBAColor
    ) {
        for p in 0 ..< 5 {
            let angle = rotation + Double(p) * (2.0 * Double.pi / 5.0)
            let pCenter = CGPoint(
                x: center.x + cos(angle) * radius * 0.56,
                y: center.y + sin(angle) * radius * 0.56
            )
            drawSinglePetal(in: &ctx, center: pCenter, length: radius * 0.92, width: radius * 0.54, rotation: angle, color: petalColor)
        }
        let coreR = radius * 0.24
        ctx.fill(
            Path(ellipseIn: CGRect(x: center.x - coreR, y: center.y - coreR, width: coreR * 2, height: coreR * 2)),
            with: .color(Color(rgba: coreColor))
        )
    }

    private func drawSinglePetal(
        in ctx: inout GraphicsContext,
        center: CGPoint,
        length: CGFloat,
        width: CGFloat,
        rotation: Double,
        color: RGBAColor
    ) {
        var path = Path()
        let halfL = length * 0.5
        let halfW = width * 0.5
        path.move(to: CGPoint(x: -halfL, y: 0))
        path.addQuadCurve(to: CGPoint(x: halfL, y: -halfW * 0.35), control: CGPoint(x: 0, y: -halfW * 1.15))
        path.addLine(to: CGPoint(x: halfL * 0.72, y: 0)) // classic cherry-petal notch
        path.addLine(to: CGPoint(x: halfL, y: halfW * 0.35))
        path.addQuadCurve(to: CGPoint(x: -halfL, y: 0), control: CGPoint(x: 0, y: halfW * 1.15))
        path.closeSubpath()

        let transform = CGAffineTransform(translationX: center.x, y: center.y)
            .rotated(by: CGFloat(rotation))
        ctx.fill(path.applying(transform), with: .color(Color(rgba: color)))
    }

    private func drawPointedLeaf(
        in ctx: inout GraphicsContext,
        anchor: CGPoint,
        angle: Double,
        length: CGFloat,
        width: CGFloat,
        color: RGBAColor
    ) {
        var path = Path()
        path.move(to: .zero)
        path.addQuadCurve(to: CGPoint(x: length, y: 0), control: CGPoint(x: length * 0.45, y: -width))
        path.addQuadCurve(to: .zero, control: CGPoint(x: length * 0.45, y: width))
        path.closeSubpath()

        let transform = CGAffineTransform(translationX: anchor.x, y: anchor.y)
            .rotated(by: CGFloat(angle))
        ctx.fill(path.applying(transform), with: .color(Color(rgba: color)))
    }

    private func drawGinkgoLeaf(
        in ctx: inout GraphicsContext,
        center: CGPoint,
        size: CGFloat,
        rotation: Double,
        color: RGBAColor
    ) {
        var path = Path()
        path.move(to: CGPoint(x: 0, y: size * 0.52)) // stem base
        path.addLine(to: CGPoint(x: 0, y: size * 0.20))
        path.addQuadCurve(to: CGPoint(x: -size * 0.55, y: -size * 0.25), control: CGPoint(x: -size * 0.35, y: size * 0.08))
        path.addQuadCurve(to: CGPoint(x: -size * 0.08, y: -size * 0.48), control: CGPoint(x: -size * 0.36, y: -size * 0.52))
        path.addLine(to: CGPoint(x: 0, y: -size * 0.26)) // center bilobed notch
        path.addLine(to: CGPoint(x: size * 0.08, y: -size * 0.48))
        path.addQuadCurve(to: CGPoint(x: size * 0.55, y: -size * 0.25), control: CGPoint(x: size * 0.36, y: -size * 0.52))
        path.addQuadCurve(to: CGPoint(x: 0, y: size * 0.20), control: CGPoint(x: size * 0.35, y: size * 0.08))
        path.closeSubpath()

        let transform = CGAffineTransform(translationX: center.x, y: center.y)
            .rotated(by: CGFloat(rotation))
        ctx.fill(path.applying(transform), with: .color(Color(rgba: color)))
    }

    private func drawMapleLeaf(
        in ctx: inout GraphicsContext,
        center: CGPoint,
        size: CGFloat,
        rotation: Double,
        color: RGBAColor
    ) {
        var path = Path()
        let pts: [(CGFloat, CGFloat)] = [
            (0, -0.56), (0.14, -0.22), (0.50, -0.24), (0.26, 0.02),
            (0.42, 0.28), (0.10, 0.22), (0, 0.52), (-0.10, 0.22),
            (-0.42, 0.28), (-0.26, 0.02), (-0.50, -0.24), (-0.14, -0.22)
        ]
        for (i, pt) in pts.enumerated() {
            let p = CGPoint(x: pt.0 * size, y: pt.1 * size)
            if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
        }
        path.closeSubpath()

        let transform = CGAffineTransform(translationX: center.x, y: center.y)
            .rotated(by: CGFloat(rotation))
        ctx.fill(path.applying(transform), with: .color(Color(rgba: color)))
    }

    private func drawSnowCrystal(
        in ctx: inout GraphicsContext,
        center: CGPoint,
        radius: CGFloat,
        color: RGBAColor
    ) {
        var path = Path()
        for i in 0 ..< 6 {
            let a = Double(i) * (Double.pi / 3.0)
            let tip = CGPoint(x: center.x + cos(a) * radius, y: center.y + sin(a) * radius)
            path.move(to: center)
            path.addLine(to: tip)
            let mid = CGPoint(x: center.x + cos(a) * radius * 0.62, y: center.y + sin(a) * radius * 0.62)
            for s in [-1.0, 1.0] {
                let sa = a + s * 0.6
                path.move(to: mid)
                path.addLine(to: CGPoint(x: mid.x + cos(sa) * radius * 0.30, y: mid.y + sin(sa) * radius * 0.30))
            }
        }
        ctx.stroke(path, with: .color(Color(rgba: color)), style: StrokeStyle(lineWidth: 0.65, lineCap: .round))
    }

    private func drawFourPointStar(
        in ctx: inout GraphicsContext,
        center: CGPoint,
        radius: CGFloat,
        color: RGBAColor
    ) {
        var path = Path()
        let inner = radius * 0.24
        path.move(to: CGPoint(x: center.x, y: center.y - radius))
        path.addQuadCurve(to: CGPoint(x: center.x + radius, y: center.y), control: CGPoint(x: center.x + inner, y: center.y - inner))
        path.addQuadCurve(to: CGPoint(x: center.x, y: center.y + radius), control: CGPoint(x: center.x + inner, y: center.y + inner))
        path.addQuadCurve(to: CGPoint(x: center.x - radius, y: center.y), control: CGPoint(x: center.x - inner, y: center.y + inner))
        path.addQuadCurve(to: CGPoint(x: center.x, y: center.y - radius), control: CGPoint(x: center.x - inner, y: center.y - inner))
        path.closeSubpath()
        ctx.fill(path, with: .color(Color(rgba: color)))
    }
}
