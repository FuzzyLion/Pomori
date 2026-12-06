import AppIntents
import Foundation

/// What a Live Activity control asks the app to do.
nonisolated enum PomodoroLiveActivityCommand: String, Sendable {
    case pause
    case resume
    case skip
}

/// Implemented by `PomodoroStore`. The extension compiles the intents only so its buttons can name
/// them; every intent below is performed in the app's process, which iOS launches in the background
/// when it isn't running.
protocol PomodoroLiveActivityCommandHandling: Sendable {
    @MainActor
    func performLiveActivityCommand(
        _ command: PomodoroLiveActivityCommand,
        sessionID: String,
        expectedStepIndex: Int?
    ) async
}

// MARK: - iOS 27

// A `LiveActivityIntent` reaches the app through a shortcut runner process that iOS launches for every
// tap. On the iOS 27.2 simulator that took 1.5 to 2.3 s before the app saw the command, and the iPhone
// felt the same. A plain intent restricted to the main app is connected to the app directly: about
// 0.1 s while the app is suspended. Updating an existing activity from the background needs nothing
// more. Starting one does, and a paused card needs that: outside the app it has ended, so a tap on it is
// answered with a new card. Paused cards use the Live Activity intents in the iOS 26 section.

/// Pause or Resume. It carries the running state the button asks for, so a second tap before the card
/// updates repeats the request instead of undoing it.
@available(iOS 27.0, *)
nonisolated struct SetPomodoroTimerRunningIntent: SetValueIntent {
    static let title: LocalizedStringResource = "Pause or Resume Timer"
    static let description = IntentDescription("Pauses or resumes the current Pomori step.")
    static let isDiscoverable = false
    static var allowedExecutionTargets: IntentExecutionTargets { .main }

    @Parameter(title: "Session ID")
    var sessionID: String

    @Parameter(title: "Running", default: false)
    var value: Bool

    @AppDependency
    private var handler: any PomodoroLiveActivityCommandHandling

    init() {}

    init(sessionID: String, value: Bool) {
        self.sessionID = sessionID
        self.value = value
    }

    func perform() async throws -> some IntentResult {
        await handler.performLiveActivityCommand(value ? .resume : .pause, sessionID: sessionID, expectedStepIndex: nil)
        return .result()
    }
}

/// Skip the step the card shows. A paused card names its step, and the app skips it only if it is still
/// current after catching up. A running card switches steps by the clock and names none.
@available(iOS 27.0, *)
nonisolated struct SkipPomodoroStepIntent: AppIntent {
    static let title: LocalizedStringResource = "Skip Step"
    static let description = IntentDescription("Skips the Pomori step the Live Activity shows.")
    static let isDiscoverable = false
    static var allowedExecutionTargets: IntentExecutionTargets { .main }

    @Parameter(title: "Session ID")
    var sessionID: String

    @Parameter(title: "Expected Step")
    var expectedStepIndex: Int?

    @AppDependency
    private var handler: any PomodoroLiveActivityCommandHandling

    init() {}

    init(sessionID: String, expectedStepIndex: Int?) {
        self.sessionID = sessionID
        self.expectedStepIndex = expectedStepIndex
    }

    func perform() async throws -> some IntentResult {
        await handler.performLiveActivityCommand(.skip, sessionID: sessionID, expectedStepIndex: expectedStepIndex)
        return .result()
    }
}

// MARK: - iOS 26

/// The iOS 26 form of `SetPomodoroTimerRunningIntent`. Execution targets don't exist there, so the
/// intent has to be a `LiveActivityIntent` to run in the app, with the slower runner launch. On iOS 27
/// a paused card uses it too: the runner lets the app start a new card from the background.
nonisolated struct LegacySetPomodoroTimerRunningIntent: SetValueIntent, LiveActivityIntent {
    static let title: LocalizedStringResource = "Pause or Resume Timer"
    static let description = IntentDescription("Pauses or resumes the current Pomori step.")
    static let isDiscoverable = false

    @Parameter(title: "Session ID")
    var sessionID: String

    @Parameter(title: "Running", default: false)
    var value: Bool

    @AppDependency
    private var handler: any PomodoroLiveActivityCommandHandling

    init() {}

    init(sessionID: String, value: Bool) {
        self.sessionID = sessionID
        self.value = value
    }

    func perform() async throws -> some IntentResult {
        await handler.performLiveActivityCommand(value ? .resume : .pause, sessionID: sessionID, expectedStepIndex: nil)
        return .result()
    }
}

/// The iOS 26 form of `SkipPomodoroStepIntent`, and Skip on a paused card on iOS 27.
nonisolated struct LegacySkipPomodoroStepIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Skip Step"
    static let description = IntentDescription("Skips the Pomori step the Live Activity shows.")
    static let isDiscoverable = false

    @Parameter(title: "Session ID")
    var sessionID: String

    @Parameter(title: "Expected Step")
    var expectedStepIndex: Int?

    @AppDependency
    private var handler: any PomodoroLiveActivityCommandHandling

    init() {}

    init(sessionID: String, expectedStepIndex: Int?) {
        self.sessionID = sessionID
        self.expectedStepIndex = expectedStepIndex
    }

    func perform() async throws -> some IntentResult {
        await handler.performLiveActivityCommand(.skip, sessionID: sessionID, expectedStepIndex: expectedStepIndex)
        return .result()
    }
}
