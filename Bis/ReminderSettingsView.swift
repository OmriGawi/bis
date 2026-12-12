import SwiftUI
import UIKit

/// The settings sheet: reminders on or off, and when each meal's reminder rings.
struct ReminderSettingsView: View {
    let scheduler: ReminderScheduler
    let mealsToday: Int
    @State private var permission: ReminderPermission = .allowed
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    private var settings: ReminderSettings { scheduler.settings }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Meal reminders", isOn: enabledBinding)
                } footer: {
                    Text("Bis only nudges you about a meal you haven't logged yet.")
                }

                if settings.isEnabled && permission == .denied {
                    Section {
                        Button("Turn on notifications in Settings") {
                            if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
                                openURL(url)
                            }
                        }
                    } footer: {
                        Text("Notifications for Bis are off, so reminders can't ring.")
                    }
                }

                if settings.isEnabled {
                    Section("Remind me at") {
                        ForEach(Meal.allCases) { meal in
                            DatePicker(meal.name, selection: timeBinding(for: meal), displayedComponents: .hourAndMinute)
                        }
                    }
                    Section {
                        Button("Reset to default times") {
                            settings.resetTimes()
                            update()
                        }
                    }
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .task { permission = await scheduler.permission() }
        }
    }

    private var enabledBinding: Binding<Bool> {
        Binding {
            settings.isEnabled
        } set: { isOn in
            settings.isEnabled = isOn
            Task {
                if isOn, await scheduler.permission() == .notDetermined {
                    await scheduler.requestPermission()
                }
                permission = await scheduler.permission()
                await scheduler.reschedule(mealsToday: mealsToday)
            }
        }
    }

    private func timeBinding(for meal: Meal) -> Binding<Date> {
        Binding {
            let time = settings.time(for: meal)
            return Calendar.current.date(bySettingHour: time.hour, minute: time.minute, second: 0, of: .now) ?? .now
        } set: { date in
            let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
            settings.setTime(MealTime(hour: parts.hour ?? 0, minute: parts.minute ?? 0), for: meal)
            update()
        }
    }

    private func update() {
        Task { await scheduler.reschedule(mealsToday: mealsToday) }
    }
}

/// Adds meal reminders to a screen: a settings button in the corner, a
/// one-time friendly ask for notifications after the first logged meal, and
/// rescheduling whenever the meal count changes or the app comes back.
struct MealRemindersModifier: ViewModifier {
    let scheduler: ReminderScheduler
    let mealsToday: Int
    @State private var showsSettings = false
    @State private var showsPermissionAsk = false
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .topTrailing) {
                Button {
                    showsSettings = true
                } label: {
                    Image(systemName: "gearshape.fill")
                        .font(.title3)
                        .frame(width: 44, height: 44)
                        .glassEffect(.regular, in: .circle)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Settings"))
                .padding(.trailing, 16)
                .padding(.top, 8)
            }
            .sheet(isPresented: $showsSettings) {
                ReminderSettingsView(scheduler: scheduler, mealsToday: mealsToday)
            }
            .alert("Can I nudge you at mealtimes? 🍙", isPresented: $showsPermissionAsk) {
                Button("Yes, please") {
                    Task {
                        await scheduler.requestPermission()
                        await scheduler.reschedule(mealsToday: mealsToday)
                    }
                }
                Button("Not now", role: .cancel) {
                    scheduler.settings.hasAskedPermission = true
                }
            } message: {
                Text("I'll only remind you if you haven't eaten yet.")
            }
            .task { await scheduler.reschedule(mealsToday: mealsToday) }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { Task { await scheduler.reschedule(mealsToday: mealsToday) } }
            }
            .onChange(of: mealsToday) { old, new in
                Task {
                    await scheduler.reschedule(mealsToday: new)
                    if new > old { await askAfterFirstMeal() }
                }
            }
    }

    /// The friendly moment: right after you log a meal, once, if iOS hasn't asked yet.
    private func askAfterFirstMeal() async {
        guard !scheduler.settings.hasAskedPermission, scheduler.settings.isEnabled,
              await scheduler.permission() == .notDetermined else { return }
        // Let Bis finish the eating pose before asking.
        try? await Task.sleep(for: HomeView.eatingDuration)
        showsPermissionAsk = true
    }
}

extension View {
    func mealReminders(_ scheduler: ReminderScheduler, mealsToday: Int) -> some View {
        modifier(MealRemindersModifier(scheduler: scheduler, mealsToday: mealsToday))
    }
}
