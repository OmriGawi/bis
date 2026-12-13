import Foundation
import Observation

/// A time of day for a meal reminder, such as 13:00.
struct ReminderTime: Hashable, Comparable, Sendable {
    /// Hour of the day, 0...23.
    let hour: Int
    /// Minute of the hour, 0...59.
    let minute: Int

    init(hour: Int, minute: Int = 0) {
        self.hour = min(max(hour, 0), 23)
        self.minute = min(max(minute, 0), 59)
    }

    /// Minutes since local midnight, as stored on the device.
    var minutesSinceMidnight: Int { hour * 60 + minute }

    init(minutesSinceMidnight minutes: Int) {
        self.init(hour: minutes / 60, minute: minutes % 60)
    }

    static func < (lhs: ReminderTime, rhs: ReminderTime) -> Bool {
        lhs.minutesSinceMidnight < rhs.minutesSinceMidnight
    }
}

/// The choices made in onboarding, kept on the device.
///
/// The home screen reads `mealsPerDay` as its daily goal. Reminders
/// read `reminderTimes`: one time of day per meal, sorted earliest first.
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

    /// How many meals make a full day: 2, 3 or 4. Picking a new count resets
    /// `reminderTimes` to that count's suggested times.
    var mealsPerDay: Int {
        get { storedMealsPerDay }
        set {
            storedMealsPerDay = Self.clamp(newValue)
            defaults.set(storedMealsPerDay, forKey: Key.mealsPerDay)
            if reminderTimes.count != storedMealsPerDay {
                reminderTimes = Self.suggestedReminderTimes(for: storedMealsPerDay)
            }
        }
    }

    /// When to remind you to eat: one time per meal, earliest first.
    var reminderTimes: [ReminderTime] {
        get { storedReminderTimes }
        set {
            storedReminderTimes = newValue.sorted()
            defaults.set(storedReminderTimes.map(\.minutesSinceMidnight), forKey: Key.reminderTimes)
        }
    }

    private var storedMealsPerDay: Int
    private var storedReminderTimes: [ReminderTime]

    @ObservationIgnored private let defaults: UserDefaults

    private enum Key {
        static let onboardingDone = "settings.onboardingDone"
        static let mealsPerDay = "settings.mealsPerDay"
        static let reminderTimes = "settings.reminderTimes"
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        hasFinishedOnboarding = defaults.bool(forKey: Key.onboardingDone)

        let storedMeals = defaults.object(forKey: Key.mealsPerDay) as? Int
        let meals = Self.clamp(storedMeals ?? Self.defaultMealsPerDay)
        storedMealsPerDay = meals

        let storedTimes = (defaults.array(forKey: Key.reminderTimes) as? [Int])?
            .map(ReminderTime.init(minutesSinceMidnight:))
            .sorted()
        if let storedTimes, storedTimes.count == meals {
            storedReminderTimes = storedTimes
        } else {
            storedReminderTimes = Self.suggestedReminderTimes(for: meals)
        }
    }

    /// Saves the onboarding choices and marks onboarding as done for good.
    /// Times that do not match the meal count fall back to the suggested times.
    func completeOnboarding(mealsPerDay meals: Int, reminderTimes times: [ReminderTime]) {
        mealsPerDay = meals
        if times.count == mealsPerDay { reminderTimes = times }
        hasFinishedOnboarding = true
    }

    /// Copies the picked times into the meal reminders, which ring for breakfast,
    /// lunch and dinner: the earliest time becomes breakfast and the latest dinner.
    /// Lunch takes the second time when 3 or 4 meals are picked; with 2 meals
    /// lunch keeps its own time.
    func applyReminderTimes(to reminders: ReminderSettings) {
        guard let first = reminderTimes.first, let last = reminderTimes.last else { return }
        reminders.setTime(MealTime(hour: first.hour, minute: first.minute), for: .breakfast)
        if reminderTimes.count >= 3 {
            let lunch = reminderTimes[1]
            reminders.setTime(MealTime(hour: lunch.hour, minute: lunch.minute), for: .lunch)
        }
        reminders.setTime(MealTime(hour: last.hour, minute: last.minute), for: .dinner)
    }

    /// The home screen's meal tracker, aiming for `mealsPerDay` meals.
    func makeMealTracker() -> MealTracker {
        MealTracker(goal: mealsPerDay, defaults: defaults)
    }

    /// Suggested reminder times for a number of meals a day.
    static func suggestedReminderTimes(for meals: Int) -> [ReminderTime] {
        switch clamp(meals) {
        case 2: [ReminderTime(hour: 10), ReminderTime(hour: 18, minute: 30)]
        case 4: [ReminderTime(hour: 8), ReminderTime(hour: 12), ReminderTime(hour: 16), ReminderTime(hour: 19, minute: 30)]
        default: [ReminderTime(hour: 8, minute: 30), ReminderTime(hour: 13), ReminderTime(hour: 19)]
        }
    }

    private static func clamp(_ meals: Int) -> Int {
        min(max(meals, mealsPerDayOptions.first!), mealsPerDayOptions.last!)
    }
}
