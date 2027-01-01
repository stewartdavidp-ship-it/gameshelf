import SwiftUI

/// Online play: step in as a guest with a ring name the game gives (no outside sign-in, nothing to type), then invite a
/// friend, join with a code, or find a match in the same lobby the website uses.
struct OnlineHubView: View {
    @ObservedObject var account: OnlineAccount
    var onMatch: (OnlineMatch) -> Void
    var onBack: () -> Void

    @State private var code = ""
    @State private var busy = false
    @State private var problem: String?
    @StateObject private var lobbyHolder = LobbyHolder()
    @FocusState private var focus: Field?
    enum Field { case code }

    var body: some View {
        VStack(spacing: 0) {
            HStack { BackButton(action: onBack); Spacer() }.clearOfWindowControls().padding(.horizontal, 16)
            ScrollView {
                VStack(spacing: 14) {
                    Text("Box online").font(Theme.title(34)).foregroundStyle(Theme.ink).padding(.top, 4)
                    if account.signedIn { signedIn } else { stepInForm }
                    if let problem = problem ?? account.problem {
                        Text(problem).font(Theme.text(14, .semibold)).foregroundStyle(Theme.red).multilineTextAlignment(.center)
                            .accessibilityIdentifier("online-problem")
                    }
                }
                .padding(.horizontal, 20).padding(.bottom, 30)
                .readingWidth()
            }
        }
        .onAppear { if account.signedIn { lobbyHolder.start(account) } }
        .task { await account.resume() }
        .onChange(of: account.signedIn) { _, on in if on { lobbyHolder.start(account) } }
        .onDisappear { lobbyHolder.stop() }
    }

    private var stepInForm: some View {
        VStack(spacing: 14) {
            Text("The game gives you a ring name, like Swift Fox 42. It's how other players see you, here and on gameshelf.co. No account, no email, nothing to type.")
                .font(Theme.text(15)).foregroundStyle(Theme.muted).multilineTextAlignment(.center)
                .accessibilityIdentifier("online-intro")
            BigButton(title: account.busy ? "Stepping in…" : "Step into the ring", id: "nickname-go",
                      enabled: !account.busy) { Task { _ = await account.signIn() } }
            Text("Your rating starts at 1200 and is kept with your ring name on Word Boxing's server. You can roll a new ring name, or delete your online profile from the menu, at any time.")
                .font(Theme.text(12.5)).foregroundStyle(Theme.muted).multilineTextAlignment(.center)
        }
        .padding(.top, 8)
    }

