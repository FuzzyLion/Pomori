import Foundation
import Testing
import UserNotifications
@testable import VibePomodoro

@MainActor
struct LiveActivityTests {

    // MARK: - What the card shows

    @Test func runningStepCarriesItsEndAndTheNextStep() throws {
        let start = Date(timeIntervalSince1970: 10_000)
        let session = makeRunningSession(start: start)

        let state = try #require(PomodoroLiveActivityContent.state(for: session, now: start.addingTimeInterval(60)))

        #expect(state.sessionID == session.id.uuidString)
        #expect(state.stepIndex == 0)
        #expect(state.phase == .focus)
        #expect(state.roundNumber == 1)
        #expect(state.targetRounds == 2)
        #expect(state.isPaused == false)
        #expect(state.stepEndDate == start.addingTimeInterval(25 * 60))
        #expect(state.stepInterval == start...start.addingTimeInterval(25 * 60))
        #expect(state.staleDate == start.addingTimeInterval(25 * 60))
        #expect(state.next == PomodoroActivityAttributes.NextStep(phase: .shortBreak, roundNumber: 1, duration: 5 * 60))
        #expect(state.nextInterval == start.addingTimeInterval(25 * 60)...start.addingTimeInterval(30 * 60))
    }

    @Test func pausedStepCarriesWhatIsLeftAndNeverGoesStale() throws {
        let start = Date(timeIntervalSince1970: 10_000)
        var session = makeRunningSession(start: start)
        PomodoroEngine.pause(session: &session, now: start.addingTimeInterval(10 * 60))

        let state = try #require(PomodoroLiveActivityContent.state(for: session, now: start.addingTimeInterval(12 * 60)))

        #expect(state.isPaused)
        #expect(state.stepEndDate == nil)
        #expect(state.stepInterval == nil)
        #expect(state.nextInterval == nil)
        #expect(state.staleDate == nil)
        let remaining = try #require(state.pausedRemaining)
        #expect(abs(remaining - 15 * 60) < 0.000_1)
        #expect(abs(state.pausedFillFraction - 0.4) < 0.000_1)
    }

    @Test func resumedStepKeepsTheElapsedShareInItsInterval() throws {
        let start = Date(timeIntervalSince1970: 10_000)
        var session = makeRunningSession(start: start)
        PomodoroEngine.pause(session: &session, now: start.addingTimeInterval(10 * 60))
        _ = PomodoroEngine.startOrResume(session: &session, now: start.addingTimeInterval(20 * 60))

        let state = try #require(PomodoroLiveActivityContent.state(for: session, now: start.addingTimeInterval(20 * 60)))

        // 15 minutes were left at the resume, so the step now ends 35 minutes after the start. The
        // interval starts 25 minutes before that, which puts the liquid at 10 of 25 minutes.
        #expect(state.stepEndDate == start.addingTimeInterval(35 * 60))
        #expect(state.stepInterval?.lowerBound == start.addingTimeInterval(10 * 60))
    }

    @Test func noCardBeforeStartOrAfterTheSessionEnds() {
        let start = Date(timeIntervalSince1970: 10_000)
        let idle = SessionSnapshot.makeNew(settings: twoRoundSettings, now: start)
        var finished = makeRunningSession(start: start)
        _ = PomodoroEngine.finishSessionEarly(session: &finished, now: start.addingTimeInterval(60))

        #expect(PomodoroLiveActivityContent.state(for: nil, now: start) == nil)
        #expect(PomodoroLiveActivityContent.state(for: idle, now: start) == nil)
        #expect(finished.runState == .completed)
        #expect(PomodoroLiveActivityContent.state(for: finished, now: start.addingTimeInterval(60)) == nil)
    }

    @Test func finalStepHasNoNextStep() throws {
        let start = Date(timeIntervalSince1970: 10_000)
        var session = makeRunningSession(start: start)
        for offset in 1...3 {
            _ = PomodoroEngine.skip(session: &session, now: start.addingTimeInterval(Double(offset) * 60))
        }

        let state = try #require(PomodoroLiveActivityContent.state(for: session, now: start.addingTimeInterval(4 * 60)))

        #expect(state.phase == .longBreak)
        #expect(state.next == nil)
        #expect(state.nextInterval == nil)
    }

    // MARK: - Controls on the card

    @Test func pauseFromTheCardPausesPersistsAndStaysSilent() async throws {
        let harness = makeHarness(start: .now.addingTimeInterval(-60))
        let sessionID = try #require(harness.store.activeSession?.id.uuidString)

        await harness.store.performLiveActivityCommand(.pause, sessionID: sessionID, expectedStepIndex: nil)

        #expect(harness.store.activeSession?.runState == .paused)
        #expect(harness.feedback.playedActionBatches.isEmpty)
        #expect(harness.coordinator.syncedStates.last??.isPaused == true)
        let saved: SessionSnapshot? = PomodoroStore.loadValue(for: "vibe.activeSession", using: harness.defaults)
        #expect(saved?.runState == .paused)
    }

