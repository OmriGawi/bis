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

/// Counts today's meals, remembers past days for the streak, and keeps it all
/// on the device.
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

    /// Meals logged on each past and current day, keyed like "2026-12-12".
    private(set) var history: [String: Int]

    /// The start of today. Like `mealsToday`, it moves on at `refresh()`.
    private(set) var today: Date

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let calendar: Calendar
    @ObservationIgnored private let now: () -> Date

    private enum Key {
        static let count = "meals.count"
        static let day = "meals.day"
        static let times = "meals.times"
        static let history = "meals.history"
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
        self.history = defaults.dictionary(forKey: Key.history) as? [String: Int] ?? [:]
        self.today = calendar.startOfDay(for: now())
        // Days logged before history existed only have the single-day count.
        if let day = defaults.string(forKey: Key.day), history[day] == nil {
            history[day] = defaults.integer(forKey: Key.count)
        }
        refresh()
    }

    /// Logs one meal for today.
    ///
    /// Returns true when this meal completes the day, so the view can celebrate.
    @discardableResult
    func logMeal() -> Bool {
        refresh()
        mealsToday += 1
        mealTimesToday.append(now())
        save()
        return mealsToday == goal
    }

    /// Starts a new day at zero if local midnight has passed since the last meal.
    func refresh() {
        let start = calendar.startOfDay(for: now())
        if today != start { today = start }
        if defaults.string(forKey: Key.day) == dayKey(for: start) {
            mealsToday = defaults.integer(forKey: Key.count)
            let stamps = defaults.array(forKey: Key.times) as? [Double] ?? []
            mealTimesToday = stamps.map(Date.init(timeIntervalSince1970:))
        } else {
            mealsToday = 0
            mealTimesToday = []
        }
    }

    private func save() {
        let key = dayKey(for: today)
        history[key] = mealsToday
        defaults.set(mealsToday, forKey: Key.count)
        defaults.set(mealTimesToday.map(\.timeIntervalSince1970), forKey: Key.times)
        defaults.set(key, forKey: Key.day)
        defaults.set(history, forKey: Key.history)
    }

    // MARK: Streak and week

    /// Days in a row with every meal logged.
    ///
    /// Today counts once it is complete; until then the streak runs up to
    /// yesterday, so an unfinished today never breaks it. A missed day does.
    var streak: Int {
        var day = today
        if !isComplete(day) {
            day = previousDay(day)
        }
        var count = 0
        while isComplete(day) {
            count += 1
            day = previousDay(day)
        }
        return count
    }

    /// The last seven days, oldest first, ending with today.
    var week: [WeekDay] {
        (0..<7).reversed().map { offset in
            let date = calendar.date(byAdding: .day, value: -offset, to: today) ?? today
            return WeekDay(date: date, isComplete: isComplete(date), isToday: offset == 0)
        }
    }

    private func isComplete(_ date: Date) -> Bool {
        (history[dayKey(for: date)] ?? 0) >= goal
    }

    private func previousDay(_ date: Date) -> Date {
        calendar.date(byAdding: .day, value: -1, to: date) ?? date.addingTimeInterval(-86_400)
    }

    /// The local calendar day, such as "2026-12-12".
    private func dayKey(for date: Date) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }
}

/// One day in the "my week" view.
struct WeekDay: Equatable, Identifiable {
    /// The start of that local day.
    let date: Date
    /// Whether every meal was logged that day.
    let isComplete: Bool
    let isToday: Bool

    var id: Date { date }
}