    private var signedIn: some View {
        let rank = Elo.rank(account.profile.rating)
        return VStack(spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 8) {
                        Text(account.ringName).font(Theme.text(18, .heavy)).foregroundStyle(Theme.ink)
                            .accessibilityIdentifier("online-name")
                        Button { Task { await account.newName() } } label: {
                            Text("🎲 New name").font(Theme.text(12.5, .bold)).foregroundStyle(Theme.gold)
                                .padding(.horizontal, 8).padding(.vertical, 4)
                                .overlay(Capsule().strokeBorder(Theme.gold.opacity(0.5)))
                        }
                        .buttonStyle(.plain).disabled(account.busy)
                        .accessibilityLabel("New ring name")
                        .accessibilityIdentifier("online-new-name")
                    }
                    Text("\(rank.icon) \(rank.name) · \(account.profile.wins)W \(account.profile.losses)L").font(Theme.text(13)).foregroundStyle(Theme.muted)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 0) {
                    Text("\(account.profile.rating)").font(Theme.text(26, .black)).foregroundStyle(Theme.gold)
                        .accessibilityIdentifier("online-rating")
                    Text("RATING").font(Theme.label(10)).foregroundStyle(Theme.muted)
                }
            }
            .padding(16).background(Color.black.opacity(0.3), in: RoundedRectangle(cornerRadius: 16))

            ChoiceCard(icon: "✉️", title: "Invite a friend", detail: "Get a code to send. They can play on an iPhone or at gameshelf.co.",
                       tint: Theme.gold, id: "online-invite") { Task { await host(public: false) } }

            HStack(spacing: 10) {
                TextField("CODE", text: $code)
                    .font(.system(size: 22, weight: .black, design: .monospaced)).multilineTextAlignment(.center)
                    .textInputAutocapitalization(.characters).autocorrectionDisabled()
                    .onChange(of: code) { _, c in let n = GameCode.clean(c); if n != c { code = n } }
                    .padding(.vertical, 12).background(Theme.card, in: RoundedRectangle(cornerRadius: 16))
                    .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Theme.cardLine))
                    .focused($focus, equals: .code)
                    .accessibilityIdentifier("join-code")
                BigButton(title: "Join", id: "join-go", enabled: code.count == 5 && !busy) { Task { await join(code, lobby: false) } }
                    .frame(width: 110)
            }

            HStack {
                Text("FIND A MATCH").font(Theme.label(12)).tracking(1.6).foregroundStyle(Theme.muted)
                Spacer()
                Button("Start one") { Task { await host(public: true) } }
                    .font(Theme.text(15, .heavy)).foregroundStyle(Theme.gold)
                    .accessibilityIdentifier("lobby-host")
            }
            .padding(.top, 8)

            if let lobby = lobbyHolder.lobby {
                LobbyList(lobby: lobby) { e in Task { await join(e.code, lobby: true) } }
            }
        }
    }

    private func host(public isPublic: Bool) async {
        guard !busy else { return }
        busy = true; defer { busy = false }
        do { onMatch(try await OnlineMatch.host(public: isPublic, account: account)) }
        catch { problem = "Couldn't start a match. Check your connection and try again." }
    }

    private func join(_ c: String, lobby: Bool) async {
        guard !busy else { return }
        busy = true; defer { busy = false }
        focus = nil
        do { onMatch(try await OnlineMatch.join(code: c, fromLobby: lobby, account: account)) }
        catch let e as OnlineMatch.JoinFailure { problem = e.errorDescription }
        catch { problem = "Couldn't join. Check your connection and try again." }
    }
}

@MainActor
final class LobbyHolder: ObservableObject {
    @Published var lobby: Lobby?
    func start(_ account: OnlineAccount) {
        if lobby == nil { lobby = Lobby(fb: account.fb, me: account.uid) }
        lobby?.start()
    }
    func stop() { lobby?.stop() }
}

struct LobbyList: View {
    @ObservedObject var lobby: Lobby
    var onJoin: (LobbyEntry) -> Void

    var body: some View {
        VStack(spacing: 10) {
            if !lobby.loaded {
                ProgressView().tint(Theme.gold).padding()
            } else if lobby.entries.isEmpty {
                Text("Nobody's waiting right now. Start one and it shows here and on the website, or spar the computer.")
                    .font(Theme.text(14)).foregroundStyle(Theme.muted).multilineTextAlignment(.center).padding(.vertical, 12)
                    .accessibilityIdentifier("lobby-empty")
            } else {
                ForEach(lobby.entries) { e in
                    let rank = Elo.rank(e.hostRating)
                    Button { onJoin(e) } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(e.hostName).font(Theme.text(17, .heavy)).foregroundStyle(Theme.ink)
                                Text("\(rank.icon) \(rank.name) · \(e.hostRating)").font(Theme.text(13)).foregroundStyle(Theme.muted)
                            }
                            Spacer()
                            Text("Box").font(Theme.text(16, .black)).foregroundStyle(Theme.goldInk)
                                .padding(.horizontal, 18).padding(.vertical, 9).background(Theme.gold, in: Capsule())
                        }
                        .padding(14).background(Theme.card, in: RoundedRectangle(cornerRadius: 16))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("lobby-\(e.code)")
                }
            }
        }
    }
}

/// One online match, following the shared game record.
struct OnlineMatchView: View {
    @ObservedObject var match: OnlineMatch
    @ObservedObject var account: OnlineAccount
    var store: Store
    var onHome: () -> Void

