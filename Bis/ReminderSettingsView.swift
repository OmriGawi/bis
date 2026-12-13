import SwiftUI
import UIKit

/// The settings sheet: reminders on or off, and for each meal whether and when its reminder rings.
struct ReminderSettingsView: View {
    let scheduler: ReminderScheduler
    let loggedToday: [Date]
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

                if settings.isEnabled && permission == .notDetermined {
                    Section {
                        Button("Allow notifications") {
                            Task {
                                await scheduler.requestPermission()
                                permission = await scheduler.permission()
                                await scheduler.reschedule(loggedToday: loggedToday)
                            }
                        }
                    } footer: {
                        Text("Bis needs your OK before reminders can ring.")
                    }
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
                            HStack {
                                Toggle(meal.name, isOn: onBinding(for: meal))
                                    .labelsHidden()
                                DatePicker(meal.name, selection: timeBinding(for: meal), displayedComponents: .hourAndMinute)
                                    .disabled(!settings.mealsOn.contains(meal))
                            }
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
                await scheduler.reschedule(loggedToday: loggedToday)
            }
        }
    }

    private func onBinding(for meal: Meal) -> Binding<Bool> {
        Binding {
            settings.mealsOn.contains(meal)
        } set: { isOn in
            settings.setOn(isOn, for: meal)
            update()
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
        Task { await scheduler.reschedule(loggedToday: loggedToday) }
    }
}

/// Adds meal reminders to a screen: a settings button in the corner, a
/// one-time friendly ask for notifications after the first logged meal, and
/// rescheduling whenever the meal count changes or the app comes back.
struct MealRemindersModifier: ViewModifier {
    let scheduler: ReminderScheduler
    let loggedToday: [Date]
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
                ReminderSettingsView(scheduler: scheduler, loggedToday: loggedToday)
            }
            .alert("Can I nudge you at mealtimes? 🍙", isPresented: $showsPermissionAsk) {
                Button("Yes, please") {
                    Task {
                        await scheduler.requestPermission()
                        await scheduler.reschedule(loggedToday: loggedToday)
                    }
                }
                Button("Not now", role: .cancel) {
                    scheduler.settings.hasAskedPermission = true
                }
            } message: {
                Text("I'll only remind you if you haven't eaten yet.")
            }
            .task { await scheduler.reschedule(loggedToday: loggedToday) }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { Task { await scheduler.reschedule(loggedToday: loggedToday) } }
            }
            .onChange(of: loggedToday) { old, new in
                Task {
                    await scheduler.reschedule(loggedToday: new)
                    if new.count > old.count { await askAfterFirstMeal() }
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
    func mealReminders(_ scheduler: ReminderScheduler, loggedToday: [Date]) -> some View {
        modifier(MealRemindersModifier(scheduler: scheduler, loggedToday: loggedToday))
    }
}
