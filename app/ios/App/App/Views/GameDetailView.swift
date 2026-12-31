import SwiftUI

/// One game: its record, the spread of its results, every past day, and a way to open it.
struct GameDetailView: View {
    @ObservedObject var model: HubModel
    let id: String
    @EnvironmentObject private var nav: HubNav
    @Environment(\.hubLayout) private var layout
    @State private var sharing: String?

    var body: some View {
        let g = model.game(id)
        let s = model.history.stats(for: id, today: model.today)
        let results = model.history.results(for: id)
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 14) {
                    GameIcon(game: g, size: 56)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(g.name).font(.system(size: 28, weight: .heavy))
                        if let line = tagline { Text(line).font(.subheadline).foregroundStyle(Theme.muted) }
                    }
                }
                HStack(spacing: 8) {
                    StatTile(value: "\(s.played)", label: "played")
                    StatTile(value: "\(s.winPercent)%", label: "solved")
                    StatTile(value: "\(s.current)", label: "streak")
                    StatTile(value: "\(s.best)", label: "best")
                }
                if let max = s.maxTries, s.played > 0 { triesChart(s, max: max) }
                HStack(spacing: 8) {
                    Button { model.open(id) } label: { Label("Open \(g.name)", systemImage: "play.fill").frame(maxWidth: .infinity) }
                        .buttonStyle(.borderedProminent).tint(Theme.violet).controlSize(.large)
                        .accessibilityIdentifier("detail-open")
                    Button {
                        // Beside the list, stay on this game when taking it off changes what's first in the list.
                        if layout.twoPanes, nav.tab == .today { nav.choose(.game(id), in: .today) }
                        if model.onShelf(id) { model.remove(id); model.toast = "\(g.name) is off your shelf." }
                        else { model.add(id); model.toast = "\(g.name) is on your shelf." }
                    } label: {
                        Label(model.onShelf(id) ? "On shelf" : "Add", systemImage: model.onShelf(id) ? "checkmark" : "plus")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered).controlSize(.large)
                    .accessibilityIdentifier("detail-shelf")
                }
                Text("Recent").font(.headline).padding(.top, 4)
                if results.isEmpty {
                    Text(Original.find(id)?.hasApp == true
                         ? "Play \(g.name) on this \(Device.name) and its results appear here by themselves."
                         : "Paste \(g.name)'s share text on Today to log a result.")
                        .font(.subheadline).foregroundStyle(Theme.muted)
                }
                if layout.twoPanes {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 240), spacing: 24, alignment: .top)], spacing: 0) {
                        ForEach(results.prefix(60)) { r in
                            VStack(spacing: 0) { row(r); Divider().overlay(Theme.line) }
                        }
                    }
                } else {
                    VStack(spacing: 0) {
                        ForEach(results.prefix(60)) { r in
                            row(r)
                            Divider().overlay(Theme.line)
                        }
                    }
                }
            }
            .padding(layout.twoPanes ? 20 : 16)
            .reading(layout.detailContentMax)
        }
        .background(Theme.ink)
        .navigationTitle(g.name)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: Binding(get: { sharing.map { ShareText(text: $0) } }, set: { sharing = $0?.text })) { s in
            ShareSheet(items: [s.text]).presentationDetents([.medium, .large]).modifier(HoldsKeys())
        }
        .accessibilityIdentifier("detail-\(id)")
    }

    private var tagline: String? {
        if let c = model.catalog.first(where: { $0.id == id }) {
            return c.description ?? [c.publisher.map { $0.uppercased() == "NYT" ? "The New York Times" : $0.capitalized }, c.category].compactMap { $0 }.joined(separator: " · ")
        }
        return nil
    }

    private func triesChart(_ s: GameStats, max: Int) -> some View {
        let top = Swift.max(1, (s.tries.values.max() ?? 0), s.misses)
        let modal = s.tries.max { $0.value < $1.value }?.key
        return VStack(alignment: .leading, spacing: 5) {
            Text("Tries to solve").font(.headline)
            ForEach(1...max, id: \.self) { n in bar("\(n)", s.tries[n] ?? 0, top, n == modal ? Theme.violet : Theme.violet.opacity(0.5)) }
            bar("✗", s.misses, top, Theme.bad.opacity(0.6))
        }
        .accessibilityElement(children: .combine)
    }

    private func bar(_ label: String, _ n: Int, _ top: Int, _ color: Color) -> some View {
        HStack(spacing: 8) {
            Text(label).font(.caption.monospacedDigit()).frame(width: 14)
            GeometryReader { geo in
                RoundedRectangle(cornerRadius: 4).fill(color)
                    .frame(width: Swift.max(22, geo.size.width * CGFloat(n) / CGFloat(top)))
                    .overlay(alignment: .trailing) { Text("\(n)").font(.caption2.bold()).padding(.trailing, 5) }
            }
            .frame(height: 17)
        }
    }

    private func row(_ r: ShelfResult) -> some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 3) {
                Text(r.day.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
                     + (r.puzzleNumber.map { " · #\($0)" } ?? "") + (r.mode.map { " · \($0.replacingOccurrences(of: " daily", with: ""))" } ?? ""))
                    .font(.subheadline.weight(.semibold))
                Text(r.summary).font(.footnote).foregroundStyle(Theme.muted)
                if let grid = r.grid, grid.count <= 80 { Text(grid).font(.system(size: 12)) }
            }
            Spacer()
            Image(systemName: r.won ? "checkmark" : "xmark").foregroundStyle(r.won ? Theme.good : Theme.bad).font(.subheadline.bold())
        }
        .padding(.vertical, 9)
        .contentShape(Rectangle())
        .contextMenu {
            if let t = r.shareText { Button { sharing = t } label: { Label("Share this result", systemImage: "square.and.arrow.up") } }
            if r.source == "paste" {
                Button(role: .destructive) { model.deletePasted(r) } label: { Label("Delete this paste", systemImage: "trash") }
            }
        }
    }
}

struct ShareText: Identifiable { var id: String { text }; let text: String }
