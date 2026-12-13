import SwiftUI

/// The home screen: the streak chip, Bis in the middle, today's meals and one button.
struct HomeView: View {
    @State private var tracker: MealTracker
    @State private var reminders: ReminderScheduler
    @State private var reaction: Pose?
    @State private var reactionTask: Task<Void, Never>?
    @State private var celebrations = 0
    @State private var showsWeek = false
    @Environment(\.scenePhase) private var scenePhase

    /// How long Bis shows the eating pose after a tap.
    static let eatingDuration: Duration = .seconds(1.2)

    /// How long Bis cheers after the day's last meal.
    static let cheerDuration: Duration = .seconds(2.4)

    init(tracker: MealTracker = MealTracker(), reminders: ReminderScheduler = ReminderScheduler()) {
        _tracker = State(initialValue: tracker)
        _reminders = State(initialValue: reminders)
    }

    var body: some View {
        TimelineView(.everyMinute) { timeline in
            screen(for: DayPart(date: timeline.date))
        }
        .mealReminders(reminders, loggedToday: tracker.mealTimesToday)
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { tracker.refresh() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
            tracker.refresh()
        }
        .sheet(isPresented: $showsWeek) {
            WeekView(days: tracker.week, streak: tracker.streak)
                .presentationDetents([.height(300)])
                .presentationDragIndicator(.visible)
        }
        .sensoryFeedback(.success, trigger: celebrations)
    }

    private func screen(for part: DayPart) -> some View {
        ZStack {
            DayScene(part: part)

            GlassEffectContainer(spacing: 8) {
                VStack(spacing: 20) {
                    streakChip
                    Spacer(minLength: 0)
                    character
                    Spacer(minLength: 0)
                    mealsCard
                    eatButton
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 12)
            }
        }
        .foregroundStyle(part.isDark ? Color.white : Color.ink)
        .environment(\.colorScheme, part.isDark ? .dark : .light)
        .animation(.easeInOut(duration: 1.2), value: part)
    }

    private var pose: Pose { reaction ?? Pose(mood: tracker.mood) }

    private var streakChip: some View {
        Button { showsWeek = true } label: {
            StreakLabel(days: tracker.streak)
                .font(.subheadline.bold())
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .glassEffect(.regular.interactive(), in: .capsule)
        }
        .buttonStyle(.plain)
        .accessibilityHint(Text("Shows my week"))
        .padding(.top, 8)
    }

    private var character: some View {
        VStack(spacing: 8) {
            Text(pose.line)
                .font(.headline)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .glassEffect(.regular, in: .rect(cornerRadius: 20))
                .contentTransition(.opacity)

            Image(pose.imageName)
                .resizable()
                .scaledToFit()
                .frame(maxWidth: 300, maxHeight: 300)
                .shadow(color: .black.opacity(0.15), radius: 14, y: 12)
                .keyframeAnimator(initialValue: 1.0, trigger: celebrations) { view, scale in
                    view.scaleEffect(scale)
                } keyframes: { _ in
                    SpringKeyframe(1.12, duration: 0.25)
                    SpringKeyframe(1.0, duration: 0.5)
                }
                .accessibilityLabel(pose.accessibilityLabel)
        }
        .animation(.spring(duration: 0.35), value: pose)
    }

    private var mealsCard: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(tracker.mealsToday) of \(tracker.goal)")
                    .font(.system(size: 30, weight: .bold))
                    .contentTransition(.numericText())
                Text(cardCaption)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            MealDots(filled: tracker.mealsToday, total: tracker.goal)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
        .glassEffect(.regular, in: .rect(cornerRadius: 30))
        .accessibilityElement(children: .combine)
    }

    private var cardCaption: String {
        let left = tracker.goal - tracker.mealsToday
        switch tracker.mood {
        case .hungry, .full: return "meals today"
        case .happy: return left == 1 ? "one more and I'm full" : "\(left) more and I'm full"
        }
    }

    private var eatButton: some View {
        Button(action: eat) {
            Text("I ate something 🍽")
                .font(.title3.bold())
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: 60)
        }
        .buttonStyle(.glassProminent)
        .buttonBorderShape(.capsule)
        .tint(Color.bisOrange)
    }

    private func eat() {
        let completesDay = withAnimation { tracker.logMeal() }
        if completesDay { celebrations += 1 }
        show(completesDay ? .cheering : .eating, for: completesDay ? Self.cheerDuration : Self.eatingDuration)
    }

    /// Shows a short pose, then goes back to Bis's mood.
    private func show(_ pose: Pose, for duration: Duration) {
        reaction = pose
        reactionTask?.cancel()
        reactionTask = Task {
            try? await Task.sleep(for: duration)
            guard !Task.isCancelled else { return }
            reaction = nil
        }
    }
}

