import SwiftUI
import WidgetKit

/// What a widget shows at one moment: today's meals and the goal.
struct MealsEntry: TimelineEntry {
    let date: Date
    let mealsToday: Int
    let goal: Int

    var pose: Pose { Pose(mood: Mood(meals: mealsToday, goal: goal)) }
}

/// Reads today's meals from the App Group the app writes to.
///
/// The app reloads the widgets after each meal. The timeline also holds an
/// entry for local midnight, so Bis gets hungry again when the day starts over.
struct MealsProvider: TimelineProvider {
    var defaults: UserDefaults = .bisShared
    var calendar: Calendar = .autoupdatingCurrent

    func placeholder(in context: Context) -> MealsEntry {
        MealsEntry(date: .now, mealsToday: 1, goal: MealTracker.defaultGoal)
    }

    func getSnapshot(in context: Context, completion: @escaping (MealsEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : entry(at: .now))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<MealsEntry>) -> Void) {
        completion(timeline(from: .now))
    }

    /// Now, then local midnight, when the count starts again from zero.
    func timeline(from now: Date) -> Timeline<MealsEntry> {
        let midnight = calendar.nextDate(
            after: now, matching: DateComponents(hour: 0, minute: 0), matchingPolicy: .nextTime
        ) ?? now.addingTimeInterval(24 * 60 * 60)
        return Timeline(entries: [entry(at: now), entry(at: midnight)], policy: .atEnd)
    }

    func entry(at date: Date) -> MealsEntry {
        let tracker = MealTracker(defaults: defaults, calendar: calendar, now: { date })
        return MealsEntry(date: date, mealsToday: tracker.mealsToday, goal: tracker.goal)
    }
}

/// Bis on the home screen and the lock screen.
struct BisWidget: Widget {
    static let kind = "BisWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: Self.kind, provider: MealsProvider()) { entry in
            BisWidgetView(entry: entry)
        }
        .configurationDisplayName(String(localized: "Bis"))
        .description(String(localized: "See how Bis feels and how many meals you've had today."))
        .supportedFamilies([.systemSmall, .accessoryCircular, .accessoryRectangular])
    }
}

struct BisWidgetView: View {
    let entry: MealsEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        switch family {
        case .accessoryCircular: circular
        case .accessoryRectangular: rectangular
        default: small
        }
    }

    private var count: Text {
        Text("\(entry.mealsToday) of \(entry.goal)")
    }

    private var bis: some View {
        Image(entry.pose.imageName)
            .resizable()
            .scaledToFit()
            .accessibilityLabel(entry.pose.accessibilityLabel)
    }

    /// Home screen: Bis in the middle, today's count underneath.
    private var small: some View {
        VStack(spacing: 4) {
            bis
                .shadow(color: .black.opacity(0.12), radius: 6, y: 4)
            count
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(Color.widgetInk)
                .contentTransition(.numericText())
        }
        .containerBackground(Color.widgetPage, for: .widget)
    }

    /// Lock screen ring: fills as you eat, with Bis inside.
    private var circular: some View {
        Gauge(value: Double(min(entry.mealsToday, entry.goal)), in: 0...Double(entry.goal)) {
            count
        } currentValueLabel: {
            bis
                .padding(2)
                .widgetAccentable()
        }
        .gaugeStyle(.accessoryCircularCapacity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(entry.pose.accessibilityLabel), \(entry.mealsToday) of \(entry.goal) meals"))
        .containerBackground(.clear, for: .widget)
    }

    /// Lock screen row: Bis, today's count and a word on how it's going.
    private var rectangular: some View {
        HStack(spacing: 8) {
            bis
                .widgetAccentable()
            VStack(alignment: .leading, spacing: 0) {
                count
                    .font(.headline)
                Text(caption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
        .containerBackground(.clear, for: .widget)
    }

    private var caption: String {
        switch Mood(meals: entry.mealsToday, goal: entry.goal) {
        case .hungry: String(localized: "Bis is hungry")
        case .happy: String(localized: "meals today")
        case .full: String(localized: "Bis is full")
        }
    }
}

private extension Color {
    // The app's page and ink colors, so the widget matches the home screen.
    static let widgetPage = Color(red: 0.984, green: 0.914, blue: 0.843)
    static let widgetInk = Color(red: 0.114, green: 0.106, blue: 0.125)
}

#Preview("Small", as: .systemSmall) {
    BisWidget()
} timeline: {
    MealsEntry(date: .now, mealsToday: 0, goal: 3)
    MealsEntry(date: .now, mealsToday: 1, goal: 3)
    MealsEntry(date: .now, mealsToday: 3, goal: 3)
}

#Preview("Circular", as: .accessoryCircular) {
    BisWidget()
} timeline: {
    MealsEntry(date: .now, mealsToday: 1, goal: 3)
}

#Preview("Rectangular", as: .accessoryRectangular) {
    BisWidget()
} timeline: {
    MealsEntry(date: .now, mealsToday: 2, goal: 3)
}
