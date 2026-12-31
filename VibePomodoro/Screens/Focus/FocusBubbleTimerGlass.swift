import SwiftUI

struct BubbleGlassBackdrop: View {
    @Environment(\.colorScheme) private var colorScheme

    let phaseMorph: BubblePhaseMorph
    let sphereSize: CGFloat

    var body: some View {
        let isDark = colorScheme == .dark
        let bubbleShape = phaseMorph.shape
        let profile = phaseMorph.shellProfile(for: sphereSize)

        ZStack {
            if isDark {
                bubbleShape.fill(Color.black.opacity(0.26))
            } else {
                bubbleShape
                    .fill(Color(red: 0.90, green: 0.91, blue: 0.93).opacity(0.215))

                bubbleShape
                    .fill(Color.white.opacity(0.048))

                bubbleShape
                    .fill(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(0.15),
                                Color(red: 0.92, green: 0.93, blue: 0.95).opacity(0.12),
                                phaseMorph.tint.opacity(0.020)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )

                bubbleShape
                    .fill(
                        RadialGradient(
                            colors: [
                                Color.white.opacity(0.18),
                                Color.clear
                            ],
                            center: .topLeading,
                            startRadius: 0,
                            endRadius: sphereSize * 0.62
                        )
                    )

                bubbleShape
                    .fill(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(0.08),
                                Color.clear,
                                Color.black.opacity(0.02)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )

                bubbleShape
                    .fill(
                        RadialGradient(
                            colors: [
                                Color(red: 0.88, green: 0.89, blue: 0.91).opacity(0.06),
                                phaseMorph.tint.opacity(0.028),
                                Color.clear
                            ],
                            center: .bottom,
                            startRadius: sphereSize * 0.10,
                            endRadius: sphereSize * 0.50
                        )
                    )
            }

            Ellipse()
                .fill(
                    RadialGradient(
                        colors: [
                            phaseMorph.tint.opacity(isDark ? 0.08 : 0.05),
                            Color.clear
                        ],
                        center: .center,
                        startRadius: 0,
                        endRadius: profile.lowerCausticSize.width * 0.48
                    )
                )
                .frame(width: profile.lowerCausticSize.width, height: profile.lowerCausticSize.height)
                .blur(radius: isDark ? 16 : 12)
                .offset(profile.lowerCausticOffset)
                .mask(bubbleShape)

            if !isDark {
                Ellipse()
                    .fill(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(0.12),
                                Color.clear
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: profile.innerLensSize.width, height: profile.innerLensSize.height)
                    .blur(radius: 14)
                    .rotationEffect(.degrees(profile.innerLensRotation))
                    .offset(profile.innerLensOffset)
                    .mask {
                        bubbleShape
                            .fill(
                                LinearGradient(
                                    colors: [
                                        Color.white,
                                        Color.white.opacity(0.70),
                                        Color.clear
                                    ],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                    }

                Ellipse()
                    .fill(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(0.07),
                                phaseMorph.tint.opacity(0.05),
                                Color.clear
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: profile.sideRefractionSize.width, height: profile.sideRefractionSize.height)
                    .blur(radius: 11)
                    .rotationEffect(.degrees(profile.sideRefractionRotation))
                    .offset(profile.sideRefractionOffset)
                    .mask {
                        bubbleShape
                            .fill(
                                LinearGradient(
                                    colors: [
                                        Color.white,
                                        Color.white.opacity(0.82),
                                        Color.clear
                                    ],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                    }
            }
        }
        // Apply both shadows once to the combined silhouette as the bubble morphs.
        .compositingGroup()
        .bubbleGlassShadows(color: phaseMorph.shadow, isDark: isDark)
        .drawingGroup()
        .allowsHitTesting(false)
    }
}

/// A transform on the system material itself can widen its silhouette during a drag.
/// Give it the leaning outline in an untransformed frame so it samples the page in place.
struct BubbleSystemGlass: View {
    let phaseMorph: BubblePhaseMorph
    let shear: CGAffineTransform

    var body: some View {
        let outline = phaseMorph.shape.transform(shear)
        outline
            .fill(Color.clear)
            .glassEffect(.clear, in: outline)
            .opacity(0.22)
            .bubbleGlassShadows(color: phaseMorph.shadow, isDark: true)
            .allowsHitTesting(false)
    }
}

private extension View {
    func bubbleGlassShadows(color: Color, isDark: Bool) -> some View {
        shadow(color: color.opacity(isDark ? 0.045 : 0.01), radius: isDark ? 18 : 8, y: isDark ? 9 : 3)
            .shadow(color: Color.white.opacity(isDark ? 0.03 : 0.08), radius: isDark ? 7 : 8, y: -3)
    }
}

struct BubbleLightGlass: View {
    let phaseMorph: BubblePhaseMorph
    let sphereSize: CGFloat
    let lean: CGFloat

    var body: some View {
        let bubbleShape = phaseMorph.shape
        let profile = phaseMorph.shellProfile(for: sphereSize)

        ZStack {
            BubbleWallShape(phaseMorph: phaseMorph)
                .fill(
                    LinearGradient(
                        colors: [Color.white.opacity(0.85), Color.white.opacity(0.25), phaseMorph.shadow.opacity(0.10)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    style: FillStyle(eoFill: true)
                )

            BubbleInnerShape(phaseMorph: phaseMorph)
                .stroke(Color.black.opacity(0.07), lineWidth: 0.7)

            bubbleShape
                .stroke(Color.white.opacity(0.68), lineWidth: 1.15)

            bubbleShape
                .stroke(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(0.40),
                            Color.white.opacity(0.14),
                            Color.black.opacity(0.04)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1.35
                )
                .blur(radius: 0.22)

            // On a light page a faint dark edge keeps the silhouette readable.
            bubbleShape
                .stroke(Color.black.opacity(0.11), lineWidth: 0.58)
                .blur(radius: 0.16)
                .offset(y: 0.7)

            Ellipse()
                .fill(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(0.28),
                            Color.white.opacity(0.10),
                            Color.clear
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: profile.upperSpecularSize.width, height: profile.upperSpecularSize.height)
                .blur(radius: 9)
                .rotationEffect(.degrees(profile.upperSpecularRotation))
                .offset(profile.upperSpecularOffset)
                .offset(x: -lean * 0.20)
                .mask(bubbleShape)

            Ellipse()
                .fill(
                    RadialGradient(
                        colors: [
                            Color.white.opacity(0.15),
                            Color.clear
                        ],
                        center: .center,
                        startRadius: 0,
                        endRadius: profile.shoulderSpecularSize.width * 0.52
                    )
                )
                .frame(width: profile.shoulderSpecularSize.width, height: profile.shoulderSpecularSize.height)
                .blur(radius: 8)
                .rotationEffect(.degrees(profile.shoulderSpecularRotation))
                .offset(profile.shoulderSpecularOffset)
                .mask(bubbleShape)

            bubbleShape
                .fill(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(0.16),
                            Color.clear
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .mask {
                    bubbleShape
                        .stroke(lineWidth: 10)
                }
        }
        .allowsHitTesting(false)
    }
}

/// The wall follows the same morph as the liquid. Its reflected color follows the mean fill
/// at the readout cadence, independent of the much faster surface ripples.
struct BubbleDarkGlass: View {
    let driver: BubbleLiquidDriver
    let touch: BubbleTouchMotion.Frame

    var body: some View {
        let morph = driver.phaseMorph
        let profile = BubbleGlassProfile.profile(for: morph)
        TimelineView(.periodic(from: .now, by: driver.renderState.textRefreshInterval)) { context in
            let fill = driver.visuals(at: context.date).fillRatio
            Rectangle()
                .fill(.white)
                .colorEffect(ShaderLibrary.bubbleGlass(
                    .float2(profile.center),
                    .floatArray(profile.radii),
                    .color(morph.tint),
                    .float(fill),
                    .float(profile.height),
                    .float(1 - BubbleVessel.innerScale),
                    .float2(Float(-touch.shear.c), Float(touch.surfaceSlope(at: fill)))
                ))
                .drawingGroup()
        }
        .allowsHitTesting(false)
    }
}

/// All three outlines enclose their center and cross each ray exactly once. A table of
/// distances in angular order lets the shader locate both walls with one lookup.
struct BubbleGlassProfile {
    let center: CGPoint
    let height: CGFloat
    let radii: [Float]

    private static let focus = BubbleGlassProfile(BubblePhaseMorph(.focus))
    private static let shortBreak = BubbleGlassProfile(BubblePhaseMorph(.shortBreak))
    private static let longBreak = BubbleGlassProfile(BubblePhaseMorph(.longBreak))

    static func profile(for morph: BubblePhaseMorph) -> Self {
        if morph == BubblePhaseMorph(.focus) { return focus }
        if morph == BubblePhaseMorph(.shortBreak) { return shortBreak }
        if morph == BubblePhaseMorph(.longBreak) { return longBreak }
        return Self(morph)
    }

    private init(_ morph: BubblePhaseMorph) {
        let size = FocusScreenLayout.bubbleDiameter
        let outline = morph.shape.path(in: CGRect(x: 0, y: 0, width: size, height: size))
        let bounds = outline.boundingRect
        center = CGPoint(x: bounds.midX, y: bounds.midY)
        height = bounds.height
        let segments = 512
        var samples = [Float](repeating: 0, count: segments)
        let points = BubbleVessel.polygon(of: outline, curveSteps: 40)

        // The path runs clockwise in screen coordinates. Unwrap the edge across ±π,
        // then duplicate the first sample at the end for interpolation across that seam.
        var previousAngle = 0.0
        var previousRadius = 0.0
        for (index, point) in points.enumerated() {
            let x = point.x - center.x
            let y = point.y - center.y
            let angle = (atan2(y, x) / .pi + 1) * Double(segments) / 2
            let radius = hypot(x, y)
            if index > 0 {
                let end = angle < previousAngle ? angle + Double(segments) : angle
                for sample in Int(ceil(previousAngle))..<Int(ceil(end)) {
                    let t = (Double(sample) - previousAngle) / (end - previousAngle)
                    samples[sample % segments] = Float(previousRadius + t * (radius - previousRadius))
                }
            }
            previousAngle = angle
            previousRadius = radius
        }
        radii = samples + [samples[0]]
    }
}
