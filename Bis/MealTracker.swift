import Foundation
import Observation

/// How Bis feels, based on how many meals you logged today.
enum Mood: Equatable {
    /// No meals yet today.
    case hungry
    /// Some meals, but not all of them.
    case happy
    /// Every meal for the day is done.
    case full

    init(meals: Int, goal: Int) {
        if meals <= 0 {
            self = .hungry
        } else if meals >= goal {
            self = .full
        } else {
            self = .happy
        }
    }
}

/// Counts today's meals and keeps them on the device.
///
/// The count belongs to one local calendar day: once the clock passes local
/// midnight the next read starts again from zero. The clock, calendar and
/// storage are injected so tests can move time forward.
@Observable
final class MealTracker {
    /// Default number of meals in a day.
    static let defaultGoal = 3

    /// How many meals make a full day.
    let goal: Int

    /// Meals logged today. Read after `refresh()` to see a midnight reset.
    private(set) var mealsToday: Int

    /// When each of today's meals was logged, oldest first.
    private(set) var mealTimesToday: [Date]

    var mood: Mood { Mood(meals: mealsToday, goal: goal) }

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let calendar: Calendar
    @ObservationIgnored private let now: () -> Date

    private enum Key {
        static let count = "meals.count"
        static let day = "meals.day"
        static let times = "meals.times"
    }

    init(
        goal: Int = MealTracker.defaultGoal,
        defaults: UserDefaults = .standard,
        calendar: Calendar = .autoupdatingCurrent,
        now: @escaping () -> Date = Date.init
    ) {
        self.goal = max(1, goal)
        self.defaults = defaults
        self.calendar = calendar
        self.now = now
        self.mealsToday = 0
        self.mealTimesToday = []
        refresh()
    }

    /// Logs one meal for today.
    func logMeal() {
        refresh()
        mealsToday += 1
        mealTimesToday.append(now())
        save()
    }

    /// Starts a new day at zero if local midnight has passed since the last meal.
    func refresh() {
        let today = dayKey(for: now())
        if defaults.string(forKey: Key.day) == today {
            mealsToday = defaults.integer(forKey: Key.count)
            let stamps = defaults.array(forKey: Key.times) as? [Double] ?? []
            mealTimesToday = stamps.map(Date.init(timeIntervalSince1970:))
        } else {
            mealsToday = 0
            mealTimesToday = []
        }
    }

    private func save() {
        defaults.set(mealsToday, forKey: Key.count)
        defaults.set(mealTimesToday.map(\.timeIntervalSince1970), forKey: Key.times)
        defaults.set(dayKey(for: now()), forKey: Key.day)
    }

    /// The local calendar day, such as "2026-12-12".
    private func dayKey(for date: Date) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }
}
