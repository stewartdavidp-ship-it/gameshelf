import Foundation
import UserNotifications

/// The evening reminder: "Rungs and Word Boxing are still on today's shelf." Set on the phone, no server. One
/// notification a day for the next two weeks; today's is left out once the shelf is done, and names what's left.
/// Opening Game Shelf schedules them again with what it knows then.
@MainActor
final class Reminders: ObservableObject {
    static let shared = Reminders()
    private let prefix = "gameshelf.evening."
    private let defaults = UserDefaults.standard

    @Published var enabled: Bool { didSet { defaults.set(enabled, forKey: "reminder") } }
    @Published var hour: Int { didSet { defaults.set(hour, forKey: "reminderHour") } }
    @Published var minute: Int { didSet { defaults.set(minute, forKey: "reminderMinute") } }
    /// Asked once, after the first result arrives. Never at launch.
    @Published var asked: Bool { didSet { defaults.set(asked, forKey: "reminderAsked") } }

    private init() {
        enabled = defaults.bool(forKey: "reminder")
        hour = defaults.object(forKey: "reminderHour") as? Int ?? 19
        minute = defaults.object(forKey: "reminderMinute") as? Int ?? 30
        asked = defaults.bool(forKey: "reminderAsked")
    }

    var time: Date {
        get { Calendar.current.date(from: DateComponents(hour: hour, minute: minute)) ?? Date() }
        set {
            let c = Calendar.current.dateComponents([.hour, .minute], from: newValue)
            hour = c.hour ?? 19; minute = c.minute ?? 30
        }
    }

    /// Turns the reminder on, asking iOS the first time. Returns whether it's on.
    func turnOn() async -> Bool {
        asked = true
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        var allowed = settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional
        if settings.authorizationStatus == .notDetermined {
            allowed = (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        }
        enabled = allowed
        return allowed
    }

    func turnOff() {
        enabled = false
        Task { await clear() }
    }

    private func clear() async {
        let center = UNUserNotificationCenter.current()
        let ids = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(prefix) }
        center.removePendingNotificationRequests(withIdentifiers: ids)
    }

    /// The text for one day's reminder. `left` names what's unplayed (today only; later days aren't known yet).
    static func message(left: [String], streak: Int) -> (title: String, body: String) {
        let title = "Game Shelf"
        let streakText = streak > 1 ? " Your streak is \(streak) days." : ""
        switch left.count {
        case 0: return (title, "Today's games are ready.\(streakText)")
        case 1: return (title, "\(left[0]) is still on today's shelf.\(streakText)")
        case 2: return (title, "\(left[0]) and \(left[1]) are still on today's shelf.\(streakText)")
        default: return (title, "\(left.count) games are still on today's shelf.\(streakText)")
        }
    }

    /// Schedules the next 14 evenings. Today's is skipped when nothing is left.
    func reschedule(leftToday: [String], streak: Int, now: Date = Date()) async {
        await clear()
        guard enabled else { return }
        let center = UNUserNotificationCenter.current()
        let cal = Calendar.current
        for offset in 0..<14 {
            let day = DayKey(now).adding(days: offset)
            guard let fire = cal.date(from: DateComponents(year: day.year, month: day.month, day: day.day, hour: hour, minute: minute)),
                  fire > now, !(offset == 0 && leftToday.isEmpty) else { continue }
            let text = Self.message(left: offset == 0 ? leftToday : [], streak: offset <= 1 ? streak : 0)
            let content = UNMutableNotificationContent()
            content.title = text.title
            content.body = text.body
            content.sound = .default
            let trigger = UNCalendarNotificationTrigger(
                dateMatching: cal.dateComponents([.year, .month, .day, .hour, .minute], from: fire), repeats: false)
            try? await center.add(UNNotificationRequest(identifier: prefix + day.description, content: content, trigger: trigger))
        }
    }
}