    @Environment(\.scenePhase) private var phase
    @State private var landed: [Int] = []
    @State private var landedID: UUID?
    @State private var lastGuess: (Character, Bool)?
    @State private var confirmLeave = false
    @Environment(\.keysLive) private var keysLive
    @State private var saved = false
    @State private var shareText = ""

    var body: some View {
        VStack(spacing: 0) {
            if match.screen != .matchOver {
                HStack {
                    BackButton(title: "Leave") { if inMatch { confirmLeave = true } else { Task { await match.leave(); onHome() } } }
                    Spacer()
                    Text("ONLINE · \(match.code)").font(Theme.label(12)).tracking(1.6).foregroundStyle(Theme.muted)
                        .accessibilityIdentifier("online-code-label")
                    Spacer()
                    Text(match.node?.mode?.label ?? "").font(Theme.label(12)).foregroundStyle(Theme.muted).frame(width: 70, alignment: .trailing)
                }
                .clearOfWindowControls()
                .padding(.horizontal, 16)
            }
            if let s = match.awaySeconds, match.screen != .matchOver {
                Text("\(match.theirs?.displayName ?? "Your opponent") stepped away. They lose in \(s)s if they don't come back.")
                    .font(Theme.text(13, .semibold)).foregroundStyle(Theme.ink).multilineTextAlignment(.center)
                    .padding(10).frame(maxWidth: .infinity).background(Theme.red.opacity(0.25), in: RoundedRectangle(cornerRadius: 12))
                    .padding(.horizontal, 20).accessibilityIdentifier("away-banner").readingWidth(GameLayout.columnMax)
            }
            content.environment(\.keysLive, keysLive && !confirmLeave)
        }
        .onAppear { match.onEvent = feel }
        .onChange(of: phase) { _, p in
            Task { await match.touch(connected: p == .active) }
        }
        .onChange(of: match.outcome) { _, o in record(o) }
        .confirmationDialog("Leave this match?", isPresented: $confirmLeave, titleVisibility: .visible) {
            Button("Forfeit and leave", role: .destructive) { Task { await match.forfeit() } }
            Button("Keep boxing", role: .cancel) {}
        } message: { Text("Leaving now counts as a loss, and costs rating once punches have been thrown.") }
    }

    private var inMatch: Bool {
        switch match.screen {
        case .waitingForOpponent, .connecting, .opponentLeft, .gone, .matchOver: return false
        default: return true
        }
    }

    @ViewBuilder private var content: some View {
        let them = match.theirs?.displayName ?? "Your opponent"
        switch match.screen {
        case .connecting:
            waiting("Getting in the ring…", detail: nil)
        case .waitingForOpponent:
            inviteCard
        case .chooseMode:
            chooseMode
        case .waitingForMode:
            waiting("\(them) is picking the rules…", detail: "Beginner or Advanced. You'll pick your word next.")
        case .pickWord:
            PickWordView(corner: match.me, name: match.mine?.displayName ?? "You", round: match.node?.round ?? 1, note: nil) { await match.submit(word: $0) }
                .id("pick-\(match.node?.round ?? 1)")
        case .planWords:
            PlanWordsView(corner: match.me, name: match.mine?.displayName ?? "You") { await match.submit(plan: $0) }
        case .waitingForWord:
            waiting("\(them) is picking a word…", detail: "The fight starts as soon as both words are in.")
        case .fight:
            FightView(snap: snapshot, landed: landed, landedID: landedID,
                      onGuess: { l in Task {
                          if let hit = await match.guess(l) {
                              lastGuess = (l, !hit.isEmpty); landed = hit; landedID = UUID()
                              if hit.isEmpty { Haptics.shared.whiff(); Sound.shared.whiff() } else { Haptics.shared.landed(hit.count); Sound.shared.hit() }
                          }
                      } },
                      onSolve: { w in Task { await match.solve(w) } })
        case .roundOver:
            if let n = match.node, let last = match.lastRound {
                let w: Corner = last.iWon ? match.me : match.me.other
                RoundOverView(title: last.iWon ? "You take the round" : "\(them) takes it", subtitle: "Round \(last.round)", winner: w,
                              redName: n.red.displayName, blueName: n.blue.displayName,
                              redWord: match.me == .red ? last.mine : last.theirs, blueWord: match.me == .red ? last.theirs : last.mine,
                              redWins: n.red.wins, blueWins: n.blue.wins, button: nil, waiting: "Next round in a moment…", onNext: {})
            } else { waiting("Round over", detail: nil) }
        case .matchOver:
            finish
        case .opponentLeft:
            gone("\(them) left the ring.")
        case .gone(let why):
            gone(why)
        }
    }

