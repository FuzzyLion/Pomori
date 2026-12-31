import Foundation
import SwiftUI
import UIKit

struct BubbleTimerView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let renderState: BubbleRenderState
    let hapticsEnabled: Bool

    @GestureState private var isDragging = false
    @State private var touch = BubbleTouchDriver()
    @State private var accumulatedWaveTime: TimeInterval = 0
    @State private var waveAnimationStart: Date?
    @State private var vesselTarget: BubbleRenderState?
    @State private var transition: BubbleTransition?
    @State private var isLowPowerModeEnabled = ProcessInfo.processInfo.isLowPowerModeEnabled

    var body: some View {
        let sphereSize = FocusScreenLayout.bubbleDiameter
        // Change the target and its transition together. Drawing the new target with the
        // outgoing transition, even for one frame, would flash the wrong shape or fill.
        let target = vesselTarget ?? renderState
        let motion = reduceMotion ? nil : transition

        // The display link drives the entire vessel while the glass is moving.
        // A morph only needs its own timeline when there is no active touch clock.
        let touchDate = reduceMotion ? nil : touch.frameDate
        TimelineView(.animation(paused: motion == nil || touchDate != nil)) { context in
            let date = touchDate ?? context.date
            let frame = motion?.frame(toward: target, at: date)
            BubbleVesselLayers(
                renderState: target,
                touch: reduceMotion ? .init() : touch.frame,
                phaseMorph: frame?.phase ?? BubblePhaseMorph(target.phase),
                liquid: frame?.liquid,
                animationDate: motion == nil ? touchDate : date,
                waveClock: BubbleWaveClock(
                    accumulatedWaveTime: accumulatedWaveTime,
                    waveAnimationStart: waveAnimationStart,
                    isAnimating: renderingPolicy.animatesSurface
                ),
                renderingPolicy: renderingPolicy
            )
        }
        .frame(width: sphereSize, height: sphereSize)
        .contentShape(BubbleGlassShape(phase: target.phase))
        .gesture(
            DragGesture(minimumDistance: 6)
                .updating($isDragging) { _, active, _ in active = true }
                .onChanged { value in
                    if touch.update(translation: value.translation, at: value.time) {
                        playImpact(0.35)
                    }
                }
                .onEnded { value in
                    if let intensity = touch.drag.releaseIntensity(velocity: value.velocity.width, at: value.time) {
                        playImpact(intensity)
                    }
                },
            isEnabled: !reduceMotion && target.summary == nil
        )
        // SwiftUI can reset GestureState before onEnded reads the release velocity.
        // Clear the sample on the next view update, including on cancellation.
        .onChange(of: isDragging) { _, active in
            if !active { touch.release() }
        }
        .onChange(of: reduceMotion) { _, reduced in
            if reduced { touch.reset() }
        }
        .task(id: transition?.start) {
            guard let transition else { return }
            let remaining = transition.duration - Date.now.timeIntervalSince(transition.start)
            if remaining > 0 {
                try? await Task.sleep(for: .seconds(remaining))
            }
            guard !Task.isCancelled, self.transition?.start == transition.start else { return }
            self.transition = nil
        }
        .onAppear(perform: handleAppear)
        .onChange(of: renderingPolicy.animatesSurface) { _, newValue in
            handleAnimationStateChange(isAnimating: newValue)
        }
        .onChange(of: renderState) { oldValue, newValue in
            handleRenderStateChange(from: oldValue, to: newValue)
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange)) { _ in
            isLowPowerModeEnabled = ProcessInfo.processInfo.isLowPowerModeEnabled
        }
        .onDisappear {
            transition = nil
            touch.reset()
        }
    }

    private func playImpact(_ intensity: CGFloat) {
        guard hapticsEnabled, !reduceMotion, renderState.summary == nil else { return }
        UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: intensity)
    }

    private var renderingPolicy: BubbleRenderingPolicy {
        BubbleRenderingPolicy(
            isAnimating: renderState.isAnimating || transition?.changesSummary == true,
            reduceMotion: reduceMotion,
            lowPowerModeEnabled: isLowPowerModeEnabled
        )
    }

    private func handleAppear() {
        vesselTarget = renderState
        if renderingPolicy.animatesSurface && waveAnimationStart == nil {
            waveAnimationStart = .now
        }
    }

    private func handleAnimationStateChange(isAnimating: Bool) {
        let now = Date.now
        if isAnimating {
            waveAnimationStart = now
        } else if let waveAnimationStart {
            accumulatedWaveTime += now.timeIntervalSince(waveAnimationStart)
            self.waveAnimationStart = nil
        }
    }

    private func handleRenderStateChange(from oldValue: BubbleRenderState, to newValue: BubbleRenderState) {
        vesselTarget = newValue
        guard BubbleTransition.changesVessel(from: oldValue, to: newValue) else { return }
        transition = reduceMotion ? nil : BubbleTransition(
            interrupting: transition, from: oldValue, to: newValue, at: .now
        )
    }
}

