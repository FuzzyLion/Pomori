//
//  VibePomodoroTests.swift
//  VibePomodoroTests
//
//  Created by Qi Wu on 15.03.26.
//

import AVFoundation
import Foundation
import SwiftUI
import Testing
import UserNotifications
@testable import VibePomodoro

@MainActor
struct VibePomodoroTests {

    private enum TestStorageKey {
        static let activeSession = "vibe.activeSession"
        static let completedSessions = "vibe.completedSessions"
    }

    @Test func skipRecordsElapsedFocusButNotCompletedRound() async throws {
        var settings = PomodoroSettings.default
        settings.focusMinutes = 25
        settings.shortBreakMinutes = 5
        settings.longBreakMinutes = 15
        settings.targetRounds = 2

        let start = Date(timeIntervalSince1970: 1_000)
        var session = SessionSnapshot.makeNew(settings: settings, now: start)
        _ = PomodoroEngine.startOrResume(session: &session, now: start)

        let skipTime = start.addingTimeInterval(5 * 60)
        let events = PomodoroEngine.skip(session: &session, now: skipTime)

        let stats = session.statistics(now: skipTime)

        #expect(session.currentPhase == SessionPhase.shortBreak)
        #expect(session.runState == SessionRunState.running)
        #expect(events == [
            .phaseSkipped(.focus, 1),
            .phaseStarted(.shortBreak, 1)
        ])
        #expect(stats.focusTime == 5 * 60)
        #expect(stats.completedFocusCount == 0)
    }

    @Test func focusRoundCompletionSeparatesFinishedAndSkippedBlocks() async throws {
        var settings = PomodoroSettings.default
        settings.targetRounds = 2

        let start = Date(timeIntervalSince1970: 3_000)
        var session = SessionSnapshot.makeNew(settings: settings, now: start)
        _ = PomodoroEngine.startOrResume(session: &session, now: start)

        // Round 1 runs its full duration; round 2 is skipped after five minutes.
        let firstBreakStart = start.addingTimeInterval(settings.focusDuration)
        _ = PomodoroEngine.reconcile(session: &session, now: firstBreakStart)
        let secondFocusStart = firstBreakStart.addingTimeInterval(60)
        _ = PomodoroEngine.skip(session: &session, now: secondFocusStart)
        let secondFocusSkip = secondFocusStart.addingTimeInterval(5 * 60)
        _ = PomodoroEngine.skip(session: &session, now: secondFocusSkip)

        #expect(session.currentPhase == .longBreak)
        #expect(session.isFocusRoundCompleted(1))
        #expect(!session.isFocusRoundCompleted(2))
        #expect(session.statistics(now: secondFocusSkip).completedFocusCount == 1)
    }

    @Test func skipFinalRunningStepEmitsPhaseSkippedBeforeSessionComplete() async throws {
        var settings = PomodoroSettings.default
        settings.targetRounds = 1

        let start = Date(timeIntervalSince1970: 2_000)
        var session = SessionSnapshot.makeNew(settings: settings, now: start)
        _ = PomodoroEngine.startOrResume(session: &session, now: start)
        _ = PomodoroEngine.reconcile(session: &session, now: start.addingTimeInterval(settings.focusDuration))

        let events = PomodoroEngine.skip(session: &session, now: start.addingTimeInterval(settings.focusDuration + 60))

        #expect(session.runState == .completed)
        #expect(events == [
            .phaseSkipped(.longBreak, 1),
            .sessionCompleted
        ])
    }

    @Test func backRollsBackPreviousStepStatistics() async throws {
        var settings = PomodoroSettings.default
        settings.targetRounds = 2

        let start = Date(timeIntervalSince1970: 10_000)
        var session = SessionSnapshot.makeNew(settings: settings, now: start)
        _ = PomodoroEngine.startOrResume(session: &session, now: start)

        let breakStart = start.addingTimeInterval(settings.focusDuration)
        _ = PomodoroEngine.reconcile(session: &session, now: breakStart)
        let events = PomodoroEngine.goBack(session: &session, now: breakStart.addingTimeInterval(60))

        let stats = session.statistics(now: breakStart.addingTimeInterval(60))

        #expect(session.currentPhase == SessionPhase.focus)
        #expect(events == [
            .phaseRewound(.focus, 1),
            .phaseStarted(.focus, 1)
        ])
        #expect(stats.focusTime == 0)
        #expect(stats.breakTime == 0)
        #expect(stats.completedFocusCount == 0)
    }

    @Test func resetCurrentRunningStepEmitsPhaseResetBeforePhaseStarted() async throws {
        var settings = PomodoroSettings.default
        settings.targetRounds = 1

        let start = Date(timeIntervalSince1970: 11_000)
        var session = SessionSnapshot.makeNew(settings: settings, now: start)
        _ = PomodoroEngine.startOrResume(session: &session, now: start)

        let events = PomodoroEngine.resetCurrentStep(session: &session, now: start.addingTimeInterval(60))

        #expect(session.currentPhase == .focus)
        #expect(session.runState == .running)
        #expect(events == [
            .phaseReset(.focus, 1),
            .phaseStarted(.focus, 1)
        ])
    }

    @Test func firstStepGoBackEmitsPhaseResetWhenReturningToCurrentStepStart() async throws {
        var settings = PomodoroSettings.default
        settings.targetRounds = 1

        let start = Date(timeIntervalSince1970: 12_000)
        var session = SessionSnapshot.makeNew(settings: settings, now: start)
        _ = PomodoroEngine.startOrResume(session: &session, now: start)

        let events = PomodoroEngine.goBack(session: &session, now: start.addingTimeInterval(60))

        #expect(session.currentPhase == .focus)
        #expect(session.runState == .running)
        #expect(events == [
            .phaseReset(.focus, 1),
            .phaseStarted(.focus, 1)
        ])
    }

    @Test func sessionCompletesOnlyAfterFinalLongBreak() async throws {
        var settings = PomodoroSettings.default
        settings.targetRounds = 1

        let start = Date(timeIntervalSince1970: 20_000)
        var session = SessionSnapshot.makeNew(settings: settings, now: start)
        _ = PomodoroEngine.startOrResume(session: &session, now: start)

        let finalTime = start.addingTimeInterval(settings.focusDuration + settings.longBreakDuration)
        let events = PomodoroEngine.reconcile(session: &session, now: finalTime)

        #expect(session.runState == SessionRunState.completed)
        #expect(session.currentStep == nil)
        #expect(events.contains(PomodoroEvent.sessionCompleted))
    }

    @Test func reconcileAutoAdvancesAcrossMultipleSteps() async throws {
        var settings = PomodoroSettings.default
        settings.focusMinutes = 25
        settings.shortBreakMinutes = 5
        settings.longBreakMinutes = 15
        settings.targetRounds = 2

        let start = Date(timeIntervalSince1970: 30_000)
        var session = SessionSnapshot.makeNew(settings: settings, now: start)
        _ = PomodoroEngine.startOrResume(session: &session, now: start)

        let awayTime = start.addingTimeInterval((25 + 5 + 10) * 60)
        _ = PomodoroEngine.reconcile(session: &session, now: awayTime)

        let stats = session.statistics(now: awayTime)

        #expect(session.currentPhase == SessionPhase.focus)
        #expect(session.currentStep?.roundNumber == 2)
        #expect(stats.focusTime == 35 * 60)
        #expect(stats.shortBreakTime == 5 * 60)
        #expect(stats.completedFocusCount == 1)
    }

    @Test func productivitySnapshotIgnoresActiveSessionUntilCompletion() async throws {
        let (defaults, suiteName) = makeDefaults()
        defer { clear(defaults, suiteName: suiteName) }

        let now = Date()
        let completedSession = makeCompletedSession(
            settings: .default,
            createdAt: now.addingTimeInterval(-86_400),
            completedAt: now.addingTimeInterval(-85_200),
            segments: [
                makeSegment(
                    phase: .focus,
                    roundNumber: 1,
                    startDate: now.addingTimeInterval(-86_400),
                    endDate: now.addingTimeInterval(-84_900)
                ),
                makeSegment(
                    phase: .longBreak,
                    roundNumber: 1,
                    startDate: now.addingTimeInterval(-84_900),
                    endDate: now.addingTimeInterval(-84_000)
                )
            ]
        )

        var activeSession = SessionSnapshot.makeNew(settings: .default, now: now.addingTimeInterval(-600))
        let currentStep = try #require(activeSession.currentStep)
        activeSession.runState = .running
        activeSession.segments = [
            ActivitySegment(
                id: UUID(),
                stepID: currentStep.id,
                phase: .focus,
                roundNumber: currentStep.roundNumber,
                startDate: now.addingTimeInterval(-600),
                endDate: now.addingTimeInterval(-300)
            )
        ]
        activeSession.currentSegmentStartDate = now.addingTimeInterval(-300)
        activeSession.targetEndDate = now.addingTimeInterval(1_200)

        saveValue([completedSession], for: TestStorageKey.completedSessions, defaults: defaults)
        saveValue(activeSession, for: TestStorageKey.activeSession, defaults: defaults)

        let store = PomodoroStore(defaults: defaults)
        let snapshot = store.productivitySnapshot(for: .week, now: now)

        #expect(snapshot.completedSessionCount == 1)
        #expect(snapshot.completedFocusCount == completedSession.completedFocusCount)
        #expect(snapshot.totalFocusTime == completedSession.totalFocusTime)
        #expect(snapshot.totalBreakTime == completedSession.totalLongBreakTime)
        #expect(snapshot.totalSessionTime == completedSession.totalFocusTime + completedSession.totalLongBreakTime)

        let chartFocus = snapshot.chartPoints.reduce(0) { $0 + $1.focusTime }
        let chartCompletedFocus = snapshot.chartPoints.reduce(0) { $0 + $1.completedFocusCount }
        #expect(chartFocus == completedSession.totalFocusTime)
        #expect(chartCompletedFocus == completedSession.completedFocusCount)
    }

    @Test func streakHoldsThroughTodayUntilTheDayEnds() async throws {
        let (defaults, suiteName) = makeDefaults()
        defer { clear(defaults, suiteName: suiteName) }

        let calendar = Calendar.autoupdatingCurrent
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 9, hour: 8)))
        let today = calendar.startOfDay(for: now)
        func day(_ offset: Int) -> Date {
            calendar.date(byAdding: .day, value: offset, to: today)!
        }
        func summaries(focusedOn offsets: [Int]) -> [ProductivityDailySummary] {
            offsets.map {
                ProductivityDailySummary(date: day($0), focusTime: 1_500, shortBreakTime: 0, longBreakTime: 0, completedFocusCount: 1)
            }
        }
        let store = PomodoroStore(defaults: defaults)

        store.productivityCache = ProductivityAggregateCache(dailySummaries: summaries(focusedOn: [-3, -2, -1]))
        #expect(store.streakLength(now: now) == 3)

        store.productivityCache = ProductivityAggregateCache(dailySummaries: summaries(focusedOn: [-3, -2, -1, 0]))
        #expect(store.streakLength(now: now) == 4)

        store.productivityCache = ProductivityAggregateCache(dailySummaries: summaries(focusedOn: [0]))
        #expect(store.streakLength(now: now) == 1)

        store.productivityCache = ProductivityAggregateCache(dailySummaries: summaries(focusedOn: [-3, -2]))
        #expect(store.streakLength(now: now) == 0)

        store.productivityCache = ProductivityAggregateCache(dailySummaries: [])
        #expect(store.streakLength(now: now) == 0)

        let recordedElsewhere = ProductivityDailySummary(
            date: day(-1).addingTimeInterval(3_600),
            focusTime: 600,
            shortBreakTime: 0,
            longBreakTime: 0,
            completedFocusCount: 0
        )
        store.productivityCache = ProductivityAggregateCache(dailySummaries: summaries(focusedOn: [-2, -1]) + [recordedElsewhere])
        #expect(store.streakLength(now: now) == 2)
    }

    @Test func productivityCacheRebuildsFromCompletedSessionsAndSplitsAcrossDays() async throws {
        let (defaults, suiteName) = makeDefaults()
        defer { clear(defaults, suiteName: suiteName) }

        var settings = PomodoroSettings.default
        settings.focusMinutes = 20
        settings.targetRounds = 1

        let calendar = Calendar(identifier: .gregorian)
        let dayOne = try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: 10, hour: 23, minute: 50)))
        let dayTwo = try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: 11, hour: 0, minute: 10)))
        let completedSession = makeCompletedSession(
            settings: settings,
            createdAt: dayOne,
            completedAt: dayTwo,
            segments: [
                makeSegment(
                    phase: .focus,
                    roundNumber: 1,
                    startDate: dayOne,
                    endDate: dayTwo
                )
            ]
        )

        saveValue([completedSession], for: TestStorageKey.completedSessions, defaults: defaults)

        let store = PomodoroStore(defaults: defaults)

        #expect(store.productivityCache.completedSessionCount == 1)
        #expect(store.productivityCache.totalFocusTime == 20 * 60)
        #expect(store.productivityCache.dailySummaries.count == 2)
        #expect(store.productivityCache.dailySummaries.map(\.focusTime) == [10.0 * 60.0, 10.0 * 60.0])
        #expect(store.productivityCache.dailySummaries.map(\.completedFocusCount) == [0, 1])
        let average = try #require(store.productivityCache.averageFocusHoursPerDay)
        #expect(abs(average - (1.0 / 6.0)) < 0.0001)
    }

    @Test func sessionCompletionUpdatesCacheOnceAndDoesNotDoubleCountOnRelaunch() async throws {
        let (defaults, suiteName) = makeDefaults()
        defer { clear(defaults, suiteName: suiteName) }

        var settings = PomodoroSettings.default
        settings.focusMinutes = 25
        settings.longBreakMinutes = 15
        settings.targetRounds = 1

        let start = Date().addingTimeInterval(-(settings.focusDuration + settings.longBreakDuration + 60))
        var activeSession = SessionSnapshot.makeNew(settings: settings, now: start)
        _ = PomodoroEngine.startOrResume(session: &activeSession, now: start)

        saveValue(activeSession, for: TestStorageKey.activeSession, defaults: defaults)

        let firstStore = PomodoroStore(defaults: defaults)
        let firstSnapshot = firstStore.productivitySnapshot(for: .week, now: Date())

        #expect(firstStore.completedSessions.count == 1)
        #expect(firstSnapshot.completedSessionCount == 1)
        #expect(firstSnapshot.totalFocusTime == settings.focusDuration)
        #expect(firstSnapshot.totalBreakTime == settings.longBreakDuration)
        #expect(firstStore.productivityCache.accountedSessionIDs.count == 1)

        let secondStore = PomodoroStore(defaults: defaults)
        let secondSnapshot = secondStore.productivitySnapshot(for: .week, now: Date())

        #expect(secondStore.completedSessions.count == 1)
        #expect(secondSnapshot.completedSessionCount == 1)
        #expect(secondSnapshot.totalFocusTime == settings.focusDuration)
        #expect(secondSnapshot.totalBreakTime == settings.longBreakDuration)
        #expect(secondSnapshot.completedFocusCount == 1)
        #expect(secondStore.productivityCache.accountedSessionIDs.count == 1)
    }

    @Test func completedFocusCountCacheDoesNotCountSkippedRounds() async throws {
        let (defaults, suiteName) = makeDefaults()
        defer { clear(defaults, suiteName: suiteName) }

        var settings = PomodoroSettings.default
        settings.focusMinutes = 25
        settings.shortBreakMinutes = 5
        settings.longBreakMinutes = 15
        settings.targetRounds = 2

        let start = Date()
        let completedSession = makeCompletedSession(
            settings: settings,
            createdAt: start,
            completedAt: start.addingTimeInterval(50 * 60),
            segments: [
                makeSegment(
                    phase: .focus,
                    roundNumber: 1,
                    startDate: start,
                    endDate: start.addingTimeInterval(5 * 60)
                ),
                makeSegment(
                    phase: .shortBreak,
                    roundNumber: 1,
                    startDate: start.addingTimeInterval(5 * 60),
                    endDate: start.addingTimeInterval(10 * 60)
                ),
                makeSegment(
                    phase: .focus,
                    roundNumber: 2,
                    startDate: start.addingTimeInterval(10 * 60),
                    endDate: start.addingTimeInterval(35 * 60)
                ),
                makeSegment(
                    phase: .longBreak,
                    roundNumber: 2,
                    startDate: start.addingTimeInterval(35 * 60),
                    endDate: start.addingTimeInterval(50 * 60)
                )
            ]
        )

        saveValue([completedSession], for: TestStorageKey.completedSessions, defaults: defaults)

        let store = PomodoroStore(defaults: defaults)

        #expect(completedSession.completedFocusCount == 1)
        #expect(store.productivityCache.completedFocusCount == 1)
    }

    @Test func monthChartAggregatesDailyCache() async throws {
        let (defaults, suiteName) = makeDefaults()
        defer { clear(defaults, suiteName: suiteName) }

        let calendar = Calendar.autoupdatingCurrent
        let now = try #require(
            calendar.date(from: DateComponents(year: 2026, month: 3, day: 20, hour: 12, minute: 0))
        )
        let completedSession = makeCompletedSession(
            settings: .default,
            createdAt: now.addingTimeInterval(-8_100),
            completedAt: now.addingTimeInterval(-1_800),
            segments: [
                makeSegment(
                    phase: .focus,
                    roundNumber: 1,
                    startDate: now.addingTimeInterval(-8_100),
                    endDate: now.addingTimeInterval(-2_700)
                ),
                makeSegment(
                    phase: .shortBreak,
                    roundNumber: 1,
                    startDate: now.addingTimeInterval(-2_700),
                    endDate: now.addingTimeInterval(-1_800)
                )
            ]
        )

        saveValue([completedSession], for: TestStorageKey.completedSessions, defaults: defaults)

        let store = PomodoroStore(defaults: defaults)
        let points = store.chartPoints(for: .month, now: now)
        let todayStart = calendar.startOfDay(for: now)
        let pointForToday = try #require(points.first(where: { calendar.startOfDay(for: $0.startDate) == todayStart }))

        #expect(points.count == 30)
        #expect(points.reduce(0) { $0 + $1.focusTime } == 90 * 60)
        #expect(points.reduce(0) { $0 + $1.breakTime } == 15 * 60)
        #expect(abs(pointForToday.focusTime - 90 * 60) < 0.0001)
        #expect(abs(pointForToday.breakTime - 15 * 60) < 0.0001)
        #expect(pointForToday.completedFocusCount == 1)
    }

    @Test func yearChartAggregatesDailyCacheIntoMonths() async throws {
        let (defaults, suiteName) = makeDefaults()
        defer { clear(defaults, suiteName: suiteName) }

        let calendar = Calendar.autoupdatingCurrent
        let now = try #require(
            calendar.date(from: DateComponents(year: 2026, month: 5, day: 20, hour: 12, minute: 0))
        )
        let aprilSession = makeCompletedSession(
            settings: .default,
            createdAt: try #require(calendar.date(from: DateComponents(year: 2026, month: 4, day: 10, hour: 9, minute: 0))),
            completedAt: try #require(calendar.date(from: DateComponents(year: 2026, month: 4, day: 10, hour: 9, minute: 50))),
            segments: [
                makeSegment(
                    phase: .focus,
                    roundNumber: 1,
                    startDate: try #require(calendar.date(from: DateComponents(year: 2026, month: 4, day: 10, hour: 9, minute: 0))),
                    endDate: try #require(calendar.date(from: DateComponents(year: 2026, month: 4, day: 10, hour: 9, minute: 25)))
                ),
                makeSegment(
                    phase: .shortBreak,
                    roundNumber: 1,
                    startDate: try #require(calendar.date(from: DateComponents(year: 2026, month: 4, day: 10, hour: 9, minute: 25))),
                    endDate: try #require(calendar.date(from: DateComponents(year: 2026, month: 4, day: 10, hour: 9, minute: 30)))
                ),
                makeSegment(
                    phase: .focus,
                    roundNumber: 2,
                    startDate: try #require(calendar.date(from: DateComponents(year: 2026, month: 4, day: 12, hour: 18, minute: 0))),
                    endDate: try #require(calendar.date(from: DateComponents(year: 2026, month: 4, day: 12, hour: 18, minute: 25)))
                )
            ]
        )
        var maySettings = PomodoroSettings.default
        maySettings.focusMinutes = 20
        let maySession = makeCompletedSession(
            settings: maySettings,
            createdAt: try #require(calendar.date(from: DateComponents(year: 2026, month: 5, day: 2, hour: 8, minute: 0))),
            completedAt: try #require(calendar.date(from: DateComponents(year: 2026, month: 5, day: 2, hour: 8, minute: 30))),
            segments: [
                makeSegment(
                    phase: .focus,
                    roundNumber: 1,
                    startDate: try #require(calendar.date(from: DateComponents(year: 2026, month: 5, day: 2, hour: 8, minute: 0))),
                    endDate: try #require(calendar.date(from: DateComponents(year: 2026, month: 5, day: 2, hour: 8, minute: 20)))
                ),
                makeSegment(
                    phase: .longBreak,
                    roundNumber: 1,
                    startDate: try #require(calendar.date(from: DateComponents(year: 2026, month: 5, day: 2, hour: 8, minute: 20))),
                    endDate: try #require(calendar.date(from: DateComponents(year: 2026, month: 5, day: 2, hour: 8, minute: 30)))
                )
            ]
        )

        saveValue([maySession, aprilSession], for: TestStorageKey.completedSessions, defaults: defaults)

        let store = PomodoroStore(defaults: defaults)
        let points = store.chartPoints(for: .year, now: now)
        let pointsByMonth = Dictionary(uniqueKeysWithValues: points.map { (calendar.component(.month, from: $0.startDate), $0) })
        let aprilPoint = try #require(pointsByMonth[4])
        let mayPoint = try #require(pointsByMonth[5])

        #expect(points.reduce(0) { $0 + $1.focusTime } == 70 * 60)
        #expect(points.reduce(0) { $0 + $1.breakTime } == 15 * 60)
        #expect(points.reduce(0) { $0 + $1.completedFocusCount } == 3)
        #expect(abs(aprilPoint.focusTime - 50 * 60) < 0.0001)
        #expect(abs(aprilPoint.breakTime - 5 * 60) < 0.0001)
        #expect(aprilPoint.completedFocusCount == 2)
        #expect(abs(mayPoint.focusTime - 20 * 60) < 0.0001)
        #expect(abs(mayPoint.breakTime - 10 * 60) < 0.0001)
        #expect(mayPoint.completedFocusCount == 1)
    }

    @Test func weekChartAggregatesSevenDailyBuckets() async throws {
        let (defaults, suiteName) = makeDefaults()
        defer { clear(defaults, suiteName: suiteName) }

        let calendar = Calendar.autoupdatingCurrent
        let now = try #require(
            calendar.date(from: DateComponents(year: 2026, month: 3, day: 20, hour: 12, minute: 0))
        )
        let session = makeCompletedSession(
            settings: .default,
            createdAt: try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: 18, hour: 9, minute: 0))),
            completedAt: try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: 18, hour: 9, minute: 30))),
            segments: [
                makeSegment(
                    phase: .focus,
                    roundNumber: 1,
                    startDate: try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: 18, hour: 9, minute: 0))),
                    endDate: try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: 18, hour: 9, minute: 25)))
                ),
                makeSegment(
                    phase: .longBreak,
                    roundNumber: 1,
                    startDate: try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: 18, hour: 9, minute: 25))),
                    endDate: try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: 18, hour: 9, minute: 30)))
                )
            ]
        )

        saveValue([session], for: TestStorageKey.completedSessions, defaults: defaults)

        let store = PomodoroStore(defaults: defaults)
        let points = store.chartPoints(for: .week, now: now)
        let march18 = try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: 18)))
        let pointForMarch18 = try #require(points.first(where: { calendar.startOfDay(for: $0.startDate) == march18 }))

        #expect(points.count == 7)
        #expect(points.reduce(0) { $0 + $1.focusTime } == 25 * 60)
        #expect(points.reduce(0) { $0 + $1.breakTime } == 5 * 60)
        #expect(points.reduce(0) { $0 + $1.completedFocusCount } == 1)
        #expect(abs(pointForMarch18.sessionTime - 30 * 60) < 0.0001)
    }

    @Test func installedCacheCreditsAFullFocusBlockAtMidnightOnRelaunch() async throws {
        let (defaults, suiteName) = makeDefaults()
        defer { clear(defaults, suiteName: suiteName) }

        var settings = PomodoroSettings.default
        settings.focusMinutes = 20
        settings.targetRounds = 1

        let calendar = Calendar(identifier: .gregorian)
        let start = try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: 10, hour: 23, minute: 40)))
        let end = try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: 11, hour: 0, minute: 0)))
        let completedSession = makeCompletedSession(
            settings: settings,
            createdAt: start,
            completedAt: end.addingTimeInterval(15 * 60),
            segments: [
                makeSegment(
                    phase: .focus,
                    roundNumber: 1,
                    startDate: start,
                    endDate: end
                ),
                makeSegment(
                    phase: .longBreak,
                    roundNumber: 1,
                    startDate: end,
                    endDate: end.addingTimeInterval(15 * 60)
                )
            ]
        )

        saveValue([completedSession], for: TestStorageKey.completedSessions, defaults: defaults)

        let archiveBytes = try #require(defaults.data(forKey: TestStorageKey.completedSessions))
        let oldCache = ProductivityAggregateCache(
            schemaVersion: 4, totalFocusTime: 1_200, totalLongBreakTime: 900,
            completedSessionCount: 1, completedFocusCount: 1,
            dailySummaries: [
                ProductivityDailySummary(date: calendar.startOfDay(for: start), focusTime: 1_200,
                                         shortBreakTime: 0, longBreakTime: 0, completedFocusCount: 1)
            ],
            accountedSessionIDs: [completedSession.id]
        )
        saveValue(oldCache, for: PomodoroStore.StorageKey.productivityCache, defaults: defaults)

        let store = PomodoroStore(defaults: defaults)
        let summariesByDay = Dictionary(uniqueKeysWithValues: store.productivityCache.dailySummaries.map {
            (calendar.startOfDay(for: $0.date), $0)
        })
        let march10 = try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: 10)))
        let march11 = try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: 11)))

        #expect(summariesByDay[march10]?.completedFocusCount == 0)
        #expect(summariesByDay[march11]?.completedFocusCount == 1)
        #expect(store.productivityCache.completedFocusCount == 1)
        let persisted = try #require(defaults.data(forKey: PomodoroStore.StorageKey.productivityCache))
        #expect(try JSONDecoder().decode(ProductivityAggregateCache.self, from: persisted) == store.productivityCache)
        #expect(PomodoroStore(defaults: defaults).productivityCache == store.productivityCache)
        #expect(defaults.data(forKey: TestStorageKey.completedSessions) == archiveBytes)
    }

    @Test func clearProductivityHistoryRemovesPersistedHistoryButKeepsActiveSessionAndSettings() async throws {
        let (defaults, suiteName) = makeDefaults()
        defer { clear(defaults, suiteName: suiteName) }

        var settings = PomodoroSettings.default
        settings.focusMinutes = 45
        settings.keepScreenOn = false

        let start = Date(timeIntervalSince1970: 40_000)
        let completedSession = makeCompletedSession(
            settings: settings,
            createdAt: start.addingTimeInterval(-5_400),
            completedAt: start.addingTimeInterval(-1_800),
            segments: [
                makeSegment(
                    phase: .focus,
                    roundNumber: 1,
                    startDate: start.addingTimeInterval(-5_400),
                    endDate: start.addingTimeInterval(-2_700)
                ),
                makeSegment(
                    phase: .longBreak,
                    roundNumber: 1,
                    startDate: start.addingTimeInterval(-2_700),
                    endDate: start.addingTimeInterval(-1_800)
                )
            ]
        )

        var activeSession = SessionSnapshot.makeNew(settings: settings, now: start)
        let currentStep = try #require(activeSession.currentStep)
        activeSession.runState = .paused
        activeSession.segments = [
            ActivitySegment(
                id: UUID(),
                stepID: currentStep.id,
                phase: .focus,
                roundNumber: currentStep.roundNumber,
                startDate: start,
                endDate: start.addingTimeInterval(600)
            )
        ]

        saveValue(settings, for: PomodoroStore.StorageKey.settings, defaults: defaults)
        saveValue(activeSession, for: TestStorageKey.activeSession, defaults: defaults)
        saveValue([completedSession], for: TestStorageKey.completedSessions, defaults: defaults)

        let store = PomodoroStore(defaults: defaults)
        let preservedSettings = store.settings
        let preservedActiveSession = try #require(store.activeSession)

        #expect(store.completedSessions.count == 1)
        #expect(store.productivityCache.completedSessionCount == 1)

        store.clearProductivityHistory()

        #expect(store.completedSessions.isEmpty)
        #expect(store.productivityCache == .empty)
        #expect(store.settings == preservedSettings)
        #expect(store.activeSession == preservedActiveSession)

        let reloadedStore = PomodoroStore(defaults: defaults)
        #expect(reloadedStore.completedSessions.isEmpty)
        #expect(reloadedStore.productivityCache == .empty)
        #expect(reloadedStore.settings == preservedSettings)
        #expect(reloadedStore.activeSession == preservedActiveSession)
    }

    @Test func settingsPersistenceDoesNotRewriteProductivityDomains() async throws {
        let (defaults, suiteName) = makeDefaults()
        defer { clear(defaults, suiteName: suiteName) }

        let start = Date(timeIntervalSince1970: 45_000)
        let completedSession = makeCompletedSession(
            settings: .default,
            createdAt: start,
            completedAt: start.addingTimeInterval(1_500),
            segments: [
                makeSegment(
                    phase: .focus,
                    roundNumber: 1,
                    startDate: start,
                    endDate: start.addingTimeInterval(1_500)
                )
            ]
        )
        saveValue([completedSession], for: TestStorageKey.completedSessions, defaults: defaults)

        let store = PomodoroStore(defaults: defaults)
        #expect(store.completedSessions.map(\.id) == [completedSession.id])

        store.completedSessions = []
        store.productivityCache = .empty
        store.updateFocusMinutes(30)

        let reloadedStore = PomodoroStore(defaults: defaults)
        #expect(reloadedStore.settings.focusMinutes == 30)
        #expect(reloadedStore.completedSessions.map(\.id) == [completedSession.id])
        #expect(reloadedStore.productivityCache.completedSessionCount == 1)
    }

    @Test func focusDurationNormalizationRemovesQaMinuteOptionForRelease() async throws {
        let (defaults, suiteName) = makeDefaults()
        defer { clear(defaults, suiteName: suiteName) }

        var settings = PomodoroSettings.default
        settings.focusMinutes = 1
        saveValue(settings, for: PomodoroStore.StorageKey.settings, defaults: defaults)

        let store = PomodoroStore(defaults: defaults)
        store.normalizeSettingsIfNeeded()

        #expect(SettingsTimerField.focus.allowedValues.first == 15)
        #expect(SettingsTimerField.focus.allowedValues.contains(1) == false)
        #expect(store.settings.focusMinutes == 15)
    }

    @Test func glassDragOnlyPulsesOnceBeforeAnOptionalFlick() {
        let start = Date(timeIntervalSince1970: 100)
        var drag = BubbleDrag()
        drag.update(translation: CGSize(width: 20, height: 0), at: start)
        drag.update(translation: CGSize(width: 70, height: 100), at: start)
        #expect(drag.thresholdTime == nil)
        #expect(drag.releaseIntensity(velocity: 800, at: start + 1) == nil)

        drag.update(translation: CGSize(width: -65, height: 0), at: start)
        #expect(drag.thresholdTime == start)
        #expect(drag.releaseIntensity(velocity: -600, at: start + 0.04) == nil)
        drag.update(translation: .zero, at: start + 0.2)
        #expect(drag.releaseIntensity(velocity: 500, at: start + 0.2) == nil)
        drag.update(translation: CGSize(width: 90, height: 0), at: start + 0.3)
        #expect(drag.thresholdTime == start)
        #expect(drag.releaseIntensity(velocity: 320, at: start + 0.6) == nil)
        drag.update(translation: CGSize(width: 115, height: 0), at: start + 0.65)
        #expect(drag.releaseIntensity(velocity: 10, at: start + 0.68) == nil)
        #expect(drag.releaseIntensity(velocity: 320, at: start + 0.68) == 0.16)
        #expect(drag.releaseIntensity(velocity: -2000, at: start + 0.68) == 0.28)
    }

    @Test func glassPublishesOnDisplayTicksAndSettlesWhileHeld() {
        let driver = BubbleTouchDriver()
        defer { driver.reset() }
        let now = Date.now
        #expect(driver.update(translation: CGSize(width: 80, height: 0), at: now))
        #expect(!driver.update(translation: CGSize(width: 110, height: 0), at: now + 0.01))
        #expect(driver.frameDate == nil && driver.frame.lean == 0)

        driver.advance(at: now + 0.08)
        #expect(driver.frameDate == now + 0.08 && driver.frame.lean > 0)
        driver.advance(at: now + 2)
        #expect(driver.frameDate == nil && driver.frame.lean > 0 && driver.frame.slope == 0)

        driver.release()
        driver.advance(at: now + 3)
        #expect(driver.frameDate == nil && driver.frame.lean == 0)
        #expect(driver.update(translation: CGSize(width: -90, height: 0), at: now + 4))
        driver.reset()
        driver.advance(at: now + 5)
        #expect(driver.frameDate == nil && driver.frame.lean == 0 && driver.drag.offset == 0)
    }

    @Test func waterReversesOnBrakingAndIsQuieterDuringASlowPull() {
        let start = Date(timeIntervalSince1970: 100)
        func pull(duration: TimeInterval, samples: Int) -> BubbleTouchMotion {
            var motion = BubbleTouchMotion()
            for index in 0...samples {
                let progress = Double(index) / Double(samples)
                motion.pull(120 * progress, at: start + duration * progress)
            }
            return motion
        }

        let fast = pull(duration: 0.2, samples: 12)
        let slow = pull(duration: 1.2, samples: 72)
        let braking = fast.frame(at: start + 0.35)
        // Moving right raises the left edge first. Braking raises the right edge
        // while the finger still holds the glass to the right.
        #expect(fast.frame(at: start + 0.2).slope > 0)
        #expect(braking.lean > 0 && braking.slope < 0)
        #expect(abs(slow.frame(at: start + 1.35).slope) < abs(braking.slope) / 4)
        #expect(abs(slow.frame(at: start + 1.2).slope) < 0.005)
        let rebound = fast.frame(at: start + 0.62)
        #expect(rebound.slope > 0 && rebound.slope < abs(braking.slope))
        #expect(abs(braking.bend) > 0)
        #expect(fast.frame(at: start + 1.5).bend == 0)
    }

    @Test func touchingGlassKeepsItsFootStillAndWaterSettlesEvenWhileHeld() {
        let start = Date(timeIntervalSince1970: 100)
        var motion = BubbleTouchMotion()
        motion.pull(100, at: start)
        let moving = motion.frame(at: start + 0.06)
        #expect(moving.lean > 0 && moving.slope > 0)
        #expect(moving.surfaceSlope(at: 0.5) == moving.slope)
        #expect(moving.surfaceSlope(at: 1.08) == 0)
        let foot = CGPoint(x: 140, y: FocusScreenLayout.bubbleDiameter)
        #expect(foot.applying(moving.shear) == foot)

        let held = motion.frame(at: start + 2)
        #expect(held.lean > 0 && held.lean <= 16)
        #expect(held.slope == 0)
        motion.pull(0, at: start + 2)
        #expect(motion.frame(at: start + 2.06).slope < 0)

        // Catch the vessel before it finishes springing back.
        let reversal = start + 2.12
        let before = motion.frame(at: reversal)
        motion.pull(-150, at: reversal)
        let after = motion.frame(at: reversal)
        #expect(abs(after.lean - before.lean) < 0.001)
        #expect(abs(after.slope - before.slope) < 0.001)
        #expect(abs(after.bend - before.bend) < 0.001)
        motion.pull(0, at: start + 2.3)
        let rest = motion.frame(at: start + 4)
        #expect(rest.shear.isIdentity && rest.slope == 0)
    }

    @Test func bubbleRenderingPolicyKeepsLowPowerAnimationAtTwelveHertz() async throws {
        let normalPolicy = BubbleRenderingPolicy(
            isAnimating: true,
            reduceMotion: false,
            lowPowerModeEnabled: false
        )
        let lowPowerPolicy = BubbleRenderingPolicy(
            isAnimating: true,
            reduceMotion: false,
            lowPowerModeEnabled: true
        )
        let reduceMotionPolicy = BubbleRenderingPolicy(
            isAnimating: true,
            reduceMotion: true,
            lowPowerModeEnabled: false
        )

        #expect(BubbleRenderState.visibleAnimationRefreshInterval == 1.0 / 12.0)
        #expect(normalPolicy.animatesSurface)
        #expect(normalPolicy.rendersCaustic)
        #expect(lowPowerPolicy.animatesSurface)
        #expect(!lowPowerPolicy.rendersCaustic)
        #expect(!reduceMotionPolicy.animatesSurface)
    }

    @Test func interruptedMorphKeepsTheCurrentOutlineAndLiquidAcrossAllThreePhases() {
        func state(_ phase: SessionPhase, progress: Double) -> BubbleRenderState {
            BubbleRenderState(
                phase: phase, targetEndDate: nil, remainingDuration: 60, progress: progress,
                plannedDuration: 300, isAnimating: false, shouldTickSeconds: false, summary: nil
            )
        }

        let focus = state(.focus, progress: 0.8)
        let short = state(.shortBreak, progress: 0)
        let long = state(.longBreak, progress: 0)
        let start = Date(timeIntervalSince1970: 10_000)
        let first = BubbleTransition(interrupting: nil, from: focus, to: short, at: start)
        let back = start.addingTimeInterval(0.14)
        let visible = first.frame(toward: short, at: back)
        #expect(visible.phase.shortBreak > 0 && visible.phase.shortBreak < 1)
        #expect(visible.liquid.fillRatio > 0.12)

        let reverse = BubbleTransition(interrupting: first, from: short, to: focus, at: back)
        let resumed = reverse.frame(toward: focus, at: back)
        #expect(resumed.phase == visible.phase)
        #expect(resumed.liquid == visible.liquid)

        let next = back.addingTimeInterval(0.1)
        let third = BubbleTransition(interrupting: reverse, from: focus, to: long, at: next)
        let middle = third.frame(toward: long, at: next.addingTimeInterval(0.17))
        #expect(middle.phase.shortBreak > 0 && middle.phase.shortBreak < visible.phase.shortBreak)
        #expect(middle.phase.longBreak > 0)
        #expect(middle.phase.blendedValue { $0 == .focus ? 1 : 0 } > 0)
        let final = third.frame(toward: long, at: next.addingTimeInterval(0.4))
        #expect(final.phase == BubblePhaseMorph(.longBreak))
        #expect(final.liquid.fillRatio == 0.12)
    }

    @Test func darkGlassRadiiFollowTheOutlineAcrossTheSeamAndDuringMorphs() {
        let size = FocusScreenLayout.bubbleDiameter
        let rect = CGRect(x: 0, y: 0, width: size, height: size)
        let halfway = BubblePhaseMorph(from: BubblePhaseMorph(.focus), to: .shortBreak, progress: 0.5)
        let interrupted = BubblePhaseMorph(from: halfway, to: .longBreak, progress: 0.35)
        for morph in [BubblePhaseMorph(.focus), BubblePhaseMorph(.shortBreak), BubblePhaseMorph(.longBreak),
                      halfway, interrupted] {
            let profile = BubbleGlassProfile.profile(for: morph)
            let path = morph.shape.path(in: rect)
            #expect(profile.radii.first == profile.radii.last)
            #expect(profile.radii.allSatisfy { $0.isFinite && $0 > 0 })
            // Sample the original Beziers more densely than the glass shader and compare
            // distances directly. Path.contains flattens curves near the boundary.
            let count = profile.radii.count - 1
            let errors = BubbleVessel.polygon(of: path, curveSteps: 100).map { point in
                let x = point.x - profile.center.x
                let y = point.y - profile.center.y
                let t = (atan2(y, x) / .pi + 1) * Double(count) / 2
                let index = min(Int(t), count - 1)
                let r0 = Double(profile.radii[index])
                let r1 = Double(profile.radii[index + 1])
                return abs(hypot(x, y) - (r0 + (r1 - r0) * (t - Double(index))))
            }
            #expect((errors.max() ?? .infinity) < 0.05)
        }
    }

    @Test func moonlightLiquidFollowsDarkFocusThroughTransitions() async throws {
        let focus = BubblePhaseMorph(.focus)
        let shortBreak = BubblePhaseMorph(.shortBreak)
        let longBreak = BubblePhaseMorph(.longBreak)
        let halfwayToBreak = BubblePhaseMorph(from: focus, to: .shortBreak, progress: 0.5)

        #expect(BubbleLiquidShader.moonlightWeight(for: focus, isDark: true) == 1)
        #expect(BubbleLiquidShader.moonlightWeight(for: shortBreak, isDark: true) == 0)
        #expect(BubbleLiquidShader.moonlightWeight(for: longBreak, isDark: true) == 0)
        #expect(BubbleLiquidShader.moonlightWeight(for: focus, isDark: false) == 0)
        // It fades with the phase change instead of switching off at some point in it.
        #expect(abs(BubbleLiquidShader.moonlightWeight(for: halfwayToBreak, isDark: true) - 0.5) < 0.0001)
    }

    @Test func darkFocusButtonUsesTheRicherAmberAndBreaksKeepTheirWash() async throws {
        let environment = EnvironmentValues()
        func tint(_ action: FocusPrimaryAction, _ phase: SessionPhase, _ scheme: ColorScheme) -> Color.Resolved {
            FocusControlColors.primaryButtonTint(for: action, phase: phase, colorScheme: scheme).resolve(in: environment)
        }
        let richAmber = VibePalette.amberGoldRich.opacity(0.40).resolve(in: environment)

        #expect(tint(.resume, .focus, .dark) == richAmber)
        #expect(tint(.done, .focus, .dark) == richAmber)
        #expect(tint(.resume, .focus, .light) == VibePalette.amberGold.opacity(0.42).resolve(in: environment))
        #expect(tint(.start, .shortBreak, .dark) == VibePalette.softMist.opacity(0.34).resolve(in: environment))
        #expect(tint(.done, .longBreak, .dark) == VibePalette.softJade.opacity(0.34).resolve(in: environment))
        #expect(tint(.pause, .focus, .dark) == Color.white.opacity(0.10).resolve(in: environment))
    }

    @Test func finishedSessionSummaryCountsBlocksBreaksAndFocusShare() async throws {
        var settings = PomodoroSettings.default
        settings.focusMinutes = 25
        settings.shortBreakMinutes = 5
        settings.longBreakMinutes = 15
        settings.targetRounds = 3

        let start = Date(timeIntervalSince1970: 40_000)
        var session = SessionSnapshot.makeNew(settings: settings, now: start)
        _ = PomodoroEngine.startOrResume(session: &session, now: start)

        // The first focus block and its break, then ten minutes into the second block.
        let finish = start.addingTimeInterval((25 + 5 + 10) * 60)
        _ = PomodoroEngine.reconcile(session: &session, now: finish)
        #expect(FocusRenderState.nodeStates(for: session, fallbackRounds: 3) == [.filled, .half, .inactive])

        // Finishing early stops the second block, so its marker shows it as unfinished.
        _ = PomodoroEngine.finishSessionEarly(session: &session, now: finish)
        #expect(FocusRenderState.nodeStates(for: session, fallbackRounds: 3) == [.filled, .skipped, .inactive])

        let statistics = session.statistics(now: finish)
        let summary = BubbleSessionSummary(session: session, statistics: statistics)
        #expect(abs(summary.focusTime - 35 * 60) < 1)
        #expect(abs(summary.focusShare - 35.0 / 75.0) < 0.001)
        #expect(FocusRenderState.summaryCaption(for: statistics, targetRounds: 3) == "1 of 3 focus blocks · 5m break")

        let single = SessionStatistics(focusTime: 25 * 60, shortBreakTime: 0, longBreakTime: 0, completedFocusCount: 1)
        #expect(FocusRenderState.summaryCaption(for: single, targetRounds: 1) == "1 of 1 focus block")
    }

    @Test func finishedSessionVesselRestsBelowTheRimWithACalmSurface() async throws {
        func summaryState(focusShare: Double) -> BubbleRenderState {
            BubbleRenderState(
                phase: .longBreak,
                targetEndDate: nil,
                remainingDuration: 0,
                progress: 0,
                plannedDuration: 15 * 60,
                isAnimating: false,
                shouldTickSeconds: false,
                summary: BubbleSessionSummary(focusTime: 100 * 60 * focusShare, focusShare: focusShare)
            )
        }

        let full = BubbleLiquidVisualState(renderState: summaryState(focusShare: 1), at: .now)
        #expect(abs(full.fillRatio - BubbleLiquidVisualState.fullRestingFillRatio) < 0.0001)
        #expect(full.surfaceCalm == 1)
        #expect(full.stepBoundaryCueProgress == 0)

        let empty = BubbleLiquidVisualState(renderState: summaryState(focusShare: 0), at: .now)
        #expect(abs(empty.fillRatio - 0.12) < 0.0001)

        let half = BubbleLiquidVisualState(renderState: summaryState(focusShare: 0.5), at: .now)
        #expect(half.fillRatio > 0.12 && half.fillRatio < full.fillRatio)

        // The last step's final second overfills the vessel; the summary never does.
        let ending = BubbleRenderState(
            phase: .longBreak,
            targetEndDate: nil,
            remainingDuration: 0,
            progress: 0,
            plannedDuration: 15 * 60,
            isAnimating: false,
            shouldTickSeconds: false,
            summary: nil
        )
        #expect(BubbleLiquidVisualState(renderState: ending, at: .now).fillRatio > 1)
        #expect(full.fillRatio < 0.9)
    }

    @Test func completionDurationsSplitIntoNumbersAndUnits() async throws {
        let parts = FocusCompletionFormatting.durationParts(100 * 60)
        #expect(parts == [
            FocusCompletionFormatting.DurationPart(value: "1", unit: "h"),
            FocusCompletionFormatting.DurationPart(value: "40", unit: "m")
        ])
        #expect(FocusCompletionFormatting.durationText(100 * 60) == "1h 40m")
        #expect(FocusCompletionFormatting.durationText(2 * 3_600) == "2h")
        #expect(FocusCompletionFormatting.durationText(25 * 60) == "25m")
        #expect(FocusCompletionFormatting.durationText(45) == "45s")
    }

    @Test func shortBlocksTextDropsOnlyTheWordFocus() async throws {
        #expect(FocusCompletionFormatting.focusBlocksText(completed: 10, targetRounds: 10) == "10 of 10 focus blocks")
        #expect(FocusCompletionFormatting.blocksText(completed: 10, targetRounds: 10) == "10 of 10 blocks")
        #expect(FocusCompletionFormatting.blocksText(completed: 1, targetRounds: 1) == "1 of 1 block")
    }

    @Test func vesselCrossSectionAndSurfaceFollowTheWaterLine() async throws {
        let rect = CGRect(x: 0, y: 0, width: 280, height: 280)
        let outline = BubbleVessel.polygon(of: Path(ellipseIn: rect.insetBy(dx: 40, dy: 40)))

        // A circle of radius 100 centered in the frame is 200 wide at its middle.
        let middle = try #require(BubbleVessel.horizontalExtent(of: outline, atY: 140))
        #expect(abs(middle.lowerBound - 40) < 1)
        #expect(abs(middle.upperBound - 240) < 1)
        #expect(BubbleVessel.horizontalExtent(of: outline, atY: 20) == nil)

        // Half full: the surface spans the vessel around the middle; full or empty: no surface.
        let surface = try #require(BubbleVessel.surface(in: rect, innerOutline: outline, fillRatio: 0.5))
        #expect(abs(surface.waterlineY - 140) < 1)
        #expect(abs(surface.centerX - 140) < 1)
        #expect(surface.radius * 2 > 195)
        #expect(surface.depth > 0 && surface.depth <= 12)
        #expect(BubbleVessel.surface(in: rect, innerOutline: outline, fillRatio: 1.08) == nil)
        #expect(BubbleVessel.surface(in: rect, innerOutline: outline, fillRatio: 0) == nil)

        // The shader's cross-sections span the inside of the glass: rows from its top to its
        // bottom, then columns from its left to its right.
        let sections = BubbleVessel.crossSections(of: outline, count: 5)
        #expect(abs(sections.bounds.minY - 40) < 1 && abs(sections.bounds.maxY - 240) < 1)
        #expect(abs(sections.bounds.minX - 40) < 1 && abs(sections.bounds.maxX - 240) < 1)
        #expect(sections.values.count == 20)
        // The middle row and the middle column cross the circle at its widest.
        #expect(abs(Double(sections.values[4]) - 40) < 1 && abs(Double(sections.values[5]) - 240) < 1)
        #expect(abs(Double(sections.values[14]) - 40) < 1 && abs(Double(sections.values[15]) - 240) < 1)
        // The first row sits just inside the top of the circle, around its middle.
        #expect(abs(Double(sections.values[0] + sections.values[1]) / 2 - 140) < 1)
        #expect(sections.values[1] - sections.values[0] < 30)
    }

    @Test func appearanceModeDefaultsToSystemAndPersistsUpdates() async throws {
        let (defaults, suiteName) = makeDefaults()
        defer { clear(defaults, suiteName: suiteName) }

        let store = PomodoroStore(defaults: defaults)

        #expect(store.settings.appearanceMode == .system)

        store.setAppearanceMode(.dark)
        #expect(store.settings.appearanceMode == .dark)

        let reloadedStore = PomodoroStore(defaults: defaults)
        #expect(reloadedStore.settings.appearanceMode == .dark)
    }

    @Test func appearanceMenuListsFollowSystemFirst() async throws {
        #expect(PomodoroAppearanceMode.allCases == [.system, .light, .dark])
        #expect(PomodoroAppearanceMode.allCases.map(\.title) == ["Follow System", "Light", "Dark"])
    }

    @Test func notificationPermissionReadsSystemStatuses() async throws {
        #expect(NotificationPermission(UNAuthorizationStatus.notDetermined) == .notDetermined)
        #expect(NotificationPermission(UNAuthorizationStatus.denied) == .denied)
        #expect(NotificationPermission(UNAuthorizationStatus.authorized) == .allowed)
        #expect(NotificationPermission(UNAuthorizationStatus.provisional) == .allowed)
        #expect(NotificationPermission(UNAuthorizationStatus.ephemeral) == .allowed)
    }

    @Test func alertsCardLinksToIOSSettingsOnlyWhenIOSBlocksAnEnabledSwitch() async throws {
        let blocked = SettingsAlertsPresentation(notificationsEnabled: true, permission: .denied)
        #expect(blocked.opensSystemSettings)
        #expect(blocked.soundDetail == SettingsAlertsPresentation.inAppSoundDetail)

        let switchedOff = SettingsAlertsPresentation(notificationsEnabled: false, permission: .denied)
        #expect(switchedOff.opensSystemSettings == false)
        #expect(switchedOff.soundDetail == SettingsAlertsPresentation.inAppSoundDetail)

        for permission in [NotificationPermission.unknown, .notDetermined, .allowed] {
            let on = SettingsAlertsPresentation(notificationsEnabled: true, permission: permission)
            #expect(on.opensSystemSettings == false)
            #expect(on.soundDetail == nil)

            let off = SettingsAlertsPresentation(notificationsEnabled: false, permission: permission)
            #expect(off.opensSystemSettings == false)
            #expect(off.soundDetail == SettingsAlertsPresentation.inAppSoundDetail)
        }
    }

    @Test func soundStillPlaysInTheAppWithNotificationsOff() async throws {
        let (defaults, suiteName) = makeDefaults()
        defer { clear(defaults, suiteName: suiteName) }

        var settings = PomodoroSettings.default
        settings.targetRounds = 2
        settings.notificationsEnabled = false
        settings.soundEnabled = true

        let player = RecordingReminderFeedbackPlayer()
        let store = makeStoreWithRunningSession(
            settings: settings,
            start: Date(),
            defaults: defaults,
            feedbackPlayer: player
        )

        #expect(store.notificationPlans(now: Date()).isEmpty)

        store.skipCurrentStep()

        #expect(player.playedActionBatches == [[
            .sound(ReminderSoundResource(style: .marimba, cue: .next)),
            .haptic(.softImpact)
        ]])
    }

    @Test func legacySettingsDecodeWithSystemAppearanceMode() async throws {
        let legacySettingsJSON = Data("""
        {
            "focusMinutes": 45,
            "shortBreakMinutes": 10,
            "longBreakMinutes": 20,
            "targetRounds": 3,
            "keepScreenOn": false,
            "notificationsEnabled": true,
            "soundEnabled": false,
            "hapticsEnabled": true
        }
        """.utf8)

        let decoded = try JSONDecoder().decode(PomodoroSettings.self, from: legacySettingsJSON)

        #expect(decoded.focusMinutes == 45)
        #expect(decoded.shortBreakMinutes == 10)
        #expect(decoded.longBreakMinutes == 20)
        #expect(decoded.targetRounds == 3)
        #expect(decoded.keepScreenOn == false)
        #expect(decoded.soundEnabled == false)
        #expect(decoded.soundStyle == .marimba)
        #expect(decoded.appearanceMode == .system)
    }

    @Test func productivityEmptyCacheProducesZeroBucketsForAllRanges() async throws {
        let (defaults, suiteName) = makeDefaults()
        defer { clear(defaults, suiteName: suiteName) }

        let store = PomodoroStore(defaults: defaults)
        let now = try #require(Calendar(identifier: .gregorian).date(from: DateComponents(year: 2026, month: 3, day: 20, hour: 12)))

        let week = store.chartPoints(for: .week, now: now)
        let month = store.chartPoints(for: .month, now: now)
        let year = store.chartPoints(for: .year, now: now)

        #expect(week.count == 7)
        #expect(month.count == 30)
        #expect(year.count == 12)
        #expect((week + month + year).allSatisfy { point in
            point.focusTime == 0
                && point.breakTime == 0
                && point.completedFocusCount == 0
        })
        #expect(store.productivityCache.averageFocusHoursPerDay == nil)
    }

    @Test func dailyFocusAverageHasNoValueWithoutAFocusDay() async throws {
        let (defaults, suiteName) = makeDefaults()
        defer { clear(defaults, suiteName: suiteName) }

        let calendar = Calendar(identifier: .gregorian)
        let start = try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: 10, hour: 9)))
        let end = start.addingTimeInterval(5 * 60)
        // A session whose focus was skipped at once and whose break ran: finished, but no focus day.
        let breakOnly = makeCompletedSession(
            settings: .default,
            createdAt: start,
            completedAt: end,
            segments: [
                makeSegment(phase: .shortBreak, roundNumber: 1, startDate: start, endDate: end)
            ]
        )

        saveValue([breakOnly], for: TestStorageKey.completedSessions, defaults: defaults)

        let store = PomodoroStore(defaults: defaults)

        #expect(store.productivityCache.completedSessionCount == 1)
        #expect(store.productivityCache.averageFocusHoursPerDay == nil)
        #expect(store.productivitySnapshot(for: .week, now: end).averageFocusHoursPerDay == nil)
    }

    @Test func productivityEmptySummaryFormattingUsesZeroStateText() async throws {
        #expect(ProductivityValueFormatting.lifetimeDurationText(0) == "0m")
        #expect(ProductivityValueFormatting.summaryAverageFocusText(nil) == "—")
        #expect(ProductivityValueFormatting.summaryAverageFocusActiveDayAccessibilityValue(nil) == "No days with focus yet")
        // A measured average under half a minute still rounds to 0m; only "no days" gets the dash.
        #expect(ProductivityValueFormatting.summaryAverageFocusText(20.0 / 3_600) == "0m")
        #expect(ProductivityValueFormatting.summaryStreakText(0) == "0d")
    }

    @Test func productivityMonthDisplayBucketsKeepOneSlotPerDay() async throws {
        let calendar = Calendar(identifier: .gregorian)
        let start = try #require(calendar.date(from: DateComponents(year: 2026, month: 2, day: 20)))
        let points = (0..<30).map { offset in
            ProductivityChartPoint(
                startDate: calendar.date(byAdding: .day, value: offset, to: start)!,
                label: "",
                focusTime: Double(offset + 1) * 60,
                breakTime: Double(offset % 2) * 60,
                completedFocusCount: offset.isMultiple(of: 3) ? 1 : 0
            )
        }
        let buckets = ProductivityChartDisplay.displayBuckets(from: points, range: .month)
        let expectedLastDay = try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: 21)))

        #expect(buckets.count == 30)
        #expect(buckets.map(\.focusTime) == points.map(\.focusTime))
        #expect(buckets.map(\.breakTime) == points.map(\.breakTime))
        #expect(buckets.map(\.completedFocusCount) == points.map(\.completedFocusCount))
        #expect(buckets.first?.labelDate == points.first?.startDate)
        #expect(buckets.last?.labelDate == expectedLastDay)
    }

    @Test func productivityLongMonthDisplayBucketsPreserveDenseThirtyDayTotals() async throws {
        let calendar = Calendar(identifier: .gregorian)
        let start = try #require(calendar.date(from: DateComponents(year: 2026, month: 4, day: 1)))
        let points = (0..<30).map { offset in
            ProductivityChartPoint(
                startDate: calendar.date(byAdding: .day, value: offset, to: start)!,
                label: "",
                focusTime: Double(12 + offset) * 60,
                breakTime: Double((offset % 5) + 1) * 60,
                completedFocusCount: offset.isMultiple(of: 2) ? 2 : 1
            )
        }

        let buckets = ProductivityChartDisplay.displayBuckets(from: points, range: .month)

        #expect(buckets.count == 30)
        #expect(buckets.map(\.slotIndex) == Array(0..<30))
        #expect(buckets.reduce(0) { $0 + $1.focusTime } == points.reduce(0) { $0 + $1.focusTime })
        #expect(buckets.reduce(0) { $0 + $1.breakTime } == points.reduce(0) { $0 + $1.breakTime })
        #expect(buckets.reduce(0) { $0 + $1.completedFocusCount } == points.reduce(0) { $0 + $1.completedFocusCount })
    }

    @Test func productivityYearDisplayBucketsPreserveTwelveMonthTotals() async throws {
        let calendar = Calendar(identifier: .gregorian)
        let start = try #require(calendar.date(from: DateComponents(year: 2025, month: 6, day: 1)))
        let points = (0..<12).map { offset in
            ProductivityChartPoint(
                startDate: calendar.date(byAdding: .month, value: offset, to: start)!,
                label: "",
                focusTime: Double(offset + 1) * 3_600,
                breakTime: Double(offset + 2) * 1_200,
                completedFocusCount: offset + 1
            )
        }

        let buckets = ProductivityChartDisplay.displayBuckets(from: points, range: .year)

        #expect(buckets.count == 12)
        #expect(buckets.map(\.slotIndex) == Array(0..<12))
        #expect(buckets.reduce(0) { $0 + $1.focusTime } == points.reduce(0) { $0 + $1.focusTime })
        #expect(buckets.reduce(0) { $0 + $1.breakTime } == points.reduce(0) { $0 + $1.breakTime })
        #expect(buckets.reduce(0) { $0 + $1.completedFocusCount } == points.reduce(0) { $0 + $1.completedFocusCount })
    }

    @Test func productivityMonthAxisLabelsEveryWeekBackFromToday() async throws {
        let calendar = Calendar(identifier: .gregorian)
        let start = try #require(calendar.date(from: DateComponents(year: 2026, month: 2, day: 20)))
        let points = (0..<30).map { offset in
            ProductivityChartPoint(
                startDate: calendar.date(byAdding: .day, value: offset, to: start)!,
                label: "",
                focusTime: 0,
                breakTime: 0,
                completedFocusCount: 0
            )
        }
        let buckets = ProductivityChartDisplay.displayBuckets(from: points, range: .month)
        let labels = buckets.enumerated()
            .filter { ProductivityRange.month.showsAxisLabel(atSlot: $0.offset, slotCount: buckets.count) }
            .map { ProductivityChartFormatting.xAxisLabel(for: $0.element.labelDate, range: .month) }

        #expect(labels == ["21 Feb", "28 Feb", "7 Mar", "14 Mar", "21 Mar"])
        #expect((0..<7).allSatisfy { ProductivityRange.week.showsAxisLabel(atSlot: $0, slotCount: 7) })
        #expect((0..<12).allSatisfy { ProductivityRange.year.showsAxisLabel(atSlot: $0, slotCount: 12) })
    }

    @Test func productivityYearAxisUsesSingleLetterEnglishMonths() async throws {
        let calendar = Calendar(identifier: .gregorian)
        let january = try #require(calendar.date(from: DateComponents(year: 2026, month: 1, day: 1)))
        let september = try #require(calendar.date(from: DateComponents(year: 2026, month: 9, day: 1)))
        let november = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 1)))

        let buckets = [
            ProductivityDisplayBucket(
                slotIndex: 0,
                startDate: january,
                endDate: calendar.date(byAdding: .month, value: 1, to: january)!,
                xDate: january.addingTimeInterval(15 * 24 * 3600),
                labelDate: january,
                focusTime: 0,
                breakTime: 0,
                completedFocusCount: 0
            ),
            ProductivityDisplayBucket(
                slotIndex: 1,
                startDate: september,
                endDate: calendar.date(byAdding: .month, value: 1, to: september)!,
                xDate: september.addingTimeInterval(15 * 24 * 3600),
                labelDate: september,
                focusTime: 0,
                breakTime: 0,
                completedFocusCount: 0
            ),
            ProductivityDisplayBucket(
                slotIndex: 2,
                startDate: november,
                endDate: calendar.date(byAdding: .month, value: 1, to: november)!,
                xDate: november.addingTimeInterval(15 * 24 * 3600),
                labelDate: november,
                focusTime: 0,
                breakTime: 0,
                completedFocusCount: 0
            )
        ]

        #expect(ProductivityChartFormatting.xAxisLabel(for: buckets[0].labelDate, range: .year) == "J")
        #expect(ProductivityChartFormatting.xAxisLabel(for: buckets[1].labelDate, range: .year) == "S")
        #expect(ProductivityChartFormatting.xAxisLabel(for: buckets[2].labelDate, range: .year) == "N")
    }

    @Test func productivityFormattingHandlesExtremeDurations() async throws {
        #expect(ProductivityValueFormatting.compactDurationText(-42) == "0m")
        #expect(ProductivityValueFormatting.compactDurationText(42) == "42s")
        #expect(ProductivityValueFormatting.compactDurationText((27 * 3_600) + (14 * 60)) == "27h 14m")
        #expect(ProductivityValueFormatting.lifetimeDurationText(27 * 3_600 + 14 * 60) == "27h 14m")
        #expect(ProductivityValueFormatting.lifetimeDurationText(99 * 3_600 + 59 * 60) == "99h 59m")
        #expect(ProductivityValueFormatting.lifetimeDurationText(460 * 3_600 + 12 * 60) == "460h")
        #expect(ProductivityValueFormatting.lifetimeDurationText(100 * 24 * 3_600 + 23 * 3_600) == "2423h")
        #expect(ProductivityValueFormatting.lifetimeDurationAccessibilityValue(460 * 3_600 + 12 * 60) == "460 hours")
        #expect(ProductivityValueFormatting.lifetimeDurationAccessibilityValue(3_600 + 60) == "1 hour 1 minute")
        #expect(ProductivityValueFormatting.summaryAverageFocusText(12.5) == "12h 30m")
        #expect(ProductivityValueFormatting.summaryStreakText(-8) == "0d")
    }

    @Test func productivityTimeAxisUsesRoundSteps() async throws {
        let underHour = ProductivityChartFormatting.timeAxisStyle(for: 59 * 60)
        let underTwoHours = ProductivityChartFormatting.timeAxisStyle(for: 90 * 60)
        let overTwoHours = ProductivityChartFormatting.timeAxisStyle(for: 2 * 3_600 + 10 * 60)
        let busyWeek = ProductivityChartFormatting.timeAxisStyle(for: 17 * 3_600 + 5 * 60)
        let busyMonth = ProductivityChartFormatting.timeAxisStyle(for: 66 * 3_600 + 35 * 60)

        #expect(underHour.step == 20 * 60)
        #expect(underHour.values == [0, 1_200, 2_400, 3_600])

        #expect(underTwoHours.step == 3_600)
        #expect(underTwoHours.values == [0, 3_600, 7_200])

        #expect(overTwoHours.step == 3_600)
        #expect(overTwoHours.values == [0, 3_600, 7_200, 10_800])

        #expect(busyWeek.step == 5 * 3_600)
        #expect(busyWeek.upperBound == 20 * 3_600)

        #expect(busyMonth.step == 20 * 3_600)
        #expect(busyMonth.upperBound == 80 * 3_600)
    }

    @Test func productivityTimeAxisHandlesLargeDurations() async throws {
        let zero = ProductivityChartFormatting.timeAxisStyle(for: 0)
        let dayPlus = ProductivityChartFormatting.timeAxisStyle(for: 27 * 3_600 + 17 * 60)

        #expect(zero.step == 1_200)
        #expect(zero.values == [0, 1_200, 2_400, 3_600])
        #expect(dayPlus.step == 10 * 3_600)
        #expect(dayPlus.upperBound == 30 * 3_600)
        #expect(dayPlus.values.last == 30.0 * 3_600)
    }

    @Test func productivityAxesStayReadableForAnyBucketSize() async throws {
        let durations = (0...220).map { 60 * pow(1.07, Double($0)) }

        for duration in durations {
            let style = ProductivityChartFormatting.timeAxisStyle(for: duration)
            let labels = style.values.map(ProductivityChartFormatting.axisDurationText)

            #expect(style.values.count <= 5, "\(duration)s gave \(style.values.count) ticks")
            #expect(style.upperBound >= duration)
            if duration > 3_600 {
                #expect(style.step.truncatingRemainder(dividingBy: 3_600) == 0)
                #expect(labels.allSatisfy { !$0.contains("m") }, "\(labels)")
            }
        }
    }

    @Test func productivityChartLabelsStayShort() async throws {
        #expect(ProductivityValueFormatting.compactDurationText(2 * 3_600) == "2h")
        #expect(ProductivityValueFormatting.compactDurationText(3_600 + 5 * 60) == "1h 5m")
        #expect(ProductivityValueFormatting.compactDurationText(0) == "0m")
        #expect(ProductivityChartFormatting.axisDurationText(0) == "0")
        #expect(ProductivityChartFormatting.axisDurationText(40 * 60) == "40m")
        #expect(ProductivityChartFormatting.axisDurationText(25 * 3_600) == "25h")
    }

    @Test func productivityRhythmSlotsReadFocusBreaksAndBlocks() async throws {
        let day = makeDisplayBucket(focusTime: 5 * 3_600, breakTime: 3_600 + 30 * 60, completedFocusCount: 12)
        let single = makeDisplayBucket(focusTime: 25 * 60, breakTime: 5 * 60, completedFocusCount: 1)

        #expect(ProductivityRhythmTotals([day]).accessibilityText == "5 hours of focus, 1 hour 30 minutes of breaks, 12 focus blocks")
        #expect(ProductivityRhythmTotals([single]).accessibilityText == "25 minutes of focus, 5 minutes of breaks, 1 focus block")
        #expect(ProductivityRhythmTotals([makeDisplayBucket()]).accessibilityText == "0 minutes of focus, 0 minutes of breaks, 0 focus blocks")
    }

    @Test func productivityRhythmTotalsAddUpAndAverageOnlyActiveSlots() async throws {
        let buckets = [
            makeDisplayBucket(focusTime: 3 * 3_600, breakTime: 30 * 60, completedFocusCount: 7),
            makeDisplayBucket(),
            makeDisplayBucket(focusTime: 3_600, breakTime: 15 * 60, completedFocusCount: 2),
            makeDisplayBucket(breakTime: 10 * 60)
        ]
        let totals = ProductivityRhythmTotals(buckets)

        #expect(totals.focusTime == 4 * 3_600)
        #expect(totals.breakTime == 55 * 60)
        #expect(totals.completedFocusCount == 9)
        // Like Daily Focus Avg, slots without focus stay out of the average.
        #expect(ProductivityRhythmTotals.averageFocus(over: buckets) == 2 * 3_600)
        #expect(ProductivityRhythmTotals.averageFocus(over: [makeDisplayBucket()]) == 0)
    }

    @Test func productivitySessionListShowsTheLatestInTheInterval() async throws {
        let base = Date(timeIntervalSince1970: 1_800_000_000)
        let hourly = (0..<8).map { makeStartedSession(at: base.addingTimeInterval(Double($0) * 3_600)) }
        let earlier = makeStartedSession(at: base.addingTimeInterval(-3_600))

        let latest = ProductivitySessionList.rows(
            from: hourly + [earlier],
            startingFrom: base,
            before: base.addingTimeInterval(8 * 3_600)
        )
        let twoHours = ProductivitySessionList.rows(
            from: hourly,
            startingFrom: base.addingTimeInterval(2 * 3_600),
            before: base.addingTimeInterval(4 * 3_600)
        )

        #expect(latest.sessions.map(\.startDate) == (3..<8).reversed().map { base.addingTimeInterval(Double($0) * 3_600) })
        #expect(latest.hiddenCount == 3)
        #expect(latest.limitCaption == "Latest 5 of 8")
        #expect(twoHours.sessions.map(\.startDate) == [base.addingTimeInterval(3 * 3_600), base.addingTimeInterval(2 * 3_600)])
        #expect(twoHours.hiddenCount == 0)
        #expect(twoHours.limitCaption == nil)
    }

    @Test func productivityLimitCaptionOnlyAppearsWhenRowsAreHidden() {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let sessions = (0..<6).map { makeStartedSession(at: start.addingTimeInterval(Double($0) * 3_600)) }
        func caption(hours: Int) -> String? {
            ProductivitySessionList.rows(
                from: sessions,
                startingFrom: start,
                before: start.addingTimeInterval(Double(hours) * 3_600)
            ).limitCaption
        }
        #expect(caption(hours: 0) == nil)
        #expect(caption(hours: 5) == nil)
        #expect(caption(hours: 6) == "Latest 5 of 6")
    }

    @Test func completedSessionKnowsWhichRoundsRanTheirFullLength() async throws {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let session = makeCompletedSession(
            settings: .default,
            createdAt: start.addingTimeInterval(-60),
            completedAt: start.addingTimeInterval(3_600),
            segments: [
                makeSegment(phase: .focus, roundNumber: 1, startDate: start, endDate: start.addingTimeInterval(25 * 60)),
                makeSegment(phase: .shortBreak, roundNumber: 1, startDate: start.addingTimeInterval(25 * 60), endDate: start.addingTimeInterval(30 * 60)),
                makeSegment(phase: .focus, roundNumber: 2, startDate: start.addingTimeInterval(30 * 60), endDate: start.addingTimeInterval(40 * 60)),
                makeSegment(phase: .focus, roundNumber: 2, startDate: start.addingTimeInterval(45 * 60), endDate: start.addingTimeInterval(50 * 60))
            ]
        )

        #expect(session.startDate == start)
        #expect(session.isFocusRoundCompleted(1))
        #expect(!session.isFocusRoundCompleted(2))
        #expect(!session.isFocusRoundCompleted(3))
        #expect(session.completedFocusCount == 1)
    }

    @Test func productivitySessionStartsReadTodayYesterdayOrTheDate() async throws {
        let calendar = Calendar(identifier: .gregorian)
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 9, hour: 12)))
        let today = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 9, hour: 8, minute: 30)))
        let yesterday = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 8, hour: 14)))
        let saturday = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 7, hour: 9)))

        #expect(ProductivityChartFormatting.sessionStartText(today, now: now, calendar: calendar) == "Today\u{2002}08:30")
        #expect(ProductivityChartFormatting.sessionStartText(yesterday, now: now, calendar: calendar) == "Yesterday\u{2002}14:00")
        #expect(ProductivityChartFormatting.sessionStartText(saturday, now: now, calendar: calendar) == "Sat 7 Nov\u{2002}09:00")
        #expect(ProductivityChartFormatting.sessionStartAccessibilityText(saturday, now: now, calendar: calendar) == "Saturday 7 November at 09:00")
    }

    @Test func productivityRangeCaptionNamesTheDatesCovered() async throws {
        let calendar = Calendar(identifier: .gregorian)
        let weekStart = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 3)))
        let splitWeekStart = try #require(calendar.date(from: DateComponents(year: 2026, month: 10, day: 28)))
        let monthStart = try #require(calendar.date(from: DateComponents(year: 2026, month: 10, day: 11)))
        let yearStart = try #require(calendar.date(from: DateComponents(year: 2025, month: 12, day: 1)))

        let week = makeChartBuckets(from: weekStart, count: 7, component: .day, range: .week, calendar: calendar)
        let splitWeek = makeChartBuckets(from: splitWeekStart, count: 7, component: .day, range: .week, calendar: calendar)
        let month = makeChartBuckets(from: monthStart, count: 30, component: .day, range: .month, calendar: calendar)
        let year = makeChartBuckets(from: yearStart, count: 12, component: .month, range: .year, calendar: calendar)

        #expect(ProductivityRange.week.windowTitle == "Last 7 days")
        #expect(ProductivityChartFormatting.rangeDatesText(for: week, range: .week, calendar: calendar) == "3–9 Nov")
        #expect(ProductivityChartFormatting.rangeDatesText(for: splitWeek, range: .week, calendar: calendar) == "28 Oct – 3 Nov")
        #expect(ProductivityChartFormatting.rangeDatesText(for: month, range: .month, calendar: calendar) == "11 Oct – 9 Nov")
        #expect(ProductivityChartFormatting.rangeDatesText(for: year, range: .year, calendar: calendar) == "Dec 2025 – Nov 2026")
        #expect(ProductivityChartFormatting.rangeDatesText(for: [], range: .week, calendar: calendar) == "")

        // When the whole line doesn't fit beside the title, the years of a rolling year go first.
        #expect(ProductivityChartFormatting.rangeCaptionLines(for: year, range: .year, calendar: calendar) == [
            "Last 12 months • Dec 2025 – Nov 2026",
            "Last 12 months • Dec – Nov",
            "Dec 2025 – Nov 2026",
            "Dec – Nov"
        ])
        #expect(ProductivityChartFormatting.rangeCaptionLines(for: week, range: .week, calendar: calendar) == [
            "Last 7 days • 3–9 Nov",
            "3–9 Nov"
        ])
    }

    @Test func productivitySelectionNamesTheTappedDayOrMonth() async throws {
        let calendar = Calendar(identifier: .gregorian)
        let friday = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 6)))
        let october = try #require(calendar.date(from: DateComponents(year: 2026, month: 10, day: 1)))
        let november = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 1)))
        let ninthNoon = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 9, hour: 12)))
        let firstMorning = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 1, hour: 9)))

        let day = try #require(makeChartBuckets(from: friday, count: 1, component: .day, range: .week, calendar: calendar).first)
        let months = makeChartBuckets(from: october, count: 2, component: .month, range: .year, calendar: calendar)
        let pastMonth = try #require(months.first)
        let currentMonth = try #require(months.last)

        #expect(currentMonth.startDate == november)
        #expect(ProductivityChartFormatting.selectionText(for: day, range: .week, now: ninthNoon, calendar: calendar) == "Fri 6 Nov")
        #expect(ProductivityChartFormatting.selectionText(for: day, range: .month, now: ninthNoon, calendar: calendar) == "Fri 6 Nov")
        #expect(ProductivityChartFormatting.selectionText(for: pastMonth, range: .year, now: ninthNoon, calendar: calendar) == "Oct 2026")
        #expect(ProductivityChartFormatting.selectionText(for: currentMonth, range: .year, now: ninthNoon, calendar: calendar) == "1–9 Nov")
        #expect(ProductivityChartFormatting.selectionText(for: currentMonth, range: .year, now: firstMorning, calendar: calendar) == "1 Nov")
        #expect(ProductivityChartFormatting.selectionAccessibilityText(for: day, range: .week, now: ninthNoon) == "Friday 6 November")
        #expect(ProductivityChartFormatting.selectionAccessibilityText(for: currentMonth, range: .year, now: ninthNoon) == "November 2026 so far")
    }

    @Test func productivityTapFindsTheSlotUnderTheFinger() async throws {
        #expect(ProductivityChartDisplay.slotIndex(atX: 0, plotWidth: 280, slotCount: 7) == 0)
        #expect(ProductivityChartDisplay.slotIndex(atX: 39.9, plotWidth: 280, slotCount: 7) == 0)
        #expect(ProductivityChartDisplay.slotIndex(atX: 40, plotWidth: 280, slotCount: 7) == 1)
        #expect(ProductivityChartDisplay.slotIndex(atX: 279.9, plotWidth: 280, slotCount: 7) == 6)
        #expect(ProductivityChartDisplay.slotIndex(atX: 280, plotWidth: 280, slotCount: 7) == nil)
        #expect(ProductivityChartDisplay.slotIndex(atX: -1, plotWidth: 280, slotCount: 7) == nil)
        #expect(ProductivityChartDisplay.slotIndex(atX: 140, plotWidth: 280, slotCount: 0) == nil)
        #expect(ProductivityChartDisplay.slotIndex(atX: 141, plotWidth: 285, slotCount: 30) == 14)
    }

    @Test func productivityXAxisLabelsAreStableAcrossRangesAndBoundaries() async throws {
        let calendar = Calendar(identifier: .gregorian)
        let monday = try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: 16)))
        let monthBoundary = try #require(calendar.date(from: DateComponents(year: 2026, month: 2, day: 27)))
        let december = try #require(calendar.date(from: DateComponents(year: 2025, month: 12, day: 1)))
        let january = try #require(calendar.date(from: DateComponents(year: 2026, month: 1, day: 1)))

        #expect(ProductivityChartFormatting.xAxisLabel(for: monday, range: .week) == "Mon")
        #expect(ProductivityChartFormatting.xAxisLabel(for: monthBoundary, range: .month) == "27 Feb")
        #expect(ProductivityChartFormatting.xAxisLabel(for: december, range: .year) == "D")
        #expect(ProductivityChartFormatting.xAxisLabel(for: january, range: .year) == "J")
    }

    @Test func intermediateNotificationsUseNextPhaseSound() async throws {
        let (defaults, suiteName) = makeDefaults()
        defer { clear(defaults, suiteName: suiteName) }

        var settings = PomodoroSettings.default
        settings.focusMinutes = 25
        settings.shortBreakMinutes = 5
        settings.longBreakMinutes = 15
        settings.targetRounds = 2
        settings.soundEnabled = true

        let start = Date(timeIntervalSince1970: 50_000)
        let store = makeStoreWithRunningSession(settings: settings, start: start, defaults: defaults)
        let plans = store.notificationPlans(now: start)

        #expect(plans.count == 4)
        #expect(plans.first?.soundResource == ReminderSoundResource(style: .marimba, cue: .next))
        #expect(plans.first?.soundName == "marimba-next.caf")
        #expect(plans.dropLast().allSatisfy { $0.soundResource == ReminderSoundResource(style: .marimba, cue: .next) })
    }

    @Test func finalNotificationUsesSessionCompleteSound() async throws {
        let (defaults, suiteName) = makeDefaults()
        defer { clear(defaults, suiteName: suiteName) }

        var settings = PomodoroSettings.default
        settings.focusMinutes = 25
        settings.longBreakMinutes = 15
        settings.targetRounds = 1
        settings.soundEnabled = true

        let start = Date(timeIntervalSince1970: 60_000)
        let store = makeStoreWithRunningSession(settings: settings, start: start, defaults: defaults)
        let plans = store.notificationPlans(now: start)

        #expect(plans.count == 2)
        #expect(plans.last?.soundResource == ReminderSoundResource(style: .marimba, cue: .complete))
        #expect(plans.last?.soundName == "marimba-complete.caf")
    }

    @Test func notificationsOmitSoundWhenSoundIsDisabled() async throws {
        let (defaults, suiteName) = makeDefaults()
        defer { clear(defaults, suiteName: suiteName) }

        var settings = PomodoroSettings.default
        settings.targetRounds = 1
        settings.soundEnabled = false

        let start = Date(timeIntervalSince1970: 70_000)
        let store = makeStoreWithRunningSession(settings: settings, start: start, defaults: defaults)
        let plans = store.notificationPlans(now: start)

        #expect(plans.isEmpty == false)
        #expect(plans.allSatisfy { $0.soundResource == nil })
        #expect(plans.allSatisfy { $0.soundName == nil })
    }

    @Test func boundaryNotificationsSayWhatEndedAndWhatStartsNow() async throws {
        let (defaults, suiteName) = makeDefaults()
        defer { clear(defaults, suiteName: suiteName) }

        var settings = PomodoroSettings.default
        settings.focusMinutes = 25
        settings.shortBreakMinutes = 5
        settings.longBreakMinutes = 15
        settings.targetRounds = 2

        let start = Date(timeIntervalSince1970: 80_000)
        let store = makeStoreWithRunningSession(settings: settings, start: start, defaults: defaults)
        let plans = store.notificationPlans(now: start)

        #expect(plans.map(\.title) == ["Focus complete", "Break over", "Focus complete", "Session complete"])
        #expect(plans.map(\.body) == [
            "Short break, 5 min.",
            "Focus round 2 of 2, 25 min.",
            "That was the last round. Long break, 15 min.",
            "50m focused · 2 of 2 focus blocks"
        ])
        let minutesUntilEachBoundary: [TimeInterval] = [25, 30, 55, 70]
        #expect(plans.map(\.timeInterval) == minutesUntilEachBoundary.map { $0 * 60 })
    }

    @Test func oneRoundNotificationsLeaveOutTheLastRoundNote() async throws {
        let (defaults, suiteName) = makeDefaults()
        defer { clear(defaults, suiteName: suiteName) }

        var settings = PomodoroSettings.default
        settings.targetRounds = 1

        let start = Date(timeIntervalSince1970: 85_000)
        let store = makeStoreWithRunningSession(settings: settings, start: start, defaults: defaults)
        let plans = store.notificationPlans(now: start)

        #expect(plans.map(\.title) == ["Focus complete", "Session complete"])
        #expect(plans.map(\.body) == ["Long break, 15 min.", "25m focused · 1 of 1 focus block"])
    }

    @Test func sessionCompleteNotificationCountsOnlyFullFocusBlocks() async throws {
        let (defaults, suiteName) = makeDefaults()
        defer { clear(defaults, suiteName: suiteName) }

        var settings = PomodoroSettings.default
        settings.targetRounds = 2

        let start = Date(timeIntervalSince1970: 90_000)
        let store = makeStoreWithRunningSession(settings: settings, start: start, defaults: defaults)
        var session = try #require(store.activeSession)
        let skipTime = start.addingTimeInterval(5 * 60)
        _ = PomodoroEngine.skip(session: &session, now: skipTime)
        store.activeSession = session

        let plans = store.notificationPlans(now: skipTime)

        // Five skipped minutes stay in the focus total, but that block isn't completed.
        #expect(plans.map(\.title) == ["Break over", "Focus complete", "Session complete"])
        #expect(plans.last?.body == "30m focused · 1 of 2 focus blocks")
    }

    @Test func remindersAreTimeSensitiveAndReplaceEveryPendingOne() async throws {
        let (defaults, suiteName) = makeDefaults()
        defer { clear(defaults, suiteName: suiteName) }

        var settings = PomodoroSettings.default
        settings.targetRounds = 1

        let scheduler = RecordingNotificationScheduler()
        let store = makeStoreWithRunningSession(
            settings: settings,
            start: Date(),
            defaults: defaults,
            notificationScheduler: scheduler
        )

        store.syncNotifications()

        #expect(scheduler.pendingRequests.map(\.content.title) == ["Focus complete", "Session complete"])
        #expect(scheduler.pendingRequests.allSatisfy { $0.content.interruptionLevel == .timeSensitive })
        #expect(scheduler.pendingRequests.allSatisfy { $0.content.sound != nil })
        let trigger = try #require(scheduler.pendingRequests.first?.trigger as? UNTimeIntervalNotificationTrigger)
        #expect(abs(trigger.timeInterval - 25 * 60) < 2)

        store.togglePrimaryAction()

        #expect(store.activeSession?.runState == .paused)
        #expect(scheduler.pendingRequests.isEmpty)
    }

    @Test func openingTheAppClearsDeliveredReminders() async throws {
        let (defaults, suiteName) = makeDefaults()
        defer { clear(defaults, suiteName: suiteName) }

        let scheduler = RecordingNotificationScheduler()
        let store = PomodoroStore(
            defaults: defaults,
            feedbackPlayer: RecordingReminderFeedbackPlayer(),
            notificationScheduler: scheduler
        )

        #expect(scheduler.attachCount == 1)
        #expect(scheduler.deliveredRemovalCount == 1)

        store.handleScenePhaseChange(.background)
        #expect(scheduler.deliveredRemovalCount == 1)

        store.handleScenePhaseChange(.active)
        #expect(scheduler.deliveredRemovalCount == 2)
    }

    @Test func remindersShowInTheAppOnlyWhileItIsNotActive() async throws {
        let (defaults, suiteName) = makeDefaults()
        defer { clear(defaults, suiteName: suiteName) }

        let store = PomodoroStore(
            defaults: defaults,
            feedbackPlayer: RecordingReminderFeedbackPlayer(),
            notificationScheduler: RecordingNotificationScheduler()
        )

        store.handleScenePhaseChange(.active)
        #expect(store.notificationPresentationOptions == [])

        store.handleScenePhaseChange(.inactive)
        #expect(store.notificationPresentationOptions == [.banner, .list, .sound])
    }

    @Test func openingAReminderShowsFocus() async throws {
        let (defaults, suiteName) = makeDefaults()
        defer { clear(defaults, suiteName: suiteName) }

        let store = PomodoroStore(
            defaults: defaults,
            feedbackPlayer: RecordingReminderFeedbackPlayer(),
            notificationScheduler: RecordingNotificationScheduler()
        )
        store.selectedTab = .settings

        store.showFocusForOpenedNotification()

        #expect(store.selectedTab == .focus)
    }

    @Test func foregroundBoundaryFeedbackUsesForwardWhooshOnly() async throws {
        let actions = ReminderFeedbackPlan.actions(
            for: [
                .phaseCompleted(.focus, 1),
                .phaseStarted(.shortBreak, 1)
            ],
            isForeground: true,
            settings: PomodoroSettings(soundStyle: .classic)
        )

        #expect(actions == [
            .sound(ReminderSoundResource(style: .classic, cue: .next)),
            .haptic(.softImpact)
        ])
    }

    @Test func foregroundSessionCompleteFeedbackUsesOnlyThudAndSuccessHaptic() async throws {
        let actions = ReminderFeedbackPlan.actions(
            for: [
                .phaseCompleted(.longBreak, 1),
                .sessionCompleted
            ],
            isForeground: true,
            settings: PomodoroSettings(soundStyle: .classic)
        )

        #expect(actions == [
            .sound(ReminderSoundResource(style: .classic, cue: .complete)),
            .haptic(.success)
        ])
    }

    @Test func foregroundSkipBoundaryFeedbackUsesForwardWhooshOnly() async throws {
        let actions = ReminderFeedbackPlan.actions(
            for: [
                .phaseSkipped(.focus, 1),
                .phaseStarted(.shortBreak, 1)
            ],
            isForeground: true,
            settings: PomodoroSettings(soundStyle: .classic)
        )

        #expect(actions == [
            .sound(ReminderSoundResource(style: .classic, cue: .next)),
            .haptic(.softImpact)
        ])
    }

    @Test func foregroundSkipSessionCompleteFeedbackUsesOnlyThudAndSuccessHaptic() async throws {
        let actions = ReminderFeedbackPlan.actions(
            for: [
                .phaseSkipped(.longBreak, 1),
                .sessionCompleted
            ],
            isForeground: true,
            settings: PomodoroSettings(soundStyle: .classic)
        )

        #expect(actions == [
            .sound(ReminderSoundResource(style: .classic, cue: .complete)),
            .haptic(.success)
        ])
    }

    @Test func foregroundPausedSkipFeedbackUsesForwardWhooshOnly() async throws {
        let actions = ReminderFeedbackPlan.actions(
            for: [
                .phaseSkipped(.focus, 1)
            ],
            isForeground: true,
            settings: PomodoroSettings(soundStyle: .classic)
        )

        #expect(actions == [
            .sound(ReminderSoundResource(style: .classic, cue: .next)),
            .haptic(.softImpact)
        ])
    }

    @Test func foregroundBackFeedbackUsesPopAndRigidImpact() async throws {
        let actions = ReminderFeedbackPlan.actions(
            for: [
                .phaseRewound(.focus, 1),
                .phaseStarted(.focus, 1)
            ],
            isForeground: true,
            settings: PomodoroSettings(soundStyle: .classic)
        )

        #expect(actions == [
            .sound(ReminderSoundResource(style: .classic, cue: .back)),
            .haptic(.rigidImpact)
        ])
    }

    @Test func foregroundResetFeedbackUsesResetSoundAndSoftImpact() async throws {
        let actions = ReminderFeedbackPlan.actions(
            for: [
                .phaseReset(.focus, 1),
                .phaseStarted(.focus, 1)
            ],
            isForeground: true,
            settings: PomodoroSettings(soundStyle: .classic)
        )

        #expect(actions == [
            .sound(ReminderSoundResource(style: .classic, cue: .reset)),
            .haptic(.softImpact)
        ])
    }

    @Test func manualStartFeedbackRemainsSilent() async throws {
        let actions = ReminderFeedbackPlan.actions(
            for: [
                .phaseStarted(.focus, 1)
            ],
            isForeground: true,
            settings: PomodoroSettings(soundStyle: .classic)
        )

        #expect(actions.isEmpty)
    }

    @Test func skipCurrentStepPlaysNextPhaseFeedback() async throws {
        let (defaults, suiteName) = makeDefaults()
        defer { clear(defaults, suiteName: suiteName) }

        var settings = PomodoroSettings.default
        settings.targetRounds = 2

        let player = RecordingReminderFeedbackPlayer()
        let store = makeStoreWithRunningSession(
            settings: settings,
            start: Date(),
            defaults: defaults,
            feedbackPlayer: player
        )

        store.skipCurrentStep()

        #expect(player.playedActionBatches == [[
            .sound(ReminderSoundResource(style: .marimba, cue: .next)),
            .haptic(.softImpact)
        ]])
    }

    @Test func skipFinalStepPlaysSessionCompleteFeedback() async throws {
        let (defaults, suiteName) = makeDefaults()
        defer { clear(defaults, suiteName: suiteName) }

        var settings = PomodoroSettings.default
        settings.targetRounds = 1

        let start = Date(timeIntervalSince1970: 80_000)
        var session = SessionSnapshot.makeNew(settings: settings, now: start)
        _ = PomodoroEngine.startOrResume(session: &session, now: start)
        _ = PomodoroEngine.reconcile(session: &session, now: start.addingTimeInterval(settings.focusDuration))

        let player = RecordingReminderFeedbackPlayer()
        let store = PomodoroStore(defaults: defaults, feedbackPlayer: player)
        store.settings = settings
        store.activeSession = session

        store.skipCurrentStep()

        #expect(store.activeSession?.runState == .completed)
        #expect(player.playedActionBatches == [[
            .sound(ReminderSoundResource(style: .marimba, cue: .complete)),
            .haptic(.success)
        ]])
    }

    @Test func goBackOneStepPlaysBackFeedback() async throws {
        let (defaults, suiteName) = makeDefaults()
        defer { clear(defaults, suiteName: suiteName) }

        var settings = PomodoroSettings.default
        settings.targetRounds = 2

        let start = Date(timeIntervalSince1970: 90_000)
        var session = SessionSnapshot.makeNew(settings: settings, now: start)
        _ = PomodoroEngine.startOrResume(session: &session, now: start)
        _ = PomodoroEngine.reconcile(session: &session, now: start.addingTimeInterval(settings.focusDuration))

        let player = RecordingReminderFeedbackPlayer()
        let store = PomodoroStore(defaults: defaults, feedbackPlayer: player)
        store.settings = settings
        store.activeSession = session

        store.goBackOneStep()

        #expect(player.playedActionBatches == [[
            .sound(ReminderSoundResource(style: .marimba, cue: .back)),
            .haptic(.rigidImpact)
        ]])
    }

    @Test func resetCurrentStepPlaysResetFeedback() async throws {
        let (defaults, suiteName) = makeDefaults()
        defer { clear(defaults, suiteName: suiteName) }

        var settings = PomodoroSettings.default
        settings.targetRounds = 1

        let player = RecordingReminderFeedbackPlayer()
        let store = makeStoreWithRunningSession(
            settings: settings,
            start: Date(),
            defaults: defaults,
            feedbackPlayer: player
        )

        store.resetCurrentStep()

        #expect(player.playedActionBatches == [[
            .sound(ReminderSoundResource(style: .marimba, cue: .reset)),
            .haptic(.softImpact)
        ]])
    }

    @Test func backgroundReconcileDoesNotReplayMissedForegroundFeedback() async throws {
        let (defaults, suiteName) = makeDefaults()
        defer { clear(defaults, suiteName: suiteName) }

        var settings = PomodoroSettings.default
        settings.focusMinutes = 15
        settings.longBreakMinutes = 15
        settings.targetRounds = 1

        let player = RecordingReminderFeedbackPlayer()
        let now = Date()
        let start = now.addingTimeInterval(-(settings.focusDuration + settings.longBreakDuration + 60))
        let store = makeStoreWithRunningSession(
            settings: settings,
            start: start,
            defaults: defaults,
            feedbackPlayer: player
        )

        store.currentScenePhase = .background
        store.handleScenePhaseChange(.active)

        #expect(store.activeSession?.runState == .completed)
        #expect(store.completedSessions.count == 1)
        #expect(player.playedActionBatches.isEmpty)
    }

    @Test func soundStylePreviewsAndChangesRunningRemindersWithoutChangingTheTimer() throws {
        let (defaults, suiteName) = makeDefaults()
        defer { clear(defaults, suiteName: suiteName) }

        let player = RecordingReminderFeedbackPlayer()
        let scheduler = RecordingNotificationScheduler()
        let store = makeStoreWithRunningSession(
            settings: .default, start: .now, defaults: defaults,
            feedbackPlayer: player, notificationScheduler: scheduler
        )
        let end = store.activeSession?.targetEndDate
        store.selectSoundStyle(.harp)
        store.selectSoundStyle(.harp)

        let next = ReminderSoundResource(style: .harp, cue: .next)
        #expect(player.playedActionBatches == [[.sound(next)], [.sound(next)]])
        #expect(store.activeSession?.targetEndDate == end)
        let plans = store.notificationPlans()
        #expect(scheduler.pendingRequests.count == plans.count)
        #expect(plans.first?.soundName == "harp-next.caf")
        #expect(plans.last?.soundName == "harp-complete.caf")
        let data = try #require(defaults.data(forKey: PomodoroStore.StorageKey.settings))
        #expect(try JSONDecoder().decode(PomodoroSettings.self, from: data).soundStyle == .harp)

        store.skipCurrentStep()
        #expect(player.playedActionBatches.last == [.sound(next), .haptic(.softImpact)])
        store.setSoundEnabled(false)
        store.selectSoundStyle(.piano)
        #expect(player.playedActionBatches.count == 3)
        #expect(store.settings.soundStyle == .harp)
        #expect(scheduler.pendingRequests.allSatisfy { $0.content.sound == nil })
    }

    @Test func bundledReminderSoundResourcesExist() throws {
        for style in ReminderSoundStyle.allCases {
            for cue in ReminderSoundResource.Cue.allCases {
                let resource = ReminderSoundResource(style: style, cue: cue)
                let url = try #require(resource.bundleURL)
                #expect(url.lastPathComponent == resource.notificationSoundName)
                let file = try AVAudioFile(forReading: url)
                let duration = Double(file.length) / file.processingFormat.sampleRate
                #expect(duration > 0 && duration < 30)
            }
        }
    }

    private func makeDefaults() -> (UserDefaults, String) {
        let suiteName = "VibePomodoroTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        return (defaults, suiteName)
    }

    private func clear(_ defaults: UserDefaults, suiteName: String) {
        defaults.removePersistentDomain(forName: suiteName)
    }

    private func saveValue<T: Encodable>(_ value: T?, for key: String, defaults: UserDefaults) {
        guard let value else {
            defaults.removeObject(forKey: key)
            return
        }

        let encoder = JSONEncoder()
        defaults.set(try? encoder.encode(value), forKey: key)
    }

    private func makeCompletedSession(
        settings: PomodoroSettings,
        createdAt: Date,
        completedAt: Date,
        segments: [ActivitySegment]
    ) -> CompletedSession {
        CompletedSession(
            id: UUID(),
            createdAt: createdAt,
            completedAt: completedAt,
            settingsSnapshot: settings,
            segments: segments
        )
    }

    private func makeSegment(
        phase: SessionPhase,
        roundNumber: Int,
        startDate: Date,
        endDate: Date
    ) -> ActivitySegment {
        ActivitySegment(
            id: UUID(),
            stepID: UUID(),
            phase: phase,
            roundNumber: roundNumber,
            startDate: startDate,
            endDate: endDate
        )
    }

    private func makeChartBuckets(
        from start: Date,
        count: Int,
        component: Calendar.Component,
        range: ProductivityRange,
        calendar: Calendar
    ) -> [ProductivityDisplayBucket] {
        let points = (0..<count).map { offset in
            ProductivityChartPoint(
                startDate: calendar.date(byAdding: component, value: offset, to: start)!,
                label: "",
                focusTime: 0,
                breakTime: 0,
                completedFocusCount: 0
            )
        }
        return ProductivityChartDisplay.displayBuckets(from: points, range: range)
    }

    private func makeStartedSession(at start: Date) -> CompletedSession {
        makeCompletedSession(
            settings: .default,
            createdAt: start,
            completedAt: start.addingTimeInterval(25 * 60),
            segments: [
                makeSegment(phase: .focus, roundNumber: 1, startDate: start, endDate: start.addingTimeInterval(25 * 60))
            ]
        )
    }

    private func makeDisplayBucket(
        focusTime: TimeInterval = 0,
        breakTime: TimeInterval = 0,
        completedFocusCount: Int = 0
    ) -> ProductivityDisplayBucket {
        let start = Date(timeIntervalSince1970: 123_456)
        return ProductivityDisplayBucket(
            slotIndex: 0,
            startDate: start,
            endDate: start.addingTimeInterval(86_400),
            xDate: start.addingTimeInterval(43_200),
            labelDate: start,
            focusTime: focusTime,
            breakTime: breakTime,
            completedFocusCount: completedFocusCount
        )
    }

    private func makeStoreWithRunningSession(
        settings: PomodoroSettings,
        start: Date,
        defaults: UserDefaults,
        feedbackPlayer: ReminderFeedbackPlaying? = nil,
        notificationScheduler: ReminderNotificationScheduling? = nil
    ) -> PomodoroStore {
        let store = PomodoroStore(
            defaults: defaults,
            feedbackPlayer: feedbackPlayer ?? RecordingReminderFeedbackPlayer(),
            // Recording keeps test sessions from scheduling real reminders on the simulator.
            notificationScheduler: notificationScheduler ?? RecordingNotificationScheduler()
        )
        store.settings = settings

        var session = SessionSnapshot.makeNew(settings: settings, now: start)
        _ = PomodoroEngine.startOrResume(session: &session, now: start)
        store.activeSession = session

        return store
    }

    private final class RecordingReminderFeedbackPlayer: ReminderFeedbackPlaying {
        var playedActionBatches: [[ReminderFeedbackAction]] = []

        func play(_ actions: [ReminderFeedbackAction]) {
            playedActionBatches.append(actions)
        }
    }

    private final class RecordingNotificationScheduler: ReminderNotificationScheduling {
        private(set) var attachCount = 0
        private(set) var pendingRequests: [UNNotificationRequest] = []
        private(set) var deliveredRemovalCount = 0

        func attach(to store: PomodoroStore) {
            attachCount += 1
        }

        func replacePendingRequests(with requests: [UNNotificationRequest]) {
            pendingRequests = requests
        }

        func removeDeliveredNotifications() {
            deliveredRemovalCount += 1
        }
    }

}
