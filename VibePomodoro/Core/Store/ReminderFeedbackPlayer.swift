import AVFoundation
import Foundation
import UIKit

struct ReminderSoundResource: Equatable {
    enum Cue: String, CaseIterable {
        case next, back, reset, complete

        var classicName: String {
            switch self {
            case .next: "next-phase-whoosh"
            case .back: "phase-complete-pop"
            case .reset: "phase-reset-notification"
            case .complete: "session-complete-thud"
            }
        }
    }

    let style: ReminderSoundStyle
    let cue: Cue

    private var name: String {
        style == .classic ? cue.classicName : "\(style.rawValue)-\(cue.rawValue)"
    }

    var notificationSoundName: String { "\(name).caf" }

    var bundleURL: URL? {
        // The shipping sounds live in the main bundle. Enumerating all loaded frameworks
        // on the first tap can stall the transition before its first display callback.
        if let url = url(in: .main) { return url }
        if let url = url(in: Bundle(for: ReminderFeedbackBundleProbe.self)) { return url }
        for bundle in Bundle.allBundles + Bundle.allFrameworks {
            if let url = url(in: bundle) { return url }
        }
        return nil
    }

    private func url(in bundle: Bundle) -> URL? {
        bundle.url(forResource: name, withExtension: "caf")
            ?? bundle.url(forResource: name, withExtension: "caf", subdirectory: "Sounds")
            ?? bundle.url(forResource: name, withExtension: "caf", subdirectory: "Resources/Sounds")
    }
}

enum ReminderHaptic: Equatable {
    case warning
    case success
    case softImpact
    case rigidImpact
}

enum ReminderFeedbackAction: Equatable {
    case sound(ReminderSoundResource)
    case haptic(ReminderHaptic)
    case delay(TimeInterval)
}

enum ReminderFeedbackPlan {
    static func actions(
        for events: [PomodoroEvent],
        isForeground: Bool,
        settings: PomodoroSettings
    ) -> [ReminderFeedbackAction] {
        guard isForeground else { return [] }

        let cue: ReminderSoundResource.Cue
        let haptic: ReminderHaptic
        if events.contains(.sessionCompleted) {
            cue = .complete
            haptic = .success
        } else if events.contains(where: { if case .phaseReset = $0 { return true }; return false }) {
            cue = .reset
            haptic = .softImpact
        } else if events.contains(where: { if case .phaseRewound = $0 { return true }; return false }) {
            cue = .back
            haptic = .rigidImpact
        } else if events.contains(where: { event in
            if case .phaseCompleted = event { return true }
            if case .phaseSkipped = event { return true }
            return false
        }) {
            cue = .next
            haptic = .softImpact
        } else {
            return []
        }

        var actions: [ReminderFeedbackAction] = []
        if settings.soundEnabled {
            actions.append(.sound(ReminderSoundResource(style: settings.soundStyle, cue: cue)))
        }
        if settings.hapticsEnabled {
            actions.append(.haptic(haptic))
        }
        return actions
    }
}

@MainActor
protocol ReminderFeedbackPlaying: AnyObject {
    func play(_ actions: [ReminderFeedbackAction])
}

@MainActor
final class ReminderFeedbackPlayer: ReminderFeedbackPlaying {
    private let soundPlayer = ReminderSoundPlayer()

    init() {
        // Keep first-use audio setup off the main thread and out of the first transition.
        Task(priority: .utility) { [soundPlayer] in
            await soundPlayer.warmUp()
        }
    }

    func play(_ actions: [ReminderFeedbackAction]) {
        guard !actions.isEmpty else { return }

        Task { @MainActor [weak self] in
            guard let self else { return }

            for action in actions {
                switch action {
                case .sound(let resource):
                    if let url = resource.bundleURL {
                        await soundPlayer.play(url)
                    }
                case .haptic(let haptic):
                    playHaptic(haptic)
                case .delay(let interval):
                    try? await Task.sleep(nanoseconds: UInt64(max(0, interval) * 1_000_000_000))
                }
            }
        }
    }

    private func playHaptic(_ haptic: ReminderHaptic) {
        switch haptic {
        case .warning:
            let generator = UINotificationFeedbackGenerator()
            generator.prepare()
            generator.notificationOccurred(.warning)
        case .success:
            let generator = UINotificationFeedbackGenerator()
            generator.prepare()
            generator.notificationOccurred(.success)
        case .softImpact:
            let generator = UIImpactFeedbackGenerator(style: .soft)
            generator.prepare()
            generator.impactOccurred(intensity: 0.55)
        case .rigidImpact:
            let generator = UIImpactFeedbackGenerator(style: .rigid)
            generator.prepare()
            generator.impactOccurred(intensity: 0.55)
        }
    }
}

private actor ReminderSoundPlayer {
    // AVAudioPlayer disposes its queue on the main thread when a clip ends. Mix overlapping
    // clips on one engine and retire each node on this actor after its last sample plays.
    private lazy var engine = AVAudioEngine()
    private var active: [UUID: AVAudioPlayerNode] = [:]

    func warmUp() {
        // Create the output path before any clip is attached. Preparing an empty graph can trap.
        _ = engine.mainMixerNode
    }

    func play(_ url: URL) {
        guard let file = try? AVAudioFile(forReading: url) else { return }
        // An interruption can stop the engine before the completion callbacks arrive.
        if !engine.isRunning && !active.isEmpty {
            active.removeAll()
            engine = AVAudioEngine()
        }

        let node = AVAudioPlayerNode()
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: file.processingFormat)
        do {
            if !engine.isRunning { try engine.start() }
        } catch {
            engine.detach(node)
            return
        }

        let id = UUID()
        active[id] = node
        node.scheduleFile(file, at: nil, completionCallbackType: .dataPlayedBack) { [weak self] _ in
            Task { await self?.finish(id) }
        }
        node.play()
    }

    private func finish(_ id: UUID) {
        guard let node = active.removeValue(forKey: id) else { return }
        node.stop()
        engine.detach(node)
        if active.isEmpty { engine.stop() }
    }
}

private final class ReminderFeedbackBundleProbe {}
