import Foundation
import SwiftUI
import UIKit

extension PomodoroStore: PomodoroLiveActivityCommandHandling {
    /// How long after a step begins a Skip from a running card is taken as meant for the step before.
    static let lateSkipWindow: TimeInterval = 1

    private static var isRunningUnitTests: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }

    /// Tests get a coordinator that does nothing, so test sessions never put cards on the simulator.
    static func defaultLiveActivityCoordinator() -> PomodoroLiveActivityCoordinating {
        isRunningUnitTests ? NoopLiveActivityCoordinator() : LiveActivityCoordinator()
    }

    /// A finished session keeps its card, with the summary, only while the app isn't in front.
    /// Opening the app shows the summary there, so the card ends. A paused step's card retires once
    /// the app leaves the front, so it can't outlive the app.
    func syncLiveActivity() {
        liveActivityCoordinator.sync(
            session: activeSession,
            now: .now,
            isAppInFront: currentScenePhase == .active
        )
    }

    /// Runs in the app's process for a Live Activity control, also when iOS had to launch the app in
    /// the background for it.
    func performLiveActivityCommand(
        _ command: PomodoroLiveActivityCommand,
        sessionID: String,
        expectedStepIndex: Int?
    ) async {
        let now = Date.now

        // A background launch has no scene, so the scene phase would stay at its default `.active`:
        // the boundary timer would keep running and later boundaries would play foreground feedback.
        // Opening the app sets the real phase again.
        if UIApplication.shared.applicationState == .background, currentScenePhase == .active {
            currentScenePhase = .background
            syncStepBoundaryTimer()
        }

        // Boundaries may have passed while the app was suspended. Catch up first, so the command acts
        // on the step that is really current. Background reconciliation stays silent.
        reconcileNow(deliverForegroundFeedback: false)

        guard var session = activeSession,
              session.id.uuidString == sessionID,
              session.runState == .running || session.runState == .paused else {
            syncLiveActivity()
            await liveActivityCoordinator.waitForPendingUpdates()
            return
        }

        var events: [PomodoroEvent] = []
        switch command {
        case .pause:
            if session.runState == .running {
                PomodoroEngine.pause(session: &session, now: now)
            }
        case .resume:
            if session.runState == .paused {
                events = PomodoroEngine.startOrResume(session: &session, now: now)
            }
        case .skip:
            if let expectedStepIndex {
                // A paused card names its step.
                if session.currentStepIndex == expectedStepIndex {
                    events = PomodoroEngine.skip(session: &session, now: now)
                }
            } else if !session.stepBegan(within: Self.lateSkipWindow, of: now) {
                // A running card shows the current step, except in the moment after a step ended by
                // itself or by a Skip: a tap meant for that step can arrive after it.
                events = PomodoroEngine.skip(session: &session, now: now)
            }
        }
        activeSession = session

        // The card is what the person is waiting for, so it goes out before persistence and the
        // reminder reschedule. iOS keeps the process running until this returns.
        syncLiveActivity()
        await liveActivityCoordinator.waitForPendingUpdates()

        handle(events: events, deliverForegroundFeedback: false)
        await liveActivityCoordinator.waitForPendingUpdates()
    }
}

private extension SessionSnapshot {
    /// The current step started running less than `interval` before `now`.
    func stepBegan(within interval: TimeInterval, of now: Date) -> Bool {
        guard runState == .running, let currentSegmentStartDate else { return false }
        return now.timeIntervalSince(currentSegmentStartDate) < interval
    }
}