/// One short-lived animation clock for every layer. Read the outgoing animation at the
/// interruption time so reversing never jumps to an endpoint or reuses a stale liquid level.
struct BubbleTransition {
    struct Frame {
        let phase: BubblePhaseMorph
        let liquid: BubbleLiquidVisualState
    }

    let start: Date
    let duration: TimeInterval
    let changesSummary: Bool
    private let source: Frame
    private let curve: UnitCurve

    static func changesVessel(from old: BubbleRenderState, to new: BubbleRenderState) -> Bool {
        old.phase != new.phase || (old.summary == nil) != (new.summary == nil)
    }

    init(interrupting current: Self?, from old: BubbleRenderState, to new: BubbleRenderState, at now: Date) {
        start = now
        source = current?.frame(toward: old, at: now) ?? Frame(
            phase: BubblePhaseMorph(old.phase),
            liquid: BubbleLiquidVisualState(renderState: old, at: now)
        )
        changesSummary = (old.summary == nil) != (new.summary == nil)
        if changesSummary {
            let ending = new.summary != nil
            duration = ending ? FocusCompletionMotion.settleDuration : FocusCompletionMotion.drainDuration
            curve = ending ? FocusCompletionMotion.settle : FocusCompletionMotion.drain
        } else {
            duration = FocusScreenLayout.phaseMorphDuration
            curve = .easeInOut
        }
    }

    func frame(toward target: BubbleRenderState, at date: Date) -> Frame {
        let fraction = min(1, max(0, date.timeIntervalSince(start) / duration))
        let progress = curve.value(at: fraction)
        return Frame(
            phase: BubblePhaseMorph(from: source.phase, to: target.phase, progress: progress),
            liquid: .interpolated(
                from: source.liquid, to: BubbleLiquidVisualState(renderState: target, at: date), progress: progress
            )
        )
    }
}

private struct BubbleVesselLayers: View {
    @Environment(\.colorScheme) private var colorScheme

    let renderState: BubbleRenderState
    let touch: BubbleTouchMotion.Frame
    let phaseMorph: BubblePhaseMorph
    let liquid: BubbleLiquidVisualState?
    let animationDate: Date?
    let waveClock: BubbleWaveClock
    let renderingPolicy: BubbleRenderingPolicy

    var body: some View {
        let sphereSize = FocusScreenLayout.bubbleDiameter
        let driver = BubbleLiquidDriver(
            renderState: renderState,
            waveClock: waveClock,
            phaseMorph: phaseMorph,
            transitionLiquid: liquid,
            animationDate: animationDate,
            renderingPolicy: renderingPolicy
        )

        ZStack {
            BubbleGlassBackdrop(phaseMorph: phaseMorph, sphereSize: sphereSize)
            BubbleGlowBackdrop(
                phaseMorph: phaseMorph,
                glowExpansion: 0.60,
                stepBoundaryCueProgress: 0
            )
            .drawingGroup()
            BubbleLiquidContent(renderState: renderState, driver: driver, touch: touch)
            // Keep the glass on either side of the liquid independent of its wave clock.
            if colorScheme == .dark {
                BubbleDarkGlass(driver: driver, touch: touch)
            } else {
                BubbleLightGlass(phaseMorph: phaseMorph, sphereSize: sphereSize, lean: touch.lean)
                    .drawingGroup()
            }
        }
        .transformEffect(touch.shear)
        .background {
            if colorScheme == .dark {
                BubbleSystemGlass(phaseMorph: phaseMorph, shear: touch.shear)
            }
        }
        .background { BubbleGroundLayer(driver: driver, touch: touch) }
    }
}

