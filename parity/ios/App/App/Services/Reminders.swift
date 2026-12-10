import Foundation
import UserNotifications

/// The daily "Parity is ready" reminder. Set on the phone itself: no server, no push key. Each day is its own
/// notification for the next two weeks, so a day already played is simply left out. Opening or finishing the app
/// schedules them again.
@MainActor
final class Reminders: ObservableObject {
    static let shared = Reminders()
    private let prefix = "parity.daily."
    private let defaults = UserDefaults.standard

    @Published var enabled: Bool { didSet { defaults.set(enabled, forKey: "parityReminder") } }
    @Published var hour: Int { didSet { defaults.set(hour, forKey: "parityReminderHour") } }
    @Published var minute: Int { didSet { defaults.set(minute, forKey: "parityReminderMinute") } }
    /// Whether the player has been asked once (after their first win).
    @Published var asked: Bool { didSet { defaults.set(asked, forKey: "parityReminderAsked") } }

    private init() {
        enabled = defaults.bool(forKey: "parityReminder")
        hour = defaults.object(forKey: "parityReminderHour") as? Int ?? 8
        minute = defaults.object(forKey: "parityReminderMinute") as? Int ?? 0
        asked = defaults.bool(forKey: "parityReminderAsked")
    }

    var time: Date {
        get { Calendar.current.date(from: DateComponents(hour: hour, minute: minute)) ?? Date() }
        set {
            let c = Calendar.current.dateComponents([.hour, .minute], from: newValue)
            hour = c.hour ?? 8; minute = c.minute ?? 0
        }
    }

    /// Turns the reminder on, asking iOS for permission the first time. Returns whether it's on.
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

    /// Schedules the next 14 days. `playedToday` leaves today out; `streak` is mentioned in the first one.
    func reschedule(playedToday: Bool, streak: Int, now: Date = Date()) async {
        await clear()
        guard enabled else { return }
        let center = UNUserNotificationCenter.current()
        let cal = Calendar.current
        var first = true
        for offset in 0..<14 {
            let day = DayKey(now).adding(days: offset)
            guard let fire = cal.date(from: DateComponents(year: day.year, month: day.month, day: day.day,
                                                           hour: hour, minute: minute)),
                  fire > now, !(offset == 0 && playedToday) else { continue }
            let content = UNMutableNotificationContent()
            content.title = "Parity #\(Daily.number(for: day)) is ready"
            let liveStreak = offset <= 1 ? streak : 0
            content.body = first && liveStreak > 0
                ? "Your \(liveStreak)-day streak is on the line. 🔥"
                : "Today’s Easy board is \(Daily.par(day, .easy)) moves at best. Can you match par?"
            content.sound = .default
            first = false
            let trigger = UNCalendarNotificationTrigger(
                dateMatching: cal.dateComponents([.year, .month, .day, .hour, .minute], from: fire), repeats: false)
            try? await center.add(UNNotificationRequest(identifier: prefix + day.description, content: content, trigger: trigger))
        }
    }
}
