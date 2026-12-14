import SwiftUI

/// First launch: meet Bis, pick meals a day, pick reminder times, then allow notifications.
///
/// Choices stay a draft until the end, then go into `BisSettings` and the meal
/// reminders at once. Skip saves only the meal count and leaves the reminders alone.
struct OnboardingView: View {
    let settings: BisSettings
    let reminders: ReminderScheduler

    enum Step: Int, CaseIterable {
        case hello, meals, times
    }

    @State private var step: Step = .hello
    @State private var meals: Int
    @State private var times: [Meal: MealTime]
    @State private var isFinishing = false

    init(settings: BisSettings, reminders: ReminderScheduler = ReminderScheduler()) {
        self.settings = settings
        self.reminders = reminders
        _meals = State(initialValue: settings.mealsPerDay)
        _times = State(initialValue: Dictionary(uniqueKeysWithValues: Meal.allCases.map { ($0, reminders.settings.time(for: $0)) }))
    }

    var body: some View {
        ZStack {
            DayScene(part: .morning)

            VStack(spacing: 20) {
                topBar
                Spacer(minLength: 0)
                Group {
                    switch step {
                    case .hello: hello
                    case .meals: mealsPicker
                    case .times: timesPicker
                    }
                }
                .transition(.asymmetric(
                    insertion: .move(edge: .trailing).combined(with: .opacity),
                    removal: .move(edge: .leading).combined(with: .opacity)
                ))
                Spacer(minLength: 0)
                pageDots
                primaryButton
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 12)
        }
        .foregroundStyle(Color.ink)
    }

    // MARK: Screens

    private var hello: some View {
        VStack(spacing: 16) {
            bis("oni-wave", label: "Bis is waving hello")
            Text("Hi, I'm Bis!")
                .font(.largeTitle.bold())
            Text("I'm a little onigiri. I'll remind you to eat, gently.")
                .font(.title3)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
        }
    }

    private var mealsPicker: some View {
        VStack(spacing: 16) {
            bis("oni-hungry", label: "Bis is thinking about food", size: 200)
            Text("How many meals a day?")
                .font(.title.bold())
                .multilineTextAlignment(.center)
            HStack(spacing: 12) {
                ForEach(BisSettings.mealsPerDayOptions, id: \.self) { option in
                    mealOption(option)
                }
            }
        }
    }

    private func mealOption(_ option: Int) -> some View {
        let isSelected = option == meals
        return Button {
            withAnimation(.spring(duration: 0.3)) {
                meals = option
            }
        } label: {
            VStack(spacing: 4) {
                Text(option, format: .number)
                    .font(.system(size: 34, weight: .bold))
                Text(String(repeating: "🍙", count: option))
                    .font(.caption)
            }
            .frame(maxWidth: .infinity, minHeight: 96)
            .foregroundStyle(isSelected ? .white : Color.ink)
            .background(
                isSelected ? AnyShapeStyle(Color.bisOrange) : AnyShapeStyle(.thinMaterial),
                in: .rect(cornerRadius: 24)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("\(option) meals a day"))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var timesPicker: some View {
        VStack(spacing: 16) {
            bis("oni-cheer", label: "Bis is cheering", size: 160)
            Text("When should I remind you?")
                .font(.title.bold())
                .multilineTextAlignment(.center)
            if meals > Meal.allCases.count {
                Text("I'll remind you for your 3 main meals.")
                    .font(.callout)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
            }
            VStack(spacing: 0) {
                ForEach(BisSettings.remindedMeals(for: meals)) { meal in
                    if meal != .breakfast { Divider().padding(.leading, 18) }
                    DatePicker(
                        meal.name,
                        selection: timeBinding(for: meal),
                        displayedComponents: .hourAndMinute
                    )
                    .font(.headline)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 8)
                }
            }
            .padding(.vertical, 6)
            .glassEffect(.regular, in: .rect(cornerRadius: 24))
        }
    }

    // MARK: Pieces

    private func bis(_ imageName: String, label: LocalizedStringKey, size: CGFloat = 260) -> some View {
        Image(imageName)
            .resizable()
            .scaledToFit()
            .frame(maxWidth: size, maxHeight: size)
            .shadow(color: .black.opacity(0.15), radius: 14, y: 12)
            .accessibilityLabel(Text(label))
    }

    private var topBar: some View {
        HStack {
            Spacer()
            Button("Skip", action: skip)
                .font(.body.weight(.semibold))
                .foregroundStyle(.secondary)
                .disabled(isFinishing)
        }
        .frame(minHeight: 44)
    }

    private var pageDots: some View {
        HStack(spacing: 8) {
            ForEach(Step.allCases, id: \.self) { item in
                Capsule()
                    .fill(item == step ? Color.bisOrange : Color.ink.opacity(0.2))
                    .frame(width: item == step ? 22 : 8, height: 8)
            }
        }
        .animation(.spring(duration: 0.3), value: step)
        .accessibilityHidden(true)
    }

    private var primaryButton: some View {
        Button(action: next) {
            Text(primaryTitle)
                .font(.title3.bold())
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: 60)
        }
        .buttonStyle(.glassProminent)
        .buttonBorderShape(.capsule)
        .tint(Color.bisOrange)
        .disabled(isFinishing)
    }

    private var primaryTitle: LocalizedStringKey {
        switch step {
        case .hello: "Hi Bis 👋"
        case .meals: "Next"
        case .times: "Remind me"
        }
    }

    // MARK: Actions

    private func next() {
        switch step {
        case .hello: withAnimation(.spring(duration: 0.4)) { step = .meals }
        case .meals: withAnimation(.spring(duration: 0.4)) { step = .times }
        case .times: finish()
        }
    }

    /// Last screen: ask for notifications, then save and go home.
    private func finish() {
        isFinishing = true
        Task {
            // Also tells the meal reminders not to ask a second time.
            await reminders.requestPermission()
            withAnimation {
                settings.completeOnboarding(mealsPerDay: meals, reminderTimes: times, reminders: reminders.settings)
            }
        }
    }

    /// Skip keeps the meal count picked so far, leaves the reminders as they are, and never asks again.
    private func skip() {
        withAnimation { settings.completeOnboarding(mealsPerDay: meals) }
    }

    private func timeBinding(for meal: Meal) -> Binding<Date> {
        Binding {
            let time = times[meal] ?? meal.defaultTime
            return Calendar.current.date(bySettingHour: time.hour, minute: time.minute, second: 0, of: .now) ?? .now
        } set: { date in
            let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
            times[meal] = MealTime(hour: parts.hour ?? 0, minute: parts.minute ?? 0)
        }
    }
}

#Preview {
    OnboardingView(settings: BisSettings(defaults: UserDefaults(suiteName: "preview-onboarding-\(UUID().uuidString)")!))
}
