import SwiftUI

/// Where every match starts: spar the computer, Pass & Play, or box online.
struct HomeView: View {
    @ObservedObject var store: Store
    @ObservedObject var account: OnlineAccount
    var onComputer: () -> Void
    var onPassPlay: () -> Void
    var onOnline: () -> Void
    var onMenu: () -> Void
    @Environment(\.gameLayout) private var layout

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                HStack {
                    Spacer()
                    Button(action: onMenu) {
                        Image(systemName: "line.3.horizontal").font(.system(size: 20, weight: .semibold)).foregroundStyle(Theme.ink)
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityIdentifier("menu")
                    .accessibilityLabel("Menu")
                }
                .padding(.horizontal, 10)
                if layout.wide { Spacer(minLength: 0) }

                VStack(spacing: 2) {
                    Text("🥊").font(.system(size: 64 * layout.textScale)).shadow(color: Theme.red.opacity(0.35), radius: 18, y: 6)
                    Text("WORD BOXING").font(Theme.title(38 * layout.textScale * layout.textScale)).tracking(3)
                        .foregroundStyle(LinearGradient(colors: [.white, Color(hex: 0xD9CFB8)], startPoint: .top, endPoint: .bottom))
                        .accessibilityIdentifier("home-title")
                    Text("FIVE LETTERS · THREE ROUNDS").font(Theme.label(13 * layout.textScale)).tracking(2).foregroundStyle(Theme.muted)
                }
                Ropes().padding(.vertical, 20)

                VStack(spacing: 12) {
                    ChoiceCard(icon: "🤖", title: "Spar the computer", detail: "\(store.level.name): \(store.level.blurb)",
                               tint: Theme.red, hot: true, id: "home-computer", action: onComputer)
                    ChoiceCard(icon: "📱", title: "Pass & Play", detail: "Two players, one \(AppInfo.device). Hold to reveal, so nobody peeks.",
                               tint: Theme.blue, id: "home-passplay", action: onPassPlay)
                    ChoiceCard(icon: "🌐", title: "Box online", detail: "Invite a friend with a code, or find a match. iPhone and web players meet here.",
                               tint: Theme.gold, chip: account.signedIn ? "\(account.profile.rating)" : nil, id: "home-online", action: onOnline)
                }
                .padding(.horizontal, 20)
                .readingWidth()

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Your record").font(Theme.text(14)).foregroundStyle(Theme.muted)
                        Text("\(store.stats.wins)–\(store.stats.losses)").font(Theme.text(20, .black)).foregroundStyle(Theme.gold)
                            .accessibilityIdentifier("home-record")
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("Win streak").font(Theme.text(14)).foregroundStyle(Theme.muted)
                        Text(store.stats.streak > 0 ? "🔥 \(store.stats.streak)" : "0").font(Theme.text(20, .black)).foregroundStyle(Theme.gold)
                    }
                }
                .padding(.horizontal, 16).padding(.vertical, 12)
                .background(Color.black.opacity(0.3), in: RoundedRectangle(cornerRadius: 16))
                .padding(.horizontal, 20).padding(.top, 16).padding(.bottom, 30)
                .readingWidth()
                if layout.wide { Spacer(minLength: 0); Spacer(minLength: 0) }
            }
            .frame(minHeight: layout.wide ? layout.height : 0)
        }
    }
}

/// Before a match on this phone: the computer's level (or the two names) and the rules.
struct SetupView: View {
    @ObservedObject var store: Store
    var passPlay: Bool
    var onStart: () -> Void
    var onBack: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack { BackButton(action: onBack); Spacer() }.clearOfWindowControls().padding(.horizontal, 16)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text(passPlay ? "Pass & Play" : "Spar the computer").font(Theme.title(32)).foregroundStyle(Theme.ink)
                    if passPlay {
                        section("CORNERS")
                        nameField("Red corner", $store.redName, .red, id: "name-red")
                        nameField("Blue corner", $store.blueName, .blue, id: "name-blue")
                    } else {
                        section("OPPONENT")
                        ForEach(Bot.Level.allCases) { l in
                            option(l.name, l.blurb, selected: store.level == l, id: "level-\(l.rawValue)") { store.level = l }
                        }
                    }
                    section("RULES")
                    ForEach(Mode.allCases) { m in
                        option(m.label, m.blurb, selected: store.mode == m, id: "mode-\(m.rawValue)") { store.mode = m }
                    }
                    BigButton(title: "Ding ding!", id: "setup-start", action: onStart).padding(.top, 14)
                }
                .padding(.horizontal, 20).padding(.bottom, 30)
                .readingWidth()
            }
        }
    }

    private func section(_ t: String) -> some View {
        Text(t).font(Theme.label(12)).tracking(1.6).foregroundStyle(Theme.muted).padding(.top, 10)
    }

    private func option(_ title: String, _ detail: String, selected: Bool, id: String, _ pick: @escaping () -> Void) -> some View {
        Button { Haptics.shared.tick(); pick() } label: {
            HStack(spacing: 12) {
                Image(systemName: selected ? "largecircle.fill.circle" : "circle").font(.system(size: 22))
                    .foregroundStyle(selected ? Theme.gold : Theme.muted)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(Theme.text(17, .heavy)).foregroundStyle(Theme.ink)
                    Text(detail).font(Theme.text(13)).foregroundStyle(Theme.muted).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
            }
            .padding(14)
            .background(selected ? Theme.gold.opacity(0.1) : Theme.card, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(selected ? Theme.gold.opacity(0.5) : Theme.cardLine))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func nameField(_ label: String, _ text: Binding<String>, _ c: Corner, id: String) -> some View {
        HStack(spacing: 12) {
            Circle().fill(Theme.corner(c)).frame(width: 14, height: 14)
            TextField(label, text: text).font(Theme.text(17, .bold)).foregroundStyle(Theme.ink)
                .textInputAutocapitalization(.words).autocorrectionDisabled()
                .onChange(of: text.wrappedValue) { _, n in if n.count > 14 { text.wrappedValue = String(n.prefix(14)) } }
                .accessibilityIdentifier(id)
        }
        .padding(14).background(Theme.card, in: RoundedRectangle(cornerRadius: 16))
    }
}
