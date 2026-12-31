import SwiftUI

/// One threshold crossing per gesture, even if the finger changes direction.
/// The release pulse is reserved for a flick, well separated from the first pulse.
struct BubbleDrag {
    private static let threshold: CGFloat = 56
    private(set) var offset: CGFloat = 0
    private(set) var thresholdTime: Date?
    private var lastMovement: Date?

    mutating func update(translation: CGSize, at time: Date) {
        if offset != translation.width { lastMovement = time }
        offset = translation.width
        if thresholdTime == nil, abs(offset) >= Self.threshold, abs(offset) > abs(translation.height) {
            thresholdTime = time
        }
    }

    func releaseIntensity(velocity: CGFloat, at time: Date) -> CGFloat? {
        guard let thresholdTime, time.timeIntervalSince(thresholdTime) >= 0.12,
              let lastMovement, time.timeIntervalSince(lastMovement) < 0.10,
              abs(offset) >= Self.threshold, abs(velocity) >= 160 else { return nil }
        return min(0.28, 0.12 + (abs(velocity) - 160) / 4000)
    }
}

/// The wall follows the finger. Only a change in the wall's velocity excites the water.
struct BubbleTouchMotion {
    struct Frame {
        var lean: CGFloat = 0
        var slope: CGFloat = 0
        var bend: CGFloat = 0

        /// Fade the tilt as the liquid reaches the rim, including the final fill above it.
        func surfaceSlope(at fill: Double) -> CGFloat {
            slope * surfaceWeight(at: fill)
        }

        func surfaceWeight(at fill: Double) -> CGFloat {
            min(1, max(0, (1 - fill) * 10))
        }

        /// Keep the foot of the vessel on its contact shadow.
        var shear: CGAffineTransform {
            CGAffineTransform(a: 1, b: 0, c: -lean / FocusScreenLayout.bubbleDiameter, d: 1, tx: lean, ty: 0)
        }
    }

    private struct Response {
        let spring: Spring
        var position: CGFloat = 0
        var velocity: CGFloat = 0

        func value(toward target: CGFloat, after time: TimeInterval) -> CGFloat {
            spring.value(fromValue: position, toValue: target, initialVelocity: velocity, time: time)
        }

        mutating func advance(toward target: CGFloat, after time: TimeInterval) {
            let next = value(toward: target, after: time)
            velocity = spring.velocity(fromValue: position, toValue: target, initialVelocity: velocity, time: time)
            position = next
        }
    }

    private struct Water {
        var displacement: CGFloat = 0
        var velocity: CGFloat = 0

        // A damped oscillator driven by wall acceleration. Integrate the change in
        // wall velocity directly so a noisy finger sample never gets differentiated.
        mutating func step(wallVelocityChange: CGFloat, dt: CGFloat) {
            let stiffness: CGFloat = 136
            let damping: CGFloat = 8.6
            let half = dt * 0.5
            // Implicit midpoint keeps the restoring force and damping at the same instant.
            let midpoint = (velocity + wallVelocityChange * 0.5 - stiffness * displacement * half)
                / (1 + damping * half + stiffness * half * half)
            displacement += midpoint * dt
            velocity = 2 * midpoint - velocity
        }
    }

    private var wall = Response(spring: Spring(stiffness: 1250, damping: 45))
    private var water = Water()
    private var target: CGFloat = 0
    private(set) var start: Date?
    static let settlingTime: TimeInterval = 1.15

    // Sample from the last input, independently of display refresh rate. A hold
    // and a release both keep the momentum accumulated during the drag.
    private func waterAfter(_ time: TimeInterval) -> Water {
        guard time > 0 else { return water }
        guard time < Self.settlingTime else { return Water() }
        var result = water
        var previous = wall.velocity
        let count = Int(ceil(time * 120))
        let dt = time / Double(count)
        for i in 1...count {
            let t = Double(i) * dt
            // The wall spring has decayed below 0.02% after 0.4 seconds.
            let speed = t < 0.4 ? wall.spring.velocity(
                fromValue: wall.position, toValue: target, initialVelocity: wall.velocity, time: t
            ) : 0
            result.step(wallVelocityChange: speed - previous, dt: dt)
            previous = speed
        }
        return result
    }

    mutating func pull(_ translation: CGFloat, at date: Date) {
        if let start {
            let time = max(0, date.timeIntervalSince(start))
            water = waterAfter(time)
            wall.advance(toward: target, after: time)
        }
        target = 16 * tanh(translation / 88)
        start = date
    }

    func frame(at date: Date) -> Frame {
        guard let start else { return Frame() }
        let time = max(0, date.timeIntervalSince(start))
        guard time < Self.settlingTime else { return Frame(lean: target) }
        let lean = wall.value(toward: target, after: time)
        let wave = waterAfter(time)
        let slope = 0.095 * tanh(wave.displacement / 11)
        // Water rises at the wall first. The middle catches up as the crest slows.
        let bend = 0.32 * slope + 0.032 * tanh(wave.velocity / 125)
        return Frame(lean: lean, slope: slope, bend: bend)
    }
}

/// Keep every input sample for physics and haptics. Only the display link publishes
/// a new pose, so input events do not schedule their own draws between frames.
@MainActor
@Observable
final class BubbleTouchDriver: NSObject {
    @ObservationIgnored private(set) var drag = BubbleDrag()
    @ObservationIgnored private var motion = BubbleTouchMotion()
    @ObservationIgnored private var link: CADisplayLink?
    @ObservationIgnored private var lateTurns = 0

    private(set) var frameDate: Date?
    private(set) var frame = BubbleTouchMotion.Frame()

    /// Returns true on the first haptic threshold crossing of this gesture.
    func update(translation: CGSize, at time: Date) -> Bool {
        let previous = drag
        drag.update(translation: translation, at: time)
        if previous.offset != drag.offset { pull(drag.offset) }
        return previous.thresholdTime == nil && drag.thresholdTime != nil
    }

    func release() {
        let needsReturn = drag.offset != 0
        drag = BubbleDrag()
        if needsReturn { pull(0) }
    }

    func reset() {
        stop()
        drag = BubbleDrag()
        motion = BubbleTouchMotion()
        frame = .init()
    }

    private func pull(_ offset: CGFloat) {
        motion.pull(offset, at: .now)
        guard link == nil else { return }
        let link = CADisplayLink(target: self, selector: #selector(refresh(_:)))
        self.link = link
        link.add(to: .main, forMode: .common)
    }

    @objc private func refresh(_ sender: CADisplayLink) {
        // A backed-up RenderBox queue can keep the main thread busy through the
        // next display deadline for many frames. Give it one turn to drain. The
        // next pose still samples elapsed time and includes every finger movement.
        if lateTurns >= 3 {
            lateTurns = 0
            return
        }
        let deadline = sender.targetTimestamp
        DispatchQueue.main.async { [weak self] in
            guard let self, self.link === sender else { return }
            self.lateTurns = CACurrentMediaTime() > deadline ? self.lateTurns + 1 : 0
        }
        advance(at: .now)
    }

    func advance(at now: Date) {
        guard let start = motion.start else { return }
        frame = motion.frame(at: now)
        if now.timeIntervalSince(start) >= BubbleTouchMotion.settlingTime {
            stop()
            // A stationary finger keeps the lean without keeping the link alive.
            if drag.offset == 0 { motion = BubbleTouchMotion() }
        } else {
            frameDate = now
        }
    }

    private func stop() {
        link?.invalidate()
        link = nil
        lateTurns = 0
        frameDate = nil
    }
}