    private var snapshot: FightSnapshot {
        let n = match.node ?? GameNode()
        let mine = match.isMyTurn
        var banner = mine ? "Your swing" : "\(match.theirs?.displayName ?? "They") swing…"
        if let (l, hit) = lastGuess, !mine { banner = hit ? "\(l) lands! " + banner : "No \(l). " + banner }
        return FightSnapshot(me: match.me, redName: n.red.displayName, blueName: n.blue.displayName, redWins: n.red.wins,
                             blueWins: n.blue.wins, round: n.round, theirs: match.theirWordView(), free: match.freeForMe(),
                             myWord: n[match.me].word, myDamage: match.theirView(), guessed: match.myGuessed, myTurn: mine, banner: banner)
    }

    private var inviteCard: some View {
        VStack(spacing: 18) {
            Spacer()
            Text("YOUR MATCH CODE").font(Theme.label(12)).tracking(2).foregroundStyle(Theme.muted)
            Text(match.code).font(.system(size: 54, weight: .black, design: .monospaced)).tracking(6).foregroundStyle(Theme.gold)
                .accessibilityIdentifier("match-code")
            Text(match.isPublic ? "You're in the lobby. Anyone on an iPhone or at gameshelf.co can take you on."
                 : "Send the code. Your friend joins in the Word Boxing app or at gameshelf.co/wordboxing.")
                .font(Theme.text(15)).foregroundStyle(Theme.muted).multilineTextAlignment(.center).padding(.horizontal, 30)
            ShareLink(item: "Box me in Word Boxing! Join with code \(match.code) in the app or at https://gameshelf.co/wordboxing") {
                Label("Send the code", systemImage: "square.and.arrow.up").font(Theme.text(17, .heavy))
                    .frame(maxWidth: .infinity).frame(height: 56).foregroundStyle(Theme.goldInk)
                    .background(LinearGradient(colors: [Theme.goldTop, Theme.goldBottom], startPoint: .top, endPoint: .bottom), in: RoundedRectangle(cornerRadius: 18))
            }
            .padding(.horizontal, 20)
            .accessibilityIdentifier("share-code")
            HStack(spacing: 8) { ProgressView().tint(Theme.muted); Text("Waiting for a challenger…").foregroundStyle(Theme.muted) }
                .font(Theme.text(15, .semibold))
            Spacer()
        }
        .readingWidth()
    }

    private var chooseMode: some View {
        VStack(spacing: 14) {
            Spacer()
            Text("\(match.theirs?.displayName ?? "A challenger") is in!").font(Theme.title(30)).foregroundStyle(Theme.ink)
                .multilineTextAlignment(.center).accessibilityIdentifier("opponent-joined")
            Text("Pick the rules for this match.").font(Theme.text(15)).foregroundStyle(Theme.muted)
            ForEach(Mode.allCases) { m in
                ChoiceCard(icon: m == .beginner ? "👶" : "🎯", title: m.label, detail: m.blurb, tint: m == .beginner ? Theme.ok : Theme.gold,
                           id: "mode-\(m.rawValue)") { Task { await match.chooseMode(m) } }
            }
            Spacer()
        }
        .padding(.horizontal, 20)
        .readingWidth()
    }