/// What Bis shows on screen: a pose and what Bis says.
enum Pose: Equatable {
    case eating, hungry, happy, full
    /// The day's last meal was just logged.
    case cheering

    init(mood: Mood) {
        switch mood {
        case .hungry: self = .hungry
        case .happy: self = .happy
        case .full: self = .full
        }
    }

    var imageName: String {
        switch self {
        case .eating: "oni-eat"
        case .hungry: "oni-hungry"
        case .happy: "oni-cheer"
        case .full: "oni-full"
        case .cheering: "oni-goal"
        }
    }

    var line: String {
        switch self {
        case .eating: "Yum! Thanks 💛"
        case .hungry: "I'm a little hungry 🥺"
        case .happy: "That hit the spot 😊"
        case .full: "All my meals. I'm so full 😌"
        case .cheering: "We did it! A full day 🎉"
        }
    }

    var accessibilityLabel: String {
        switch self {
        case .eating: "Bis is eating"
        case .hungry: "Bis is hungry"
        case .happy: "Bis is happy"
        case .full: "Bis is full"
        case .cheering: "Bis is cheering"
        }
    }
}

/// One dot per meal; done meals are filled.
struct MealDots: View {
    let filled: Int
    let total: Int

    var body: some View {
        HStack(spacing: 8) {
            ForEach(0..<total, id: \.self) { index in
                if index < filled {
                    Circle()
                        .fill(.white.opacity(0.9))
                        .overlay { Text("🍙").font(.system(size: 16)) }
                        .shadow(color: .black.opacity(0.12), radius: 4, y: 2)
                } else {
                    Circle()
                        .strokeBorder(.tertiary, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                }
            }
            .frame(width: 34, height: 34)
        }
        .accessibilityHidden(true)
    }
}

/// "🔥 6 days", with the right plural.
struct StreakLabel: View {
    let days: Int

    var body: some View {
        Text("🔥 ^[\(days) day](inflect: true)")
            .contentTransition(.numericText(value: Double(days)))
            .animation(.spring, value: days)
            .accessibilityLabel(Text("Streak: ^[\(days) day](inflect: true)"))
    }
}

/// "My week": the last seven days, a filled dot for each full day.
struct WeekView: View {
    let days: [WeekDay]
    let streak: Int

    var body: some View {
        VStack(spacing: 24) {
            VStack(spacing: 4) {
                Text("My week")
                    .font(.title2.bold())
                StreakLabel(days: streak)
                    .font(.headline)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 0) {
                ForEach(days) { day in
                    VStack(spacing: 10) {
                        Text(day.date, format: .dateTime.weekday(.narrow))
                            .font(.footnote.weight(day.isToday ? .bold : .medium))
                            .foregroundStyle(day.isToday ? .primary : .secondary)
                        DayDot(isComplete: day.isComplete)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(day.date, format: .dateTime.weekday(.wide)))
                    .accessibilityValue(day.isComplete ? Text("All meals") : Text("Not all meals"))
                }
            }

            Text("A dot fills when every meal of the day is logged.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 16)
        .padding(.top, 28)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

/// One day's dot: an onigiri when the day was full, a dashed ring when not.
struct DayDot: View {
    let isComplete: Bool

    var body: some View {
        Group {
            if isComplete {
                Circle()
                    .fill(Color.bisOrange)
                    .overlay { Text("🍙").font(.system(size: 18)) }
            } else {
                Circle()
                    .strokeBorder(Color.primary.opacity(0.3), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
            }
        }
        .frame(width: 38, height: 38)
    }
}

extension Color {
    static let ink = Color(red: 0.114, green: 0.106, blue: 0.125)
    static let bisOrange = Color(red: 1.0, green: 0.42, blue: 0.27)
}

#Preview("Hungry") {
    HomeView(tracker: MealTracker(defaults: UserDefaults(suiteName: "preview-hungry-\(UUID().uuidString)")!))
}