/// The liquid at one moment: how full, and how the surface moves.
struct BubbleLiquidFrame {
    let fillRatio: Double
    let wavePhase: Double
    let amplitude: Double
    let boundaryCue: Double
}

/// Computes the liquid for any moment. The liquid, its caustic, and the line that splits
/// the digits all read from here, so they stay on the same wave.
struct BubbleLiquidDriver {
    let renderState: BubbleRenderState
    let waveClock: BubbleWaveClock
    let phaseMorph: BubblePhaseMorph
    let transitionLiquid: BubbleLiquidVisualState?
    let animationDate: Date?
    let renderingPolicy: BubbleRenderingPolicy

    func visuals(at date: Date) -> BubbleLiquidVisualState {
        transitionLiquid ?? BubbleLiquidVisualState(renderState: renderState, at: date)
    }

    func frame(at date: Date) -> BubbleLiquidFrame {
        let wavePhase = waveClock.phase(at: date)
        let glowExpansion = 0.44 + (sin(wavePhase * 0.42) + 1) * 0.16
        let visuals = visuals(at: date)
        let profile = phaseMorph.shellProfile(for: FocusScreenLayout.bubbleDiameter)
        let boundaryCue = max(0, min(visuals.stepBoundaryCueProgress, 1))

        return BubbleLiquidFrame(
            fillRatio: max(0, min(visuals.fillRatio, 1.08)),
            wavePhase: wavePhase,
            amplitude: (profile.waveAmplitudeBase + glowExpansion * profile.waveAmplitudeRange)
                * (1 - boundaryCue * 0.08)
                * (1 - max(0, min(visuals.surfaceCalm, 1)) * 0.85),
            boundaryCue: boundaryCue
        )
    }
}

/// Redraws on the liquid's animation schedule while the surface moves. The timeline stays in
/// place when the surface stops, so the views inside keep their identity and can animate from
/// one state to the next; a still surface is drawn for the current moment.
struct BubbleLiquidTimeline<Content: View>: View {
    let driver: BubbleLiquidDriver
    @ViewBuilder let content: (BubbleLiquidFrame) -> Content

    var body: some View {
        // During touch, settling and morphs the vessel already redraws every frame.
        // Use its timestamp for both the liquid and the caustic without extra ticks.
        let animates = driver.renderingPolicy.animatesSurface && driver.animationDate == nil

        TimelineView(
            .animation(minimumInterval: BubbleRenderState.visibleAnimationRefreshInterval, paused: !animates)
        ) { context in
            content(driver.frame(at: driver.animationDate ?? (animates ? context.date : .now)))
        }
    }
}

extension BubblePhaseMorph {
    var shape: BubbleGlassShape { BubbleGlassShape(morph: self) }

    /// Phase colors follow the morph, so the tint shifts with the outline instead of
    /// switching halfway through it.
    var tint: Color { blended { $0.tintColor } }
    var shadow: Color { blended { $0.shadowColor } }

    func blended(_ color: (SessionPhase) -> Color) -> Color {
        blend(color) { $0.mix(with: $1, by: Double($2)) }
    }

    func blendedValue(_ value: (SessionPhase) -> Double) -> Double {
        blend(value, using: interpolate)
    }

    func shellProfile(for sphereSize: CGFloat) -> BubbleShellProfile {
        blend({ $0.bubbleShellProfile(for: sphereSize) }) {
            BubbleShellProfile.interpolated(from: $0, to: $1, progress: $2)
        }
    }
}

