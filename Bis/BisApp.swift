import SwiftUI

@main
struct BisApp: App {
    @State private var settings = BisSettings()

    var body: some Scene {
        WindowGroup {
            RootView(settings: settings)
        }
    }
}

/// Shows onboarding on first launch, then the home screen from then on.
struct RootView: View {
    let settings: BisSettings

    var body: some View {
        if settings.hasFinishedOnboarding {
            HomeView(tracker: MealTracker(goal: settings.mealsPerDay))
                // A new meal count builds a new tracker with the new goal.
                .id(settings.mealsPerDay)
                .transition(.opacity)
        } else {
            OnboardingView(settings: settings)
                .transition(.opacity)
        }
    }
}
