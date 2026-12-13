import Foundation
import Testing
@testable import Bis

@MainActor
struct BisSettingsTests {
    let defaults = UserDefaults(suiteName: "BisSettingsTests-\(UUID().uuidString)")!

    func makeSettings() -> BisSettings { BisSettings(defaults: defaults) }

    // MARK: First launch

    @Test func firstLaunchShowsOnboardingWithThreeMeals() {
        let settings = makeSettings()
        #expect(settings.hasFinishedOnboarding == false)
        #expect(settings.mealsPerDay == 3)
        #expect(settings.reminderTimes == BisSettings.suggestedReminderTimes(for: 3))
    }

    @Test(arguments: [2, 3, 4])
    func suggestedTimesHaveOnePerMeal(meals: Int) {
        let times = BisSettings.suggestedReminderTimes(for: meals)
        #expect(times.count == meals)
        #expect(times == times.sorted())
    }

    // MARK: Finishing

    @Test func finishingSavesTheChoicesForGood() {
        let times = [ReminderTime(hour: 9, minute: 15), ReminderTime(hour: 20)]
        makeSettings().completeOnboarding(mealsPerDay: 2, reminderTimes: times)

        let relaunched = makeSettings()
        #expect(relaunched.hasFinishedOnboarding)
        #expect(relaunched.mealsPerDay == 2)
        #expect(relaunched.reminderTimes == times)
    }

    @Test func homeScreenGoalFollowsMealsPerDay() {
        let settings = makeSettings()
        settings.completeOnboarding(mealsPerDay: 4, reminderTimes: BisSettings.suggestedReminderTimes(for: 4))
        #expect(settings.makeMealTracker().goal == 4)
    }

    @Test func timesThatDoNotMatchTheMealCountFallBackToSuggestions() {
        let settings = makeSettings()
        settings.completeOnboarding(mealsPerDay: 4, reminderTimes: [ReminderTime(hour: 9)])
        #expect(settings.reminderTimes == BisSettings.suggestedReminderTimes(for: 4))
    }

    // MARK: Rules

    @Test func reminderTimesAreKeptEarliestFirst() {
        let settings = makeSettings()
        settings.reminderTimes = [ReminderTime(hour: 19), ReminderTime(hour: 8), ReminderTime(hour: 13)]
        #expect(settings.reminderTimes.map(\.hour) == [8, 13, 19])
        #expect(makeSettings().reminderTimes.map(\.hour) == [8, 13, 19])
    }

    @Test func newMealCountResetsTheTimes() {
        let settings = makeSettings()
        settings.mealsPerDay = 2
        #expect(settings.reminderTimes == BisSettings.suggestedReminderTimes(for: 2))
    }

    @Test(arguments: [(0, 2), (1, 2), (5, 4), (99, 4)])
    func mealsPerDayStaysBetweenTwoAndFour(picked: Int, saved: Int) {
        let settings = makeSettings()
        settings.mealsPerDay = picked
        #expect(settings.mealsPerDay == saved)
        #expect(settings.reminderTimes.count == saved)
    }

    @Test func reminderTimeRoundTripsThroughMinutes() {
        let time = ReminderTime(hour: 18, minute: 30)
        #expect(time.minutesSinceMidnight == 1110)
        #expect(ReminderTime(minutesSinceMidnight: 1110) == time)
    }

    // MARK: Meal reminders

    @Test func threeMealTimesBecomeBreakfastLunchAndDinnerReminders() {
        let reminders = ReminderSettings(defaults: defaults)
        let settings = makeSettings()
        settings.completeOnboarding(
            mealsPerDay: 3,
            reminderTimes: [ReminderTime(hour: 7, minute: 45), ReminderTime(hour: 12, minute: 15), ReminderTime(hour: 20)]
        )
        settings.applyReminderTimes(to: reminders)

        let saved = ReminderSettings(defaults: defaults)
        #expect(saved.time(for: .breakfast) == MealTime(hour: 7, minute: 45))
        #expect(saved.time(for: .lunch) == MealTime(hour: 12, minute: 15))
        #expect(saved.time(for: .dinner) == MealTime(hour: 20, minute: 0))
    }

    @Test func twoMealsKeepLunchAtItsOwnTime() {
        let reminders = ReminderSettings(defaults: defaults)
        let settings = makeSettings()
        settings.completeOnboarding(mealsPerDay: 2, reminderTimes: [ReminderTime(hour: 10), ReminderTime(hour: 18, minute: 30)])
        settings.applyReminderTimes(to: reminders)

        #expect(reminders.time(for: .breakfast) == MealTime(hour: 10, minute: 0))
        #expect(reminders.time(for: .lunch) == Meal.lunch.defaultTime)
        #expect(reminders.time(for: .dinner) == MealTime(hour: 18, minute: 30))
    }

    @Test func fourMealsUseTheFirstSecondAndLastTimes() {
        let reminders = ReminderSettings(defaults: defaults)
        let settings = makeSettings()
        settings.completeOnboarding(mealsPerDay: 4, reminderTimes: BisSettings.suggestedReminderTimes(for: 4))
        settings.applyReminderTimes(to: reminders)

        #expect(reminders.time(for: .breakfast) == MealTime(hour: 8, minute: 0))
        #expect(reminders.time(for: .lunch) == MealTime(hour: 12, minute: 0))
        #expect(reminders.time(for: .dinner) == MealTime(hour: 19, minute: 30))
    }
}
