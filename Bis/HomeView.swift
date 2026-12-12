import SwiftUI

/// The home screen: Bis in the middle, today's meals and one button.
struct HomeView: View {
    @State private var tracker: MealTracker
    @State private var isEating = false
    @State private var eatingTask: Task<Void, Never>?
    @Environment(\.scenePhase) private var scenePhase

    /// How long Bis shows the eating pose after a tap.
    static let eatingDuration: Duration = .seconds(1.2)

    init(tracker: MealTracker = MealTracker()) {
        _tracker = State(initialValue: tracker)
    }

    var body: some View {
        TimelineView(.everyMinute) { timeline in
            screen(for: Self.dayPart(at: timeline.date))
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { tracker.refresh() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
            tracker.refresh()
        }
    }

    private func screen(for part: DayPart) -> some View {
        ZStack {
            DayScene(part: part)

            GlassEffectContainer(spacing: 20) {
                VStack(spacing: 20) {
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

    /// The part of the day to draw. Debug builds accept `-BisDayPart morning|noon|night`
    /// as a launch argument so each scene can be checked without changing the clock.
    static func dayPart(at date: Date) -> DayPart {
        #if DEBUG
        if let forced = UserDefaults.standard.string(forKey: "BisDayPart").flatMap(DayPart.init(rawValue:)) {
            return forced
        }
        #endif
        return DayPart(date: date)
    }

    private var pose: Pose { isEating ? .eating : Pose(mood: tracker.mood) }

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
        withAnimation { tracker.logMeal() }
        isEating = true
        eatingTask?.cancel()
        eatingTask = Task {
            try? await Task.sleep(for: Self.eatingDuration)
            guard !Task.isCancelled else { return }
            isEating = false
        }
    }
}

/// What Bis shows on screen: a pose and what Bis says.
enum Pose: Equatable {
    case eating, hungry, happy, full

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
        }
    }

    var line: String {
        switch self {
        case .eating: "Yum! Thanks 💛"
        case .hungry: "I'm a little hungry 🥺"
        case .happy: "That hit the spot 😊"
        case .full: "All my meals. I'm so full 😌"
        }
    }

    var accessibilityLabel: String {
        switch self {
        case .eating: "Bis is eating"
        case .hungry: "Bis is hungry"
        case .happy: "Bis is happy"
        case .full: "Bis is full"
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

extension Color {
    static let ink = Color(red: 0.114, green: 0.106, blue: 0.125)
    static let bisOrange = Color(red: 1.0, green: 0.42, blue: 0.27)
}

#Preview("Hungry") {
    HomeView(tracker: MealTracker(defaults: UserDefaults(suiteName: "preview-hungry-\(UUID().uuidString)")!))
}