    private func waiting(_ title: String, detail: String?) -> some View {
        VStack(spacing: 14) {
            Spacer()
            ProgressView().tint(Theme.gold).scaleEffect(1.3)
            Text(title).font(Theme.text(20, .heavy)).foregroundStyle(Theme.ink).multilineTextAlignment(.center)
                .accessibilityIdentifier("waiting-title")
            if let detail { Text(detail).font(Theme.text(14)).foregroundStyle(Theme.muted).multilineTextAlignment(.center) }
            Spacer()
        }
        .padding(.horizontal, 30)
        .readingWidth()
    }

    private func gone(_ why: String) -> some View {
        VStack(spacing: 16) {
            Spacer()
            Text(why).font(Theme.text(20, .heavy)).foregroundStyle(Theme.ink).multilineTextAlignment(.center)
                .accessibilityIdentifier("gone-title")
            BigButton(title: "Home", id: "gone-home") { Task { await match.leave(); onHome() } }.padding(.horizontal, 20)
            Spacer()
        }
        .readingWidth()
    }

    private var finish: some View {
        let n = match.node ?? GameNode()
        let o = match.outcome
        let them = match.theirs?.displayName ?? "Your opponent"
        let theyWant = match.theyWantRematch
        return FinishView(
            won: o?.iWon ?? false,
            headline: (o?.iWon ?? false) ? "You beat \(them)" : "\(them) wins this one",
            line: o?.how ?? "", redName: n.red.displayName, blueName: n.blue.displayName,
            redWord: n.red.word, blueWord: n.blue.word, rating: o?.rating, saved: saved, shareText: shareText,
            rematchTitle: match.iWantRematch ? "Rematch asked" : (theyWant ? "Accept the rematch" : "Rematch"),
            rematchEnabled: !match.iWantRematch && match.theirs?.exited != true && n.forfeitedBy == nil,
            waiting: match.iWantRematch ? "Waiting for \(them)…" : (theyWant ? "\(them) wants a rematch!" : nil),
            onRematch: { Task { await match.askRematch() } },
            onHome: { Task { await match.leave(); onHome() } })
    }

    /// The match is over: the phone's record, Game Shelf and Game Center (once the new rating is in).
    private func record(_ o: OnlineMatch.Outcome?) {
        guard let o, let n = match.node else {
            // A rematch started: the next finish is a new match.
            lastResult = nil; saved = false
            return
        }
        if let r = lastResult {
            // Already counted; the new rating has just come in.
            if let rating = o.rating { GameCenter.shared.report(r, stats: store.stats, rating: rating.after) }
            return
        }
        let r = MatchResult(kind: .online(rated: n.isRated), mode: n.mode ?? .beginner, won: o.iWon,
                            myWins: n[match.me].wins, theirWins: n[match.me.other].wins,
                            opponent: match.theirs?.displayName ?? "Opponent", forfeit: !o.iWon && n.forfeitedBy == match.me, code: match.code)
        lastResult = r
        store.stats.record(r)
        let payload = ShelfStore.payload(for: r, stats: store.stats, version: AppInfo.version)
        saved = ShelfStore.save(payload) && ShelfStore.has(payload)
        shareText = ShelfStore.shareText(r, streak: store.stats.streak)
        GameCenter.shared.report(r, stats: store.stats, rating: o.rating?.after)
    }
    @State private var lastResult: MatchResult?

    private func feel(_ e: OnlineMatch.Event) {
        switch e {
        case .opponentJoined: Haptics.shared.bell(); Sound.shared.bell()
        case .myTurn: Haptics.shared.yourTurn()
        case .theyHit: Haptics.shared.hitTaken(); Sound.shared.taken()
        case .theyMissed: break
        case .roundWon, .matchWon: Haptics.shared.knockout(); Sound.shared.knockout()
        case .roundLost, .matchLost: Haptics.shared.lowTap(); Sound.shared.down()
        }
    }
}