struct BubbleLiquidVisualState: Equatable {
    /// Where the liquid rests once a session that met its planned focus time has ended: just
    /// below the rim, so its surface still shows.
    static let fullRestingFillRatio = 0.86

    let fillRatio: Double
    let stepBoundaryCueProgress: Double
    /// How still the surface is, from 0 for the regular waves to 1 for an all but flat surface.
    let surfaceCalm: Double

    init(fillRatio: Double = 0.12, stepBoundaryCueProgress: Double = 0, surfaceCalm: Double = 0) {
        self.fillRatio = fillRatio
        self.stepBoundaryCueProgress = stepBoundaryCueProgress
        self.surfaceCalm = surfaceCalm
    }

    init(renderState: BubbleRenderState, at date: Date) {
        if let summary = renderState.summary {
            fillRatio = Self.restingFillRatio(forFocusShare: summary.focusShare)
            stepBoundaryCueProgress = 0
            surfaceCalm = 1
            return
        }

        let normalizedProgress = max(0, min(renderState.progress(at: date), 1))
        let preCompletionFillRatio = min(0.94, 0.12 + pow(normalizedProgress, 1.28) * 0.82)
        let remainingDuration = renderState.remainingDuration(at: date)
        let clampedRemainingDuration = remainingDuration.isFinite ? max(0, remainingDuration) : 0
        let finalFillWindow: TimeInterval = 2
        let finalFillProgress = max(0, min(1, 1 - clampedRemainingDuration / finalFillWindow))
        let easedFinalFillProgress = finalFillProgress * finalFillProgress * (3 - (2 * finalFillProgress))

        fillRatio = interpolate(preCompletionFillRatio, 1.08, easedFinalFillProgress)
        stepBoundaryCueProgress = renderState.stepBoundaryCueProgress(at: date)
        surfaceCalm = 0
    }

    /// A finished session's vessel holds its focus time: as full as the session's focus time
    /// came to its plan, on the curve the liquid rises along while a step runs.
    static func restingFillRatio(forFocusShare share: Double) -> Double {
        let clampedShare = share.isFinite ? min(1, max(0, share)) : 0
        return 0.12 + pow(clampedShare, 1.28) * (fullRestingFillRatio - 0.12)
    }

    static func interpolated(
        from source: BubbleLiquidVisualState,
        to target: BubbleLiquidVisualState,
        progress: CGFloat
    ) -> BubbleLiquidVisualState {
        BubbleLiquidVisualState(
            fillRatio: interpolate(source.fillRatio, target.fillRatio, progress),
            stepBoundaryCueProgress: interpolate(
                source.stepBoundaryCueProgress,
                target.stepBoundaryCueProgress,
                progress
            ),
            surfaceCalm: interpolate(source.surfaceCalm, target.surfaceCalm, progress)
        )
    }
}

struct BubbleWaveClock {
    let accumulatedWaveTime: TimeInterval
    let waveAnimationStart: Date?
    let isAnimating: Bool

    func phase(at now: Date) -> Double {
        let animatedDuration: TimeInterval
        if isAnimating, let waveAnimationStart {
            animatedDuration = now.timeIntervalSince(waveAnimationStart)
        } else {
            animatedDuration = 0
        }

        return (accumulatedWaveTime + animatedDuration) * 0.44 * .pi
    }
}

/// The inside of the glass, which holds the liquid.
struct BubbleInnerShape: Shape {
    let phaseMorph: BubblePhaseMorph

    func path(in rect: CGRect) -> Path {
        BubbleVessel.innerPath(of: phaseMorph.shape.path(in: rect), in: rect)
    }
}

/// The glass wall: the band between the outer silhouette and the inside of the vessel.
struct BubbleWallShape: Shape {
    let phaseMorph: BubblePhaseMorph

    func path(in rect: CGRect) -> Path {
        let outer = phaseMorph.shape.path(in: rect)
        var path = outer
        path.addPath(BubbleVessel.innerPath(of: outer, in: rect))
        return path
    }
}
