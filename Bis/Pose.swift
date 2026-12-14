import Foundation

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
        case .eating: String(localized: "Yum! Thanks 💛")
        case .hungry: String(localized: "I'm a little hungry 🥺")
        case .happy: String(localized: "That hit the spot 😊")
        case .full: String(localized: "All my meals. I'm so full 😌")
        case .cheering: String(localized: "We did it! A full day 🎉")
        }
    }

    var accessibilityLabel: String {
        switch self {
        case .eating: String(localized: "Bis is eating")
        case .hungry: String(localized: "Bis is hungry")
        case .happy: String(localized: "Bis is happy")
        case .full: String(localized: "Bis is full")
        case .cheering: String(localized: "Bis is cheering")
        }
    }
}
