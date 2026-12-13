import Foundation
import Testing
@testable import Bis

/// A clock the test can move by hand.
final class TestClock {
    var now: Date
    init(_ now: Date) { self.now = now }
}

@MainActor
struct MealTrackerTests {
    let calendar: Calendar
    let defaults: UserDefaults
    let suiteName = "BisTests-\(UUID().uuidString)"

    init() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Jerusalem")!
        self.calendar = calendar
        defaults = UserDefaults(suiteName: suiteName)!
    }

    func date(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }

    func makeTracker(clock: TestClock, goal: Int = MealTracker.defaultGoal) -> MealTracker {
        MealTracker(goal: goal, defaults: defaults, calendar: calendar, now: { clock.now })
    }

    // MARK: Counter

    @Test func startsAtZeroOfThree() {
        let tracker = makeTracker(clock: TestClock(date(12, 8)))
        #expect(tracker.mealsToday == 0)
        #expect(tracker.goal == 3)
    }

    @Test func loggingAMealCountsUp() {
        let tracker = makeTracker(clock: TestClock(date(12, 8)))
        tracker.logMeal()
        #expect(tracker.mealsToday == 1)
        tracker.logMeal()
        #expect(tracker.mealsToday == 2)
    }

    @Test func mealsStayOnTheDevice() {
        let clock = TestClock(date(12, 8))
        makeTracker(clock: clock).logMeal()
        makeTracker(clock: clock).logMeal()
        #expect(makeTracker(clock: clock).mealsToday == 2)
    }

    // MARK: Moods

    @Test func moodFollowsTheMeals() {
        let tracker = makeTracker(clock: TestClock(date(12, 8)))
        #expect(tracker.mood == .hungry)
        tracker.logMeal()
        #expect(tracker.mood == .happy)
        tracker.logMeal()
        #expect(tracker.mood == .happy)
        tracker.logMeal()
        #expect(tracker.mood == .full)
        tracker.logMeal()
        #expect(tracker.mood == .full)
    }

    @Test(arguments: [
        (0, 3, Mood.hungry), (1, 3, .happy), (2, 3, .happy), (3, 3, .full), (4, 3, .full),
        (0, 1, .hungry), (1, 1, .full),
    ])
    func moodForMeals(meals: Int, goal: Int, mood: Mood) {
        #expect(Mood(meals: meals, goal: goal) == mood)
    }

    @Test func posesMatchMoods() {
        #expect(Pose(mood: .hungry).imageName == "oni-hungry")
        #expect(Pose(mood: .happy).imageName == "oni-cheer")
        #expect(Pose(mood: .full).imageName == "oni-full")
        #expect(Pose.eating.imageName == "oni-eat")
    }

    // MARK: Midnight reset

    @Test func countKeepsUntilJustBeforeMidnight() {
        let clock = TestClock(date(12, 8))
        let tracker = makeTracker(clock: clock)
        tracker.logMeal()
        clock.now = date(12, 23, 59)
        tracker.refresh()
        #expect(tracker.mealsToday == 1)
    }

    @Test func countResetsAtLocalMidnight() {
        let clock = TestClock(date(12, 20))
        let tracker = makeTracker(clock: clock)
        tracker.logMeal()
        tracker.logMeal()
        tracker.logMeal()
        #expect(tracker.mood == .full)

        clock.now = date(13, 0, 0)
        tracker.refresh()
        #expect(tracker.mealsToday == 0)
        #expect(tracker.mood == .hungry)
    }

    @Test func firstMealAfterMidnightStartsANewDay() {
        let clock = TestClock(date(12, 21))
        let tracker = makeTracker(clock: clock)
        tracker.logMeal()
        tracker.logMeal()

        clock.now = date(13, 7)
        tracker.logMeal()
        #expect(tracker.mealsToday == 1)
        #expect(makeTracker(clock: clock).mealsToday == 1)
    }

    @Test func mealTimesAreKeptForTodayOnly() {
        let clock = TestClock(date(12, 8, 30))
        makeTracker(clock: clock).logMeal()
        clock.now = date(12, 13)
        let tracker = makeTracker(clock: clock)
        tracker.logMeal()
        #expect(tracker.mealTimesToday == [date(12, 8, 30), date(12, 13)])
        #expect(makeTracker(clock: clock).mealTimesToday == [date(12, 8, 30), date(12, 13)])

        clock.now = date(13, 0, 0)
        tracker.refresh()
        #expect(tracker.mealTimesToday.isEmpty)
    }

    @Test func newLaunchOnANewDayStartsAtZero() {
        let clock = TestClock(date(12, 12))
        makeTracker(clock: clock).logMeal()
        clock.now = date(14, 9)
        #expect(makeTracker(clock: clock).mealsToday == 0)
    }
}

@MainActor
struct DayPartTests {
    @Test(arguments: [
        (0, DayPart.night), (4, .night), (5, .morning), (8, .morning), (10, .morning),
        (11, .noon), (13, .noon), (17, .noon), (18, .night), (22, .night), (23, .night),
    ])
    func partForHour(hour: Int, part: DayPart) {
        #expect(DayPart(hour: hour) == part)
    }

    @Test func partUsesTheLocalClock() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Jerusalem")!
        let date = calendar.date(from: DateComponents(year: 2026, month: 12, day: 12, hour: 11, minute: 30))!
        #expect(DayPart(date: date, calendar: calendar) == .noon)
    }

    @Test func onlyNightIsDark() {
        #expect(DayPart.night.isDark)
        #expect(!DayPart.morning.isDark)
        #expect(!DayPart.noon.isDark)
    }
}