    @Test func repeatedPauseFromAStaleCardKeepsTheTimerPaused() async throws {
        let harness = makeHarness(start: .now.addingTimeInterval(-60))
        let sessionID = try #require(harness.store.activeSession?.id.uuidString)

        await harness.store.performLiveActivityCommand(.pause, sessionID: sessionID, expectedStepIndex: nil)
        await harness.store.performLiveActivityCommand(.pause, sessionID: sessionID, expectedStepIndex: nil)

        #expect(harness.store.activeSession?.runState == .paused)
    }

    @Test func resumeFromTheCardResumesWithANewEndDate() async throws {
        let harness = makeHarness(start: .now.addingTimeInterval(-60))
        let sessionID = try #require(harness.store.activeSession?.id.uuidString)
        await harness.store.performLiveActivityCommand(.pause, sessionID: sessionID, expectedStepIndex: nil)

        await harness.store.performLiveActivityCommand(.resume, sessionID: sessionID, expectedStepIndex: nil)

        let session = try #require(harness.store.activeSession)
        #expect(session.runState == .running)
        let targetEndDate = try #require(session.targetEndDate)
        #expect(targetEndDate > .now)
        #expect(harness.feedback.playedActionBatches.isEmpty)
    }

    @Test func skipActsOnlyOnTheStepTheCardShowed() async throws {
        let harness = makeHarness(start: .now.addingTimeInterval(-60))
        let sessionID = try #require(harness.store.activeSession?.id.uuidString)

        await harness.store.performLiveActivityCommand(.skip, sessionID: sessionID, expectedStepIndex: 1)
        #expect(harness.store.activeSession?.currentStepIndex == 0)

        await harness.store.performLiveActivityCommand(.skip, sessionID: sessionID, expectedStepIndex: 0)
        #expect(harness.store.activeSession?.currentStepIndex == 1)
        #expect(harness.store.activeSession?.runState == .running)
        #expect(harness.feedback.playedActionBatches.isEmpty)
    }

    @Test func skipFromACardThatMissedABoundaryDoesNotSkipTwice() async throws {
        // The focus step ended a minute ago while the app was suspended; the card still shows it.
        let harness = makeHarness(start: .now.addingTimeInterval(-26 * 60))
        let sessionID = try #require(harness.store.activeSession?.id.uuidString)

        await harness.store.performLiveActivityCommand(.skip, sessionID: sessionID, expectedStepIndex: 0)

        let session = try #require(harness.store.activeSession)
        #expect(session.currentStepIndex == 1)
        #expect(session.currentPhase == .shortBreak)
        #expect(session.runState == .running)
    }

    @Test func commandForAnotherSessionChangesNothing() async throws {
        let harness = makeHarness(start: .now.addingTimeInterval(-60))

        await harness.store.performLiveActivityCommand(.pause, sessionID: UUID().uuidString, expectedStepIndex: nil)

        #expect(harness.store.activeSession?.runState == .running)
    }

    // MARK: - Helpers

    private var twoRoundSettings: PomodoroSettings {
        var settings = PomodoroSettings.default
        settings.focusMinutes = 25
        settings.shortBreakMinutes = 5
        settings.longBreakMinutes = 15
        settings.targetRounds = 2
        return settings
    }

    private func makeRunningSession(start: Date) -> SessionSnapshot {
        var session = SessionSnapshot.makeNew(settings: twoRoundSettings, now: start)
        _ = PomodoroEngine.startOrResume(session: &session, now: start)
        return session
    }

    private struct Harness {
        let store: PomodoroStore
        let defaults: UserDefaults
        let feedback: RecordingFeedbackPlayer
        let coordinator: RecordingLiveActivityCoordinator
    }

    private func makeHarness(start: Date) -> Harness {
        let defaults = UserDefaults(suiteName: "LiveActivityTests.\(UUID().uuidString)")!
        let feedback = RecordingFeedbackPlayer()
        let coordinator = RecordingLiveActivityCoordinator()
        let store = PomodoroStore(
            defaults: defaults,
            feedbackPlayer: feedback,
            notificationScheduler: SilentNotificationScheduler(),
            liveActivityCoordinator: coordinator
        )
        store.settings = twoRoundSettings
        store.activeSession = makeRunningSession(start: start)
        return Harness(store: store, defaults: defaults, feedback: feedback, coordinator: coordinator)
    }

    private final class RecordingFeedbackPlayer: ReminderFeedbackPlaying {
        private(set) var playedActionBatches: [[ReminderFeedbackAction]] = []

        func play(_ actions: [ReminderFeedbackAction]) {
            playedActionBatches.append(actions)
        }
    }

    private final class SilentNotificationScheduler: ReminderNotificationScheduling {
        func attach(to store: PomodoroStore) {}
        func replacePendingRequests(with requests: [UNNotificationRequest]) {}
        func removeDeliveredNotifications() {}
    }

    private final class RecordingLiveActivityCoordinator: PomodoroLiveActivityCoordinating {
        private(set) var syncedStates: [PomodoroActivityAttributes.ContentState?] = []

        func sync(session: SessionSnapshot?, now: Date) {
            syncedStates.append(PomodoroLiveActivityContent.state(for: session, now: now))
        }

        func waitForPendingUpdates() async {}
    }
}
