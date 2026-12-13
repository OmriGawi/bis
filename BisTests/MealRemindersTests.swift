import Foundation
import Testing
@testable import Bis

/// A notification center that keeps its pending reminders in memory.
final class FakeNotificationCenter: NotificationCenterClient {
    var status: ReminderPermission
    var grantsPermission: Bool
    private(set) var pending: [String: ReminderRequest] = [:]
    private(set) var permissionRequests = 0
    /// Ids that belong to something other than Bis.
    var otherIDs: [String] = []

    init(status: ReminderPermission = .allowed, grantsPermission: Bool = true) {
        self.status = status
        self.grantsPermission = grantsPermission
    }

    func permission() async -> ReminderPermission { status }

    func requestPermission() async -> Bool {
        permissionRequests += 1
        status = grantsPermission ? .allowed : .denied
        return grantsPermission
    }

    func pendingIDs() async -> [String] { Array(pending.keys) + otherIDs }

    func add(_ request: ReminderRequest, calendar: Calendar) async throws {
        pending[request.id] = request
    }

    func removePending(ids: [String]) {
        for id in ids { pending[id] = nil }
        otherIDs.removeAll { ids.contains($0) }
    }

    var sorted: [ReminderRequest] { pending.values.sorted { $0.date < $1.date } }
}

@MainActor
struct MealRemindersTests {
    let calendar: Calendar
    let defaults: UserDefaults

