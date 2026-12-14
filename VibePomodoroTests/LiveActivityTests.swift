import Foundation
import SwiftUI
import Testing
import UserNotifications
@testable import VibePomodoro

@MainActor
struct LiveActivityTests {

    // MARK: - What the card shows

    @Test func runningStepCarriesItsEndAndTheStepsAfterIt() throws {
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
        #expect(state.upcoming == [
            PomodoroActivityAttributes.NextStep(phase: .shortBreak, roundNumber: 1, duration: 5 * 60),
            PomodoroActivityAttributes.NextStep(phase: .focus, roundNumber: 2, duration: 25 * 60),
            PomodoroActivityAttributes.NextStep(phase: .longBreak, roundNumber: 2, duration: 15 * 60)
        ])
        #expect(state.schedule.map(\.interval) == [
            start...start.addingTimeInterval(25 * 60),
            start.addingTimeInterval(25 * 60)...start.addingTimeInterval(30 * 60),
            start.addingTimeInterval(30 * 60)...start.addingTimeInterval(55 * 60),
            start.addingTimeInterval(55 * 60)...start.addingTimeInterval(70 * 60)
        ])
        // A card drawn now carries all four steps; the session ends with the last of its slots, so iOS
        // marks it stale then and draws the summary.
        #expect(state.layers(at: start.addingTimeInterval(60)).compactMap(\.step?.stepIndex) == [0, 1, 2, 3])
        #expect(state.staleDate == start.addingTimeInterval(70 * 60))
        // Both focus blocks run in full by then.
        #expect(state.summary == PomodoroActivityAttributes.SessionSummary(
            focusTime: 50 * 60,
            completedFocusBlocks: 2,
            focusShare: 1
        ))
    }

    @Test func cardShowsTheStepTheEngineIsOnAtEveryMoment() throws {
        let start = Date(timeIntervalSince1970: 10_000)
        var session = makeRunningSession(start: start)
        // A pause in the first block moves every later step, as on the device.
        PomodoroEngine.pause(session: &session, now: start.addingTimeInterval(10 * 60))
        let resumed = start.addingTimeInterval(13 * 60)
        _ = PomodoroEngine.startOrResume(session: &session, now: resumed)

        try expectCardFollowsEngine(session, sentAt: resumed, through: start.addingTimeInterval(80 * 60))
    }

    @Test func twoDrawingsCoverADefaultSessionAndItsSummary() throws {
        let start = Date(timeIntervalSince1970: 10_000)
        var session = SessionSnapshot.makeNew(settings: .default, now: start)
        _ = PomodoroEngine.startOrResume(session: &session, now: start)
        #expect(session.steps.count == 8)

        // Sent at the start, the card carries the first five steps, all focus blocks and short breaks,
        // and the redraw the last three and the summary.
        let state = try #require(PomodoroLiveActivityContent.state(for: session, now: start))
        #expect(state.layers(at: start).compactMap(\.step?.stepIndex) == [0, 1, 2, 3, 4])
        let staleDate = try #require(state.staleDate)
        let redraw = state.layers(at: staleDate)
        #expect(redraw.compactMap(\.step?.stepIndex) == [5, 6, 7])
        #expect(redraw.count == 4)

        // Wherever the app last sent the card, it follows the session to the summary without the app.
        let end = start.addingTimeInterval(130 * 60)
        var sent = start
        while sent < end {
            var seen = session
            _ = PomodoroEngine.reconcile(session: &seen, now: sent)
            try expectCardFollowsEngine(seen, sentAt: sent, through: end.addingTimeInterval(10 * 60))
            sent = sent.addingTimeInterval(5 * 60)
        }
    }

    /// Checks every half minute that the card shows exactly the step the engine is on, or the summary
    /// after the session. iOS draws the card when the app sends it and once more when it goes stale.
    private func expectCardFollowsEngine(_ session: SessionSnapshot, sentAt sent: Date, through last: Date) throws {
        let state = try #require(PomodoroLiveActivityContent.state(for: session, now: sent))
        let staleDate = try #require(state.staleDate)

        var moment = sent
        while moment <= last {
            let drawn = moment < staleDate ? sent : staleDate
            let layers = state.layers(at: drawn)
            var engine = session
            _ = PomodoroEngine.reconcile(session: &engine, now: moment)
            let expected: Int? = engine.runState == .running ? engine.currentStepIndex : nil

            if layers.isEmpty {
                // Drawn after the session ended: the card is the summary.
                #expect(expected == nil, "at \(moment.timeIntervalSince(sent) / 60) min")
            } else {
                let shown = layers.filter { layer in
                    (layer.shownFrom.map { $0 <= moment } ?? true) && (layer.shownUntil.map { moment < $0 } ?? true)
                }
                #expect(shown.count == 1, "at \(moment.timeIntervalSince(sent) / 60) min")
                #expect(shown.first?.step?.stepIndex == expected, "at \(moment.timeIntervalSince(sent) / 60) min")
            }
            moment = moment.addingTimeInterval(30)
        }
    }

    @Test func pausedStepCarriesWhatIsLeftAndNeverGoesStale() throws {
        let start = Date(timeIntervalSince1970: 10_000)
        var session = makeRunningSession(start: start)
        PomodoroEngine.pause(session: &session, now: start.addingTimeInterval(10 * 60))

        let state = try #require(PomodoroLiveActivityContent.state(for: session, now: start.addingTimeInterval(12 * 60)))

        #expect(state.isPaused)
        #expect(state.stepEndDate == nil)
        #expect(state.stepInterval == nil)
        #expect(state.schedule.isEmpty)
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
        #expect(state.upcoming.isEmpty)
        #expect(state.schedule.count == 1)
    }

    @Test func finishedSessionShowsItsSummaryOnlyWhileTheAppIsAway() throws {
        let start = Date(timeIntervalSince1970: 10_000)
        var session = makeRunningSession(start: start)
        // The first focus block runs in full. The break and the second block are cut short.
        _ = PomodoroEngine.reconcile(session: &session, now: start.addingTimeInterval(25 * 60 + 1))
        _ = PomodoroEngine.skip(session: &session, now: start.addingTimeInterval(26 * 60))
        _ = PomodoroEngine.skip(session: &session, now: start.addingTimeInterval(36 * 60))
        let expected = PomodoroActivityAttributes.SessionSummary(
            focusTime: 35 * 60,
            completedFocusBlocks: 1,
            focusShare: 35.0 / 50.0
        )

        // The final step already carries the summary it will end with.
        let finalStep = try #require(
            PomodoroLiveActivityContent.state(for: session, now: start.addingTimeInterval(40 * 60))
        )
        #expect(finalStep.phase == .longBreak)
        #expect(finalStep.isComplete == false)
        #expect(finalStep.summary == expected)

        _ = PomodoroEngine.skip(session: &session, now: start.addingTimeInterval(41 * 60))
        #expect(session.runState == .completed)
        let now = start.addingTimeInterval(42 * 60)

        let completed = try #require(
            PomodoroLiveActivityContent.state(for: session, now: now, showsCompletion: true)
        )
        #expect(completed.isComplete)
        #expect(completed.phase == .longBreak)
        #expect(completed.summary == expected)
        #expect(completed.stepInterval == nil)
        #expect(completed.staleDate == nil)
        #expect(PomodoroLiveActivityContent.state(for: session, now: now, showsCompletion: false) == nil)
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

    @Test func skipFromARunningCardSkipsTheCurrentStepButNotOneThatJustBegan() async throws {
        // The first focus block ended half a second ago, while the app was away. A tap meant for it arrives now.
        let late = makeHarness(start: .now.addingTimeInterval(-25 * 60 - 0.5))
        let lateID = try #require(late.store.activeSession?.id.uuidString)
        await late.store.performLiveActivityCommand(.skip, sessionID: lateID, expectedStepIndex: nil)
        #expect(late.store.activeSession?.currentStepIndex == 1)

        let harness = makeHarness(start: .now.addingTimeInterval(-60))
        let sessionID = try #require(harness.store.activeSession?.id.uuidString)
        await harness.store.performLiveActivityCommand(.skip, sessionID: sessionID, expectedStepIndex: nil)
        #expect(harness.store.activeSession?.currentStepIndex == 1)

        // A second tap before the card has redrawn.
        await harness.store.performLiveActivityCommand(.skip, sessionID: sessionID, expectedStepIndex: nil)
        #expect(harness.store.activeSession?.currentStepIndex == 1)
    }

    @Test func commandForAnotherSessionChangesNothing() async throws {
        let harness = makeHarness(start: .now.addingTimeInterval(-60))

        await harness.store.performLiveActivityCommand(.pause, sessionID: UUID().uuidString, expectedStepIndex: nil)

        #expect(harness.store.activeSession?.runState == .running)
    }

    @Test func skippingTheFinalStepFromTheCardShowsTheSummaryUntilTheAppOpens() async throws {
        let harness = makeHarness(start: .now.addingTimeInterval(-60))
        let sessionID = try #require(harness.store.activeSession?.id.uuidString)
        harness.store.handleScenePhaseChange(.background)

        for stepIndex in 0...3 {
            await harness.store.performLiveActivityCommand(.skip, sessionID: sessionID, expectedStepIndex: stepIndex)
        }

        #expect(harness.store.activeSession?.runState == .completed)
        let summaryCard = try #require(harness.coordinator.syncedStates.last ?? nil)
        #expect(summaryCard.isComplete)
        #expect(summaryCard.summary?.completedFocusBlocks == 0)
        #expect(harness.feedback.playedActionBatches.isEmpty)

        harness.store.handleScenePhaseChange(.active)

        let afterOpening = try #require(harness.coordinator.syncedStates.last)
        #expect(afterOpening == nil)
    }

    @Test func rapidStepChangesSendTheFirstAndKeepOnlyTheLatestWithABoundedDeadline() {
        let start = Date.now
        let clock = ContinuousClock.now
        var buffer = LiveActivityStepBuffer()
        var session = makeRunningSession(start: start)
        func plan() -> PomodoroLiveActivityPlan {
            PomodoroLiveActivityContent.plan(for: session, now: start, isAppInFront: true)
        }
        let initial = plan()
        _ = PomodoroEngine.skip(session: &session, now: start)
        let first = plan()
        let immediate = buffer.submit(first, after: initial, isAppInFront: true, at: clock)
        #expect(immediate == nil)
        for i in 1...29 {
            _ = i.isMultiple(of: 2)
                ? PomodoroEngine.skip(session: &session, now: start.addingTimeInterval(Double(i) / 10))
                : PomodoroEngine.goBack(session: &session, now: start.addingTimeInterval(Double(i) / 10))
            let deadline = buffer.submit(plan(), after: first, isAppInFront: true, at: clock + .milliseconds(i * 100))
            #expect(deadline == clock + .milliseconds(min(i * 100 + 200, 3000)))
        }
        let latest = buffer.take(at: clock + .seconds(3))
        #expect(latest == plan())
        #expect(latest != first)
        #expect(buffer.pending == nil)
        let nextTap = buffer.submit(first, after: latest, isAppInFront: true, at: clock + .seconds(3.2))
        #expect(nextTap == nil)
    }

    @Test func leavingTheAppPausingOrEndingSupersedesBufferedSteps() {
        let start = Date.now
        let clock = ContinuousClock.now
        var session = makeRunningSession(start: start)
        let initial = PomodoroLiveActivityContent.plan(for: session, now: start, isAppInFront: true)
        _ = PomodoroEngine.skip(session: &session, now: start)
        let first = PomodoroLiveActivityContent.plan(for: session, now: start, isAppInFront: true)
        _ = PomodoroEngine.goBack(session: &session, now: start.addingTimeInterval(0.1))
        let back = PomodoroLiveActivityContent.plan(for: session, now: start, isAppInFront: true)
        PomodoroEngine.pause(session: &session, now: start.addingTimeInterval(0.2))
        let paused = PomodoroLiveActivityContent.plan(for: session, now: start, isAppInFront: true)
        let ended = PomodoroLiveActivityContent.plan(for: nil, now: start, isAppInFront: true)

        for (replacement, inFront) in [(back, false), (paused, true), (ended, true)] {
            var buffer = LiveActivityStepBuffer()
            _ = buffer.submit(first, after: initial, isAppInFront: true, at: clock)
            _ = buffer.submit(back, after: first, isAppInFront: true, at: clock + .milliseconds(100))
            #expect(buffer.pending == back)
            let deadline = buffer.submit(replacement, after: first, isAppInFront: inFront, at: clock + .milliseconds(150))
            #expect(deadline == nil)
            #expect(buffer.pending == nil)
        }
    }

    // MARK: - A paused card's lifetime

    @Test func pausedCardRetiresWhenTheAppLeavesTheFront() throws {
        let harness = makeHarness(start: .now.addingTimeInterval(-60))

        harness.store.togglePrimaryAction()
        let pausedInFront = try #require(harness.coordinator.syncedPlans.last)
        #expect(pausedInFront.state?.isPaused == true)
        #expect(pausedInFront.retires == false)

        // The app switcher makes the app inactive before it can be quit there.
        harness.store.handleScenePhaseChange(.inactive)
        let leaving = try #require(harness.coordinator.syncedPlans.last)
        #expect(leaving.state == pausedInFront.state)
        #expect(leaving.retires)

        harness.store.handleScenePhaseChange(.active)
        #expect(harness.coordinator.syncedPlans.last?.retires == false)
    }

    @Test func pauseFromTheCardRetiresItAndResumeBringsItBack() async throws {
        let harness = makeHarness(start: .now.addingTimeInterval(-60))
        let sessionID = try #require(harness.store.activeSession?.id.uuidString)
        harness.store.handleScenePhaseChange(.background)
        #expect(harness.coordinator.syncedPlans.last?.retires == false)

        await harness.store.performLiveActivityCommand(.pause, sessionID: sessionID, expectedStepIndex: nil)
        #expect(harness.coordinator.syncedPlans.last?.retires == true)

        await harness.store.performLiveActivityCommand(.resume, sessionID: sessionID, expectedStepIndex: nil)
        let resumed = try #require(harness.coordinator.syncedPlans.last)
        #expect(resumed.state?.isPaused == false)
        #expect(resumed.retires == false)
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
        private(set) var syncedPlans: [PomodoroLiveActivityPlan] = []

        var syncedStates: [PomodoroActivityAttributes.ContentState?] {
            syncedPlans.map(\.state)
        }

        func sync(session: SessionSnapshot?, now: Date, isAppInFront: Bool) {
            syncedPlans.append(
                PomodoroLiveActivityContent.plan(for: session, now: now, isAppInFront: isAppInFront)
            )
        }

        func waitForPendingUpdates() async {}
    }
}
