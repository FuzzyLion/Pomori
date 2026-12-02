//
//  VibePomodoroApp.swift
//  VibePomodoro
//
//  Created by Qi Wu on 15.03.26.
//

import AppIntents
import SwiftUI
import WidgetKit

@main
struct VibePomodoroApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var store: PomodoroStore

    init() {
        let store = PomodoroStore(defaults: PomodoroStore.runtimeDefaults())
        _store = StateObject(wrappedValue: store)
        // Live Activity controls run their intents in this process, also when iOS launches it in
        // the background for a tap. They reach the one store through this dependency.
        AppDependencyManager.shared.add(dependency: store as any PomodoroLiveActivityCommandHandling)
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .preferredColorScheme(store.settings.appearanceMode.preferredColorScheme)
                .onChange(of: scenePhase) { _, newValue in
                    store.handleScenePhaseChange(newValue)
                }
                // Tapping the Live Activity opens the app on the timer it shows.
                .onContinueUserActivity(NSUserActivityTypeLiveActivity) { _ in
                    store.selectedTab = .focus
                }
        }
    }
}

private extension PomodoroAppearanceMode {
    var preferredColorScheme: ColorScheme? {
        switch self {
        case .system:
            return nil
        case .light:
            return .light
        case .dark:
            return .dark
        }
    }
}
