import Foundation
import Observation
import WidgetKit

/// The choices made in onboarding, kept on the device.
///
/// They live in the App Group's shared storage, next to the meals, so the
/// widgets read the same daily goal as the app.
///
/// The home screen reads `mealsPerDay` as its daily goal. The reminder times
/// picked in onboarding go straight into `ReminderSettings`.
@Observable
final class BisSettings {
    /// The meal counts you can pick.
    static let mealsPerDayOptions = [2, 3, 4]

    /// Meals a day before anything is picked.
    static let defaultMealsPerDay = MealTracker.defaultGoal

    /// Whether the first-launch flow is finished or skipped. Once true, it never shows again.
    var hasFinishedOnboarding: Bool {
        didSet { defaults.set(hasFinishedOnboarding, forKey: Key.onboardingDone) }
    }

    /// How many meals make a full day: 2, 3 or 4.
    var mealsPerDay: Int {
        get { storedMealsPerDay }
        set {
            storedMealsPerDay = Self.clamp(newValue)
            defaults.set(storedMealsPerDay, forKey: Key.mealsPerDay)
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    private var storedMealsPerDay: Int

    @ObservationIgnored private let defaults: UserDefaults

    private enum Key {
        static let onboardingDone = "settings.onboardingDone"
        static let mealsPerDay = "settings.mealsPerDay"
    }

    init(defaults: UserDefaults = .bisShared) {
        self.defaults = defaults
        hasFinishedOnboarding = defaults.bool(forKey: Key.onboardingDone)

        let storedMeals = defaults.object(forKey: Key.mealsPerDay) as? Int
        storedMealsPerDay = Self.clamp(storedMeals ?? Self.defaultMealsPerDay)
    }

    /// Skip: saves the meal count and marks onboarding as done for good.
    /// The meal reminders stay as they are.
    func completeOnboarding(mealsPerDay meals: Int) {
        mealsPerDay = meals
        hasFinishedOnboarding = true
    }

    /// Finish: saves the meal count, turns meal reminders on, with a reminder for
    /// each of `remindedMeals(for:)` and none for the rest, then marks onboarding as done.
    /// The picked times go to those meals earliest first, so breakfast always
    /// rings before lunch and lunch before dinner.
    func completeOnboarding(mealsPerDay meals: Int, reminderTimes times: [Meal: MealTime], reminders: ReminderSettings) {
        mealsPerDay = meals
        reminders.isEnabled = true
        let reminded = Self.remindedMeals(for: mealsPerDay)
        let sorted = reminded
            .map { times[$0] ?? reminders.time(for: $0) }
            .sorted { $0.minutesSinceMidnight < $1.minutesSinceMidnight }
        for meal in Meal.allCases {
            reminders.setOn(reminded.contains(meal), for: meal)
        }
        for (meal, time) in zip(reminded, sorted) {
            reminders.setTime(time, for: meal)
        }
        hasFinishedOnboarding = true
    }

    /// The meals Bis reminds you about: breakfast and dinner for 2 meals a day,
    /// and the 3 main meals for 3 or 4.
    static func remindedMeals(for meals: Int) -> [Meal] {
        clamp(meals) == 2 ? [.breakfast, .dinner] : Meal.allCases
    }

    /// The home screen's meal tracker, aiming for `mealsPerDay` meals.
    func makeMealTracker() -> MealTracker {
        MealTracker(goal: mealsPerDay, defaults: defaults)
    }

    private static func clamp(_ meals: Int) -> Int {
        min(max(meals, mealsPerDayOptions.first!), mealsPerDayOptions.last!)
    }
}
