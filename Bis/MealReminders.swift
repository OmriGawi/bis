import Foundation
import Observation
import UserNotifications

/// The three meals Bis reminds you about, in the order you eat them.
enum Meal: String, CaseIterable, Identifiable {
    case breakfast, lunch, dinner

    var id: String { rawValue }

    /// When Bis reminds you by default.
    var defaultTime: MealTime {
        switch self {
        case .breakfast: MealTime(hour: 9, minute: 0)
        case .lunch: MealTime(hour: 13, minute: 30)
        case .dinner: MealTime(hour: 19, minute: 30)
        }
    }

    var name: String {
        switch self {
        case .breakfast: String(localized: "Breakfast")
        case .lunch: String(localized: "Lunch")
        case .dinner: String(localized: "Dinner")
        }
    }

    /// What the reminder says, in Bis' voice.
    var reminderTitle: String {
        switch self {
        case .breakfast: String(localized: "Good morning! Breakfast? 🍙")
        case .lunch: String(localized: "Psst… lunch? I'm getting hungry 🍙")
        case .dinner: String(localized: "Dinner time? Let's eat together 🍙")
        }
    }

    var reminderBody: String {
        switch self {
        case .breakfast: String(localized: "A little something is enough to start the day.")
        case .lunch: String(localized: "Grab a bite, I'll wait right here.")
        case .dinner: String(localized: "One more meal and we can rest easy.")
        }
    }
}

/// A time of day, such as 13:30.
struct MealTime: Equatable, Hashable {
    var hour: Int
    var minute: Int

    init(hour: Int, minute: Int) {
        self.hour = min(max(hour, 0), 23)
        self.minute = min(max(minute, 0), 59)
    }

    /// Minutes since midnight; how the time is stored.
    var minutesSinceMidnight: Int { hour * 60 + minute }

    init(minutesSinceMidnight: Int) {
        let minutes = min(max(minutesSinceMidnight, 0), 24 * 60 - 1)
        self.init(hour: minutes / 60, minute: minutes % 60)
    }
}

/// Whether reminders are on and when each meal's reminder rings. Kept on the device.
@Observable
final class ReminderSettings {
    var isEnabled: Bool {
        didSet { defaults.set(isEnabled, forKey: Key.enabled) }
    }

    private(set) var times: [Meal: MealTime]

    /// Meals whose reminder is turned off, such as lunch for someone who eats twice a day.
    private(set) var mealsOff: Set<Meal>

    /// True once Bis asked about notifications, so the friendly prompt shows only once.
    var hasAskedPermission: Bool {
        didSet { defaults.set(hasAskedPermission, forKey: Key.asked) }
    }

    @ObservationIgnored private let defaults: UserDefaults

    private enum Key {
        static let enabled = "reminders.enabled"
        static let asked = "reminders.askedPermission"
        static func time(_ meal: Meal) -> String { "reminders.\(meal.rawValue).minutes" }
        static func on(_ meal: Meal) -> String { "reminders.\(meal.rawValue).on" }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        isEnabled = defaults.object(forKey: Key.enabled) as? Bool ?? true
        hasAskedPermission = defaults.bool(forKey: Key.asked)
        var times: [Meal: MealTime] = [:]
        for meal in Meal.allCases {
            if let minutes = defaults.object(forKey: Key.time(meal)) as? Int {
                times[meal] = MealTime(minutesSinceMidnight: minutes)
            } else {
                times[meal] = meal.defaultTime
            }
        }
        self.times = times
        mealsOff = Set(Meal.allCases.filter { defaults.object(forKey: Key.on($0)) as? Bool == false })
    }

    func time(for meal: Meal) -> MealTime { times[meal] ?? meal.defaultTime }

    func setTime(_ time: MealTime, for meal: Meal) {
        times[meal] = time
        defaults.set(time.minutesSinceMidnight, forKey: Key.time(meal))
    }

    /// The meals that get a reminder, in the order you eat them. All three unless some are off.
    var mealsOn: [Meal] { Meal.allCases.filter { !mealsOff.contains($0) } }

    func setOn(_ isOn: Bool, for meal: Meal) {
        if isOn { mealsOff.remove(meal) } else { mealsOff.insert(meal) }
        defaults.set(isOn, forKey: Key.on(meal))
    }
}

/// One reminder to deliver at a moment in time.
struct ReminderRequest: Equatable, Sendable {
    let id: String
    let meal: Meal
    let date: Date
    let title: String
    let body: String
}

/// Works out which reminders should be waiting, with no side effects.
enum ReminderPlanner {
    /// Every reminder id starts with this, so Bis only ever touches its own.
    static let idPrefix = "bis.meal."

    /// How many days of reminders to keep queued, so they keep coming even if
    /// the app stays closed for a while (3 meals × 7 days stays well under
    /// iOS's limit of 64 pending notifications).
    static let daysAhead = 7

    /// The reminders to queue from `now` on.
    ///
    /// Only meals that are on get reminders. A reminder is skipped when its time
    /// has passed, or when it is today's and that meal was already logged (see `loggedMeals`).
    static func plan(
        settings: ReminderSettings,
        loggedToday: [Date],
        now: Date,
        calendar: Calendar,
        days: Int = daysAhead
    ) -> [ReminderRequest] {
        guard settings.isEnabled else { return [] }
        let today = calendar.startOfDay(for: now)
        let done = loggedMeals(
            loggedToday.filter { calendar.isDate($0, inSameDayAs: now) },
            settings: settings,
            calendar: calendar
        )
        var requests: [ReminderRequest] = []
        for offset in 0..<max(days, 0) {
            guard let day = calendar.date(byAdding: .day, value: offset, to: today) else { continue }
            for meal in settings.mealsOn {
                if offset == 0 && done.contains(meal) { continue }
                let time = settings.time(for: meal)
                guard let date = calendar.date(bySettingHour: time.hour, minute: time.minute, second: 0, of: day),
                      date > now else { continue }
                requests.append(ReminderRequest(
                    id: idPrefix + meal.rawValue + "." + dayKey(for: day, calendar: calendar),
                    meal: meal,
                    date: date,
                    title: meal.reminderTitle,
                    body: meal.reminderBody
                ))
            }
        }
        return requests
    }

