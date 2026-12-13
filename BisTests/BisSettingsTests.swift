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
    }

    @Test(arguments: [(0, 2), (1, 2), (5, 4), (99, 4)])
    func mealsPerDayStaysBetweenTwoAndFour(picked: Int, saved: Int) {
        let settings = makeSettings()
        settings.mealsPerDay = picked
        #expect(settings.mealsPerDay == saved)
    }

    // MARK: Finishing

    @Test func finishingSavesTheChoicesForGood() {
        let reminders = ReminderSettings(defaults: defaults)
        makeSettings().completeOnboarding(mealsPerDay: 2, reminderTimes: [:], reminders: reminders)

        let relaunched = makeSettings()
        #expect(relaunched.hasFinishedOnboarding)
        #expect(relaunched.mealsPerDay == 2)
    }

    @Test func homeScreenGoalFollowsMealsPerDay() {
        let settings = makeSettings()
        settings.completeOnboarding(mealsPerDay: 4, reminderTimes: [:], reminders: ReminderSettings(defaults: defaults))
        #expect(settings.makeMealTracker().goal == 4)
    }

    // MARK: Meal reminders

    @Test func threeMealsSetBreakfastLunchAndDinner() {
        makeSettings().completeOnboarding(
            mealsPerDay: 3,
            reminderTimes: [.breakfast: MealTime(hour: 7, minute: 45), .lunch: MealTime(hour: 12, minute: 15), .dinner: MealTime(hour: 20, minute: 0)],
            reminders: ReminderSettings(defaults: defaults)
        )

        let saved = ReminderSettings(defaults: defaults)
        #expect(saved.mealsOn == [.breakfast, .lunch, .dinner])
        #expect(saved.time(for: .breakfast) == MealTime(hour: 7, minute: 45))
        #expect(saved.time(for: .lunch) == MealTime(hour: 12, minute: 15))
        #expect(saved.time(for: .dinner) == MealTime(hour: 20, minute: 0))
    }

    @Test func twoMealsRemindForBreakfastAndDinnerOnly() {
        makeSettings().completeOnboarding(
            mealsPerDay: 2,
            reminderTimes: [.breakfast: MealTime(hour: 7, minute: 0), .lunch: MealTime(hour: 13, minute: 30), .dinner: MealTime(hour: 12, minute: 0)],
            reminders: ReminderSettings(defaults: defaults)
        )

        let saved = ReminderSettings(defaults: defaults)
        #expect(saved.mealsOn == [.breakfast, .dinner])
        #expect(saved.time(for: .breakfast) == MealTime(hour: 7, minute: 0))
        #expect(saved.time(for: .dinner) == MealTime(hour: 12, minute: 0))

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Jerusalem")!
        let morning = calendar.date(from: DateComponents(year: 2026, month: 12, day: 12, hour: 6))!
        let planned = ReminderPlanner.plan(settings: saved, loggedToday: [], now: morning, calendar: calendar, days: 1)
        #expect(planned.map(\.meal) == [.breakfast, .dinner])
    }

    @Test func fourMealsKeepTheThreeMainReminders() {
        let reminders = ReminderSettings(defaults: defaults)
        reminders.setOn(false, for: .lunch)
        makeSettings().completeOnboarding(
            mealsPerDay: 4,
            reminderTimes: [.breakfast: MealTime(hour: 8, minute: 0), .lunch: MealTime(hour: 12, minute: 0), .dinner: MealTime(hour: 19, minute: 0)],
            reminders: reminders
        )

        let saved = ReminderSettings(defaults: defaults)
        #expect(saved.mealsOn == [.breakfast, .lunch, .dinner])
        #expect(saved.time(for: .breakfast) == MealTime(hour: 8, minute: 0))
        #expect(saved.time(for: .lunch) == MealTime(hour: 12, minute: 0))
        #expect(saved.time(for: .dinner) == MealTime(hour: 19, minute: 0))
    }

    @Test func timesPickedOutOfOrderGoToMealsEarliestFirst() {
        makeSettings().completeOnboarding(
            mealsPerDay: 3,
            reminderTimes: [.breakfast: MealTime(hour: 14, minute: 0), .lunch: MealTime(hour: 8, minute: 0), .dinner: MealTime(hour: 19, minute: 0)],
            reminders: ReminderSettings(defaults: defaults)
        )

        let saved = ReminderSettings(defaults: defaults)
        #expect(saved.time(for: .breakfast) == MealTime(hour: 8, minute: 0))
        #expect(saved.time(for: .lunch) == MealTime(hour: 14, minute: 0))
    }

    @Test func remindMeTurnsRemindersBackOn() {
        let reminders = ReminderSettings(defaults: defaults)
        reminders.isEnabled = false
        makeSettings().completeOnboarding(mealsPerDay: 3, reminderTimes: [:], reminders: reminders)
        #expect(ReminderSettings(defaults: defaults).isEnabled)
    }

    @Test func skipLeavesTheRemindersAlone() {
        let reminders = ReminderSettings(defaults: defaults)
        reminders.setTime(MealTime(hour: 7, minute: 0), for: .breakfast)
        reminders.isEnabled = false
        let settings = makeSettings()
        settings.completeOnboarding(mealsPerDay: 2)

        let saved = ReminderSettings(defaults: defaults)
        #expect(settings.hasFinishedOnboarding)
        #expect(settings.mealsPerDay == 2)
        #expect(saved.isEnabled == false)
        #expect(saved.mealsOn == [.breakfast, .lunch, .dinner])
        #expect(saved.time(for: .breakfast) == MealTime(hour: 7, minute: 0))
        #expect(saved.time(for: .lunch) == Meal.lunch.defaultTime)
    }
}