    init() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Jerusalem")!
        self.calendar = calendar
        defaults = UserDefaults(suiteName: "BisReminderTests-\(UUID().uuidString)")!
    }

    func date(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }

    func plan(eaten: [Date] = [], at now: Date, days: Int = ReminderPlanner.daysAhead, settings: ReminderSettings? = nil) -> [ReminderRequest] {
        ReminderPlanner.plan(settings: settings ?? ReminderSettings(defaults: defaults), loggedToday: eaten, now: now, calendar: calendar, days: days)
    }

    func makeScheduler(center: FakeNotificationCenter, clock: TestClock) -> ReminderScheduler {
        ReminderScheduler(settings: ReminderSettings(defaults: defaults), center: center, calendar: calendar, now: { clock.now })
    }

    // MARK: Settings

    @Test func defaultTimesAreBreakfastLunchDinner() {
        let settings = ReminderSettings(defaults: defaults)
        #expect(settings.isEnabled)
        #expect(settings.time(for: .breakfast) == MealTime(hour: 9, minute: 0))
        #expect(settings.time(for: .lunch) == MealTime(hour: 13, minute: 30))
        #expect(settings.time(for: .dinner) == MealTime(hour: 19, minute: 30))
    }

    @Test func editedTimesStayOnTheDevice() {
        let settings = ReminderSettings(defaults: defaults)
        settings.setTime(MealTime(hour: 12, minute: 15), for: .lunch)
        settings.isEnabled = false
        let reloaded = ReminderSettings(defaults: defaults)
        #expect(reloaded.time(for: .lunch) == MealTime(hour: 12, minute: 15))
        #expect(!reloaded.isEnabled)
    }

    // MARK: Planning

    @Test func earlyMorningPlansAllThreeMealsToday() {
        let today = plan(at: date(12, 7), days: 1)
        #expect(today.map(\.meal) == [.breakfast, .lunch, .dinner])
        #expect(today.map(\.date) == [date(12, 9), date(12, 13, 30), date(12, 19, 30)])
    }

    @Test func pastTimesAreSkipped() {
        let today = plan(at: date(12, 14), days: 1)
        #expect(today.map(\.meal) == [.dinner])
    }

    @Test func aReminderExactlyNowIsSkipped() {
        #expect(plan(at: date(12, 13, 30), days: 1).map(\.meal) == [.dinner])
    }

    @Test func breakfastAtHalfPastEightKeepsLunch() {
        #expect(plan(eaten: [date(12, 8, 30)], at: date(12, 8, 31), days: 1).map(\.meal) == [.lunch, .dinner])
    }

    @Test func skippedBreakfastThenLunchCancelsLunch() {
        #expect(plan(eaten: [date(12, 13)], at: date(12, 13, 1), days: 1).map(\.meal) == [.dinner])
    }

    @Test func lateDinnerAfterMidnightKeepsBreakfast() {
        #expect(plan(eaten: [date(12, 0, 30)], at: date(12, 0, 31), days: 1).map(\.meal) == [.breakfast, .lunch, .dinner])
    }

    @Test func earlyBreakfastKeepsLunchAndDinner() {
        #expect(plan(eaten: [date(12, 6)], at: date(12, 6, 1), days: 1).map(\.meal) == [.lunch, .dinner])
    }

    @Test(arguments: [
        (0, 30, Meal?.none), (2, 14, nil), (2, 15, .breakfast), (11, 14, .breakfast), (11, 15, .lunch), (16, 29, .lunch), (16, 30, .dinner), (23, 0, .dinner),
    ])
    func eachMealOwnsTheTimeClosestToIt(hour: Int, minute: Int, meal: Meal?) {
        let settings = ReminderSettings(defaults: defaults)
        #expect(ReminderPlanner.loggedMeals([date(12, hour, minute)], settings: settings, calendar: calendar) == Set([meal].compactMap { $0 }))
    }

    @Test func outOfOrderTimesMatchByTime() {
        let settings = ReminderSettings(defaults: defaults)
        settings.setTime(MealTime(hour: 14, minute: 0), for: .breakfast)
        settings.setTime(MealTime(hour: 10, minute: 0), for: .lunch)
        let reminders = plan(eaten: [date(12, 9, 30)], at: date(12, 9, 31), days: 1, settings: settings)
        #expect(reminders.map(\.meal) == [.breakfast, .dinner])
    }

    @Test func threeMealsCancelTheRestOfToday() {
        let eaten = [date(12, 8), date(12, 13), date(12, 19)]
        #expect(plan(eaten: eaten, at: date(12, 19, 1), days: 1).isEmpty)
    }

    @Test func yesterdaysMealsDoNotCancelToday() {
        let eaten = [date(11, 9), date(11, 13), date(11, 19)]
        #expect(plan(eaten: eaten, at: date(12, 7), days: 1).map(\.meal) == [.breakfast, .lunch, .dinner])
    }

    @Test func loggedMealsOnlyCountForToday() {
        let reminders = plan(eaten: [date(12, 6), date(12, 13), date(12, 18)], at: date(12, 18, 1), days: 2)
        #expect(reminders.map(\.date) == [date(13, 9), date(13, 13, 30), date(13, 19, 30)])
    }

    @Test func plansAWeekAhead() {
        let reminders = plan(at: date(12, 7))
        #expect(reminders.count == 3 * ReminderPlanner.daysAhead)
        #expect(reminders.last?.date == date(18, 19, 30))
        #expect(Set(reminders.map(\.id)).count == reminders.count)
        #expect(reminders.allSatisfy { $0.id.hasPrefix(ReminderPlanner.idPrefix) })
    }

    @Test func editedTimesAreUsed() {
        let settings = ReminderSettings(defaults: defaults)
        settings.setTime(MealTime(hour: 8, minute: 5), for: .breakfast)
        #expect(plan(at: date(12, 7), days: 1, settings: settings).first?.date == date(12, 8, 5))
    }

    @Test func mealsTurnedOffGetNoRemindersAndOwnNoPartOfTheDay() {
        let settings = ReminderSettings(defaults: defaults)
        settings.setOn(false, for: .lunch)
        #expect(ReminderSettings(defaults: defaults).mealsOn == [.breakfast, .dinner])
        #expect(plan(at: date(12, 7), days: 1, settings: settings).map(\.meal) == [.breakfast, .dinner])
        #expect(ReminderPlanner.loggedMeals([date(12, 13, 30)], settings: settings, calendar: calendar) == [.breakfast])
    }

    @Test func aMealTurnedOffCanBeTurnedBackOn() {
        let settings = ReminderSettings(defaults: defaults)
        settings.setOn(false, for: .lunch)
        ReminderSettings(defaults: defaults).setOn(true, for: .lunch)
        let reloaded = ReminderSettings(defaults: defaults)
        #expect(reloaded.mealsOn == [.breakfast, .lunch, .dinner])
        #expect(plan(at: date(12, 7), days: 1, settings: reloaded).map(\.meal) == [.breakfast, .lunch, .dinner])
    }

    @Test func turnedOffPlansNothing() {
        let settings = ReminderSettings(defaults: defaults)
        settings.isEnabled = false
        #expect(plan(at: date(12, 7), settings: settings).isEmpty)
    }

    @Test func reminderSpeaksInBisVoice() {
        let lunch = plan(at: date(12, 10), days: 1).first { $0.meal == .lunch }
        #expect(lunch?.title == "Psst… lunch? I'm getting hungry 🍙")
    }

    // MARK: Scheduling

    @Test func schedulesTheWeekWhenAllowed() async {
        let center = FakeNotificationCenter()
        let scheduler = makeScheduler(center: center, clock: TestClock(date(12, 7)))
        await scheduler.reschedule(loggedToday: [])
        #expect(center.pending.count == 3 * ReminderPlanner.daysAhead)
        #expect(center.sorted.first?.date == date(12, 9))
    }

    @Test func loggingAMealCancelsItsReminder() async {
        let center = FakeNotificationCenter()
        let scheduler = makeScheduler(center: center, clock: TestClock(date(12, 8)))
        await scheduler.reschedule(loggedToday: [])
        #expect(center.sorted.first?.meal == .breakfast)

        await scheduler.reschedule(loggedToday: [date(12, 8)])
        #expect(center.sorted.first?.meal == .lunch)
        #expect(center.sorted.first?.date == date(12, 13, 30))
        #expect(!center.pending.values.contains { $0.meal == .breakfast && $0.date < date(13, 0) })
    }

    @Test func allMealsLoggedLeavesNothingToday() async {
        let center = FakeNotificationCenter()
        let scheduler = makeScheduler(center: center, clock: TestClock(date(12, 19, 5)))
        await scheduler.reschedule(loggedToday: [date(12, 8), date(12, 13), date(12, 19)])
        #expect(center.sorted.first?.date == date(13, 9))
    }

    @Test func newDayBringsRemindersBack() async {
        let clock = TestClock(date(12, 20))
        let center = FakeNotificationCenter()
        let scheduler = makeScheduler(center: center, clock: clock)
        let eaten = [date(12, 8), date(12, 13), date(12, 19, 40)]
        await scheduler.reschedule(loggedToday: eaten)
        clock.now = date(13, 0, 5)
        await scheduler.reschedule(loggedToday: [])
        #expect(center.sorted.first?.date == date(13, 9))
        #expect(center.sorted.last?.date == date(19, 19, 30))
    }

    @Test func turningOffCancelsEverything() async {
        let center = FakeNotificationCenter()
        let scheduler = makeScheduler(center: center, clock: TestClock(date(12, 7)))
        await scheduler.reschedule(loggedToday: [])
        scheduler.settings.isEnabled = false
        await scheduler.reschedule(loggedToday: [])
        #expect(center.pending.isEmpty)
    }

    @Test func changingATimeMovesTheReminder() async {
        let center = FakeNotificationCenter()
        let scheduler = makeScheduler(center: center, clock: TestClock(date(12, 7)))
        await scheduler.reschedule(loggedToday: [])
        scheduler.settings.setTime(MealTime(hour: 12, minute: 0), for: .lunch)
        await scheduler.reschedule(loggedToday: [])
        let lunches = center.sorted.filter { $0.meal == .lunch }
        #expect(lunches.count == ReminderPlanner.daysAhead)
        #expect(lunches.first?.date == date(12, 12))
    }

    @Test(arguments: [ReminderPermission.notDetermined, .denied])
    func nothingIsQueuedWithoutPermission(status: ReminderPermission) async {
        let center = FakeNotificationCenter(status: status)
        let scheduler = makeScheduler(center: center, clock: TestClock(date(12, 7)))
        await scheduler.reschedule(loggedToday: [])
        #expect(center.pending.isEmpty)
        #expect(center.permissionRequests == 0)
    }

    @Test func leavesOtherNotificationsAlone() async {
        let center = FakeNotificationCenter()
        center.otherIDs = ["someone.else"]
        let scheduler = makeScheduler(center: center, clock: TestClock(date(12, 7)))
        scheduler.settings.isEnabled = false
        await scheduler.reschedule(loggedToday: [])
        #expect(center.otherIDs == ["someone.else"])
    }

    @Test func askingForPermissionIsRemembered() async {
        let center = FakeNotificationCenter(status: .notDetermined)
        let scheduler = makeScheduler(center: center, clock: TestClock(date(12, 7)))
        #expect(!scheduler.settings.hasAskedPermission)
        let allowed = await scheduler.requestPermission()
        #expect(allowed)
        #expect(ReminderSettings(defaults: defaults).hasAskedPermission)
        await scheduler.reschedule(loggedToday: [])
        #expect(center.pending.count == 3 * ReminderPlanner.daysAhead)
    }
}
