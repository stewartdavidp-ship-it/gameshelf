import SwiftUI

/// Every earlier daily puzzle, by month, colored by how you did. Tap a day to play it as practice (the website's
/// practice calendar). Practice never touches the streak, the stats or Game Center.
struct PastClimbsView: View {
    @ObservedObject var model: GameModel
    @ObservedObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var month: DayKey
    @State private var picked: DayKey?

    private let first = PuzzleBook.shared.firstPracticeDay
    private let today = GameModel.startDay

    init(model: GameModel, store: Store) {
        self.model = model
        self.store = store
        let t = GameModel.startDay
        _month = State(initialValue: DayKey(year: t.year, month: t.month, day: 1))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    calendar
                    legend
                    if let d = picked { pickedCard(d) }
                }
                .padding(18)
            }
            .background(NightBackground())
            .navigationTitle("Past climbs")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.keyboardShortcut(.cancelAction).accessibilityIdentifier("past-done") } }
        }
    }

    private var monthTitle: String {
        let f = DateFormatter(); f.dateFormat = "LLLL yyyy"
        return f.string(from: month.date())
    }

    private var canGoBack: Bool { month > DayKey(year: first.year, month: first.month, day: 1) }
    private var canGoForward: Bool { month < DayKey(year: today.year, month: today.month, day: 1) }

    private var calendar: some View {
        VStack(spacing: 10) {
            HStack {
                Button { shift(-1) } label: { Image(systemName: "chevron.left").frame(width: 36, height: 32) }
                    .disabled(!canGoBack).accessibilityIdentifier("past-prev").accessibilityLabel("Previous month")
                Spacer()
                Text(monthTitle).font(.system(size: 16, weight: .bold)).foregroundStyle(Theme.cream)
                    .accessibilityIdentifier("past-month")
                Spacer()
                Button { shift(1) } label: { Image(systemName: "chevron.right").frame(width: 36, height: 32) }
                    .disabled(!canGoForward).accessibilityIdentifier("past-next").accessibilityLabel("Next month")
            }
            .foregroundStyle(Theme.gold)
            let cols = Array(repeating: GridItem(.flexible(), spacing: 5), count: 7)
            LazyVGrid(columns: cols, spacing: 5) {
                ForEach(Array(["S", "M", "T", "W", "T", "F", "S"].enumerated()), id: \.offset) { _, d in
                    Text(d).font(.system(size: 10.5, weight: .bold)).foregroundStyle(Theme.muted)
                }
                ForEach(0..<leadingBlanks, id: \.self) { _ in Color.clear.frame(height: 38) }
                ForEach(daysInMonth, id: \.self) { d in dayCell(d) }
            }
        }
        .padding(12).card()
    }

    private var leadingBlanks: Int { Calendar.current.component(.weekday, from: month.date()) - 1 }

    private var daysInMonth: [DayKey] {
        let n = Calendar.current.range(of: .day, in: .month, for: month.date())?.count ?? 30
        return (1...n).map { DayKey(year: month.year, month: month.month, day: $0) }
    }

    private func result(_ d: DayKey) -> DayResult? {
        store.stats.history[d.description] ?? store.practiceStats.history[d.description]
    }

    @ViewBuilder private func dayCell(_ d: DayKey) -> some View {
        let playable = d >= first && d < today
        let r = result(d)
        let isToday = d == today
        Button { if playable { picked = d; Haptics.shared.select() } else if isToday { model.backToToday(); dismiss() } } label: {
            Text("\(d.day)")
                .font(.system(size: 13.5, weight: .semibold))
                .frame(maxWidth: .infinity, minHeight: 38)
                .foregroundStyle(r == nil ? (playable || isToday ? Theme.cream.opacity(0.85) : Theme.muted.opacity(0.35))
                                 : (r!.won ? Theme.goodText : Theme.badText))
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(r == nil ? Color.white.opacity(playable ? 0.05 : 0) : (r!.won ? Theme.good.opacity(0.4) : Theme.bad.opacity(0.45))))
                .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(isToday ? Theme.gold : (picked == d ? Theme.cream : .clear), lineWidth: 2))
        }
        .disabled(!(playable || isToday))
        .accessibilityLabel("\(monthTitle) \(d.day)" + (r.map { $0.won ? ", climbed" : ", missed" } ?? ""))
        .accessibilityIdentifier("day-\(d.description)")
    }

    private var legend: some View {
        HStack(spacing: 14) {
            key(Theme.good.opacity(0.4), "Climbed")
            key(Theme.bad.opacity(0.45), "Missed")
            key(Color.white.opacity(0.05), "Not played")
        }
        .font(.system(size: 12)).foregroundStyle(Theme.muted)
    }

    private func key(_ c: Color, _ t: String) -> some View {
        HStack(spacing: 5) { RoundedRectangle(cornerRadius: 3).fill(c).frame(width: 12, height: 12); Text(t) }
    }

    private func pickedCard(_ d: DayKey) -> some View {
        let n = Schedule.number(for: d)
        let f = DateFormatter(); f.dateStyle = .medium
        return VStack(alignment: .leading, spacing: 10) {
            Text("Rungs #\(n) · \(f.string(from: d.date()))").font(.system(size: 16, weight: .bold)).foregroundStyle(Theme.cream)
            if let r = result(d) {
                Text(r.won ? "You climbed it in \(r.tries)." : "You missed this one.").font(.system(size: 14)).foregroundStyle(Theme.muted)
            }
            GoldButton(title: "Play as practice", symbol: "play.fill") { model.startPractice(d); dismiss() }
                .accessibilityIdentifier("start-practice")
            Text("Practice doesn't change your streak, stats or leaderboards.").font(.system(size: 12)).foregroundStyle(Theme.muted)
        }
        .padding(16).card()
    }

    private func shift(_ by: Int) {
        let d = Calendar.current.date(byAdding: .month, value: by, to: month.date())!
        month = DayKey(d)
        month = DayKey(year: month.year, month: month.month, day: 1)
        picked = nil
        Haptics.shared.select()
    }
}