    /// The meals that meals logged at `times` stand for. Each meal owns the
    /// part of the day closest to its reminder time, split halfway between
    /// neighbouring reminders (wrapping past midnight), so skipping breakfast
    /// and eating at 13:00 counts as lunch. A 00:30 snack falls in last night's
    /// dinner slot, so it is ignored and never cancels breakfast. Only meals that
    /// are on own a part of the day.
    static func loggedMeals(_ times: [Date], settings: ReminderSettings, calendar: Calendar) -> Set<Meal> {
        let slots = settings.mealsOn.sorted {
            settings.time(for: $0).minutesSinceMidnight < settings.time(for: $1).minutesSinceMidnight
        }
        var meals = Set<Meal>()
        guard !slots.isEmpty else { return meals }
        for time in times {
            let parts = calendar.dateComponents([.hour, .minute], from: time)
            let minute = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
            let overnight = settings.time(for: slots[0]).minutesSinceMidnight
                + settings.time(for: slots[slots.count - 1]).minutesSinceMidnight - 24 * 60
            if 2 * minute < overnight { continue }
            var slot = slots[0]
            for (earlier, later) in zip(slots, slots.dropFirst()) {
                let halfway = settings.time(for: earlier).minutesSinceMidnight + settings.time(for: later).minutesSinceMidnight
                if 2 * minute >= halfway { slot = later }
            }
            meals.insert(slot)
        }
        return meals
    }

    private static func dayKey(for date: Date, calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }
}

/// Whether Bis may send notifications.
enum ReminderPermission: Equatable {
    case notDetermined, allowed, denied
}

/// The slice of the notification center Bis uses; tests swap in a fake.
protocol NotificationCenterClient: AnyObject {
    func permission() async -> ReminderPermission
    /// Shows the system prompt. Returns whether notifications are allowed.
    func requestPermission() async -> Bool
    func pendingIDs() async -> [String]
    func add(_ request: ReminderRequest, calendar: Calendar) async throws
    func removePending(ids: [String])
}

/// The real notification center.
final class SystemNotificationCenter: NotificationCenterClient {
    private var center: UNUserNotificationCenter { .current() }

    func permission() async -> ReminderPermission {
        switch await center.notificationSettings().authorizationStatus {
        case .notDetermined: .notDetermined
        case .denied: .denied
        default: .allowed
        }
    }

    func requestPermission() async -> Bool {
        (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    func pendingIDs() async -> [String] {
        await center.pendingNotificationRequests().map(\.identifier)
    }

    func add(_ request: ReminderRequest, calendar: Calendar) async throws {
        let content = UNMutableNotificationContent()
        content.title = request.title
        content.body = request.body
        content.sound = .default
        let components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: request.date)
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        try await center.add(UNNotificationRequest(identifier: request.id, content: content, trigger: trigger))
    }

    func removePending(ids: [String]) {
        center.removePendingNotificationRequests(withIdentifiers: ids)
    }
}

/// Keeps the queued reminders in line with the settings and today's meals.
///
/// Call `reschedule(loggedToday:)` whenever either changes: it clears Bis'
/// pending reminders and queues the ones `ReminderPlanner` asks for. The clock
/// and calendar are injected so tests can pick the time.
final class ReminderScheduler {
    let settings: ReminderSettings
    private let center: NotificationCenterClient
    private let calendar: Calendar
    private let now: () -> Date
    private var lastRun: Task<Void, Never>?

    init(
        settings: ReminderSettings = ReminderSettings(),
        center: NotificationCenterClient = SystemNotificationCenter(),
        calendar: Calendar = .autoupdatingCurrent,
        now: @escaping () -> Date = Date.init
    ) {
        self.settings = settings
        self.center = center
        self.calendar = calendar
        self.now = now
    }

    func permission() async -> ReminderPermission {
        await center.permission()
    }

    /// Asks iOS for permission and marks the question as asked.
    @discardableResult
    func requestPermission() async -> Bool {
        settings.hasAskedPermission = true
        return await center.requestPermission()
    }

    /// Replaces Bis' pending reminders with the ones due from now on.
    /// Runs one at a time, so quick changes in a row never interleave.
    func reschedule(loggedToday: [Date]) async {
        let previous = lastRun
        let run = Task {
            await previous?.value
            await apply(loggedToday: loggedToday)
        }
        lastRun = run
        await run.value
    }

    private func apply(loggedToday: [Date]) async {
        let ours = await center.pendingIDs().filter { $0.hasPrefix(ReminderPlanner.idPrefix) }
        if !ours.isEmpty { center.removePending(ids: ours) }
        guard settings.isEnabled, await center.permission() == .allowed else { return }
        let requests = ReminderPlanner.plan(settings: settings, loggedToday: loggedToday, now: now(), calendar: calendar)
        for request in requests {
            try? await center.add(request, calendar: calendar)
        }
    }
}
