import Foundation

/// One online match, played through `games/<CODE>` exactly as the website plays it, so an iPhone and a web browser can
/// box each other. The website's rules for who writes what (wordboxing/index.html handleGameUpdate):
/// - The host is red; the guest who joins is blue and moves the game to "setup".
/// - Red picks the mode. Each corner writes its word (or plan) and `ready`.
/// - When both are ready, red starts the fight: `status: battle` and `currentTurn` (lower score first). Blue does it
///   too if red hasn't after two seconds.
/// - A guess writes the guesser's `revealed` and `guessedLetters`, then passes `currentTurn`.
/// - A knockout (right or wrong) adds a win and sets `round_over`, or `finished` at two wins.
/// - After a round each corner sets `readyForNextRound`; red then resets both corners for the next round.
/// - Rematch: both set `wantsRematch`; red resets the game to `rematch_starting` and picks the mode again.
/// - Leaving sets `exited`; forfeiting sets `forfeitedBy`; a corner away (`connected: false`) for 60 seconds loses.
@MainActor
final class OnlineMatch: ObservableObject {
    enum Screen: Equatable {
        case connecting
        case waitingForOpponent
        case chooseMode
        case waitingForMode
        case pickWord
        case planWords
        case waitingForWord
        case fight
        case roundOver
        case matchOver
        case opponentLeft
        case gone(String)
    }

    struct Outcome: Equatable {
        var iWon: Bool
        var how: String
        var rating: OnlineAccount.Change?
    }

    let code: String
    let me: Corner
    let isPublic: Bool
    private let account: OnlineAccount
    private var fb: Firebase { account.fb }

    @Published private(set) var node: GameNode?
    @Published private(set) var screen: Screen = .connecting
    @Published private(set) var myGuessed: [Character] = []
    /// What I uncovered of their word this round (free letters included, as the website writes it).
    @Published private(set) var myRevealed = [Bool](repeating: false, count: Rules.length)
    @Published private(set) var outcome: Outcome?
    /// The round just finished: who won it, and both words.
    @Published private(set) var lastRound: (iWon: Bool, mine: String, theirs: String, round: Int)?
    @Published var problem: String?

    /// Called on each new event the screen should feel (a hit on my word, my turn…).
    var onEvent: ((Event) -> Void)?
    enum Event { case opponentJoined, myTurn, theyHit(Int), theyMissed, roundWon, roundLost, matchWon, matchLost }

    private var tree: JSONValue = .null
    private var listener: Task<Void, Never>?
    private var heartbeat: Task<Void, Never>?
    private var round = 1
    private var plan: [String] = []
    private var winsAtFight: [Corner: Int] = [.red: 0, .blue: 0]
    private var sentReadyForRound: Int?
    private var advancedRound: Int?
    private var startedFightFor: Int?
    private var recorded = false
    private var lobbyRemoved = false
    private var serverOffset: Double = 0
    private var lastTheirRevealed = 0
    private var wasMyTurn = false
    private var opponentWasHere = false
    private var autoSubmitted: Int?
    private var rematchBegun = false
    private var claimed = false
    private var awayTimer: Task<Void, Never>?

    var them: Corner { me.other }
    var mine: GameNode.Player? { node?[me] }
    var theirs: GameNode.Player? { node?[them] }
    var isMyTurn: Bool { node?.status == "battle" && node?.currentTurn == me }
    var mode: Mode { node?.mode ?? .beginner }

    private init(code: String, me: Corner, isPublic: Bool, account: OnlineAccount) {
        self.code = code; self.me = me; self.isPublic = isPublic; self.account = account
    }

    // MARK: Starting

    /// createGame / createPublicGame: a new game with me in the red corner.
    static func host(public isPublic: Bool, account: OnlineAccount) async throws -> OnlineMatch {
        var code = GameCode.make()
        for _ in 0..<5 where !(try await account.fb.get("games/\(code)")).isNull { code = GameCode.make() }
        let m = OnlineMatch(code: code, me: .red, isPublic: isPublic, account: account)
        var game: [String: JSONValue] = [
            "status": "waiting", "mode": nil, "round": 1, "currentTurn": nil, "createdAt": .serverTime,
            "isRated": JSONValue(account.signedIn),
            "red": GameNode.newPlayer(deviceId: account.deviceId, uid: account.uid, name: account.profile.displayName,
                                      rating: account.profile.rating, connected: true),
            "blue": GameNode.newPlayer(deviceId: "", uid: nil, name: "Waiting...", rating: Elo.starting, connected: false),
        ]
        if isPublic { game["isPublic"] = true }
        var red = game["red"]!.object!
        red["lastSeen"] = .serverTime
        game["red"] = .object(red)
        try await account.fb.put("games/\(code)", .object(game))
        if isPublic {
            try await account.fb.put("lobby/\(code)", [
                "gameCode": .string(code), "hostId": JSONValue(account.uid ?? account.deviceId),
                "hostName": .string(account.profile.displayName), "hostRating": JSONValue(account.profile.rating),
                "hostPhotoURL": nil, "isRated": JSONValue(account.signedIn), "createdAt": .serverTime,
            ])
        }
        m.start()
        return m
    }

    enum JoinFailure: LocalizedError {
        case notFound, taken
        var errorDescription: String? { self == .notFound ? "No match with that code." : "That match has already started." }
    }

    /// joinGame / joinPublicGame: take the blue corner of a waiting game.
    static func join(code: String, fromLobby: Bool, account: OnlineAccount) async throws -> OnlineMatch {
        let j = try await account.fb.get("games/\(code)")
        guard let g = GameNode(j) else { throw JoinFailure.notFound }
        guard g.status == "waiting", fromLobby || g.blue.deviceId.isEmpty else { throw JoinFailure.taken }
        let m = OnlineMatch(code: code, me: .blue, isPublic: g.isPublic, account: account)
        var update: [String: JSONValue] = [
            "blue/deviceId": .string(account.deviceId), "blue/odid": JSONValue(account.uid),
            "blue/displayName": .string(account.profile.displayName), "blue/rating": JSONValue(account.profile.rating),
            "blue/connected": true, "blue/lastSeen": .serverTime, "status": "setup",
        ]
        if fromLobby { update["isRated"] = JSONValue(g.isRated && account.signedIn) }
        try await account.fb.patch("games/\(code)", update)
        if fromLobby { try? await account.fb.delete("lobby/\(code)") }
        m.start()
        return m
    }

    private func start() {
        listener = Task { [weak self, fb, code] in
            for await e in fb.listen("games/\(code)") {
                guard let self else { return }
                switch e {
                case .put(let p, let v): self.tree.put(p, v)
                case .patch(let p, let v): self.tree.patch(p, v)
                }
                self.update()
            }
        }
        heartbeat = Task { [weak self] in
            while !Task.isCancelled {
                await self?.touch(connected: true)
                try? await Task.sleep(nanoseconds: 30_000_000_000)
            }
        }
    }

    /// Stops listening (leaving the screen). Doesn't change the game.
    func stop() {
        listener?.cancel(); heartbeat?.cancel()
        listener = nil; heartbeat = nil
    }

    /// My presence: connected, and when I was last seen (server time). The website's onDisconnect can't be used over
    /// REST, so the app says itself when it goes to the background and comes back.
    func touch(connected: Bool) async {
        guard node?.status != "finished" || connected else { return }
        let before = Date().timeIntervalSince1970 * 1000
        if let v = try? await fb.patch("games/\(code)/\(me.rawValue)", ["connected": JSONValue(connected), "lastSeen": .serverTime]),
           let server = v["lastSeen"].double {
            let after = Date().timeIntervalSince1970 * 1000
            serverOffset = server - (before + after) / 2
        }
    }

    var serverNow: Double { Date().timeIntervalSince1970 * 1000 + serverOffset }

    // MARK: Reacting to the game

    private func update() {
        guard let g = GameNode(tree) else {
            if node != nil, !(screen == .matchOver || screen == .opponentLeft) { screen = .gone("The match was closed.") }
            return
        }
        let previous = node
        node = g

        if g.round != round {
            round = g.round
            myGuessed = []
            myRevealed = [Bool](repeating: false, count: Rules.length)
            lastTheirRevealed = 0
        }

        // Opponent forfeited (handleOpponentForfeit) or was away too long on their side (disconnectWinner).
        if let f = g.forfeitedBy, f == them, g.status == "finished" { finish(iWon: true, how: "Opponent forfeited") }

        if me == .red, g.status != "waiting", !g.blue.deviceId.isEmpty, !opponentWasHere {
            opponentWasHere = true
            onEvent?(.opponentJoined)
        }
        if me == .blue { opponentWasHere = true }

        // Red takes the public lobby entry down once someone has joined.
        if isPublic, me == .red, g.status != "waiting", !lobbyRemoved {
            lobbyRemoved = true
            Task { try? await fb.delete("lobby/\(code)") }
        }

        if g[them].exited { screen = .opponentLeft; return }

        switch g.status {
        case "waiting":
            screen = me == .red ? .waitingForOpponent : .connecting

        case "rematch_starting":
            rematchBegun = false
            if outcome != nil || recorded { resetLocal() }
            screen = me == .red ? .chooseMode : .waitingForMode

        case "setup":
            rematchBegun = false
            guard let mode = g.mode else { screen = me == .red ? .chooseMode : .waitingForMode; break }
            if g[me].ready {
                screen = .waitingForWord
                maybeStartFight(g)
            } else if mode == .advanced && g.round > 1 && plan.count >= g.round {
                screen = .waitingForWord
                guard autoSubmitted != g.round else { break }
                autoSubmitted = g.round
                let w = plan[g.round - 1]
                Task { try? await fb.patch("games/\(code)/\(me.rawValue)", ["word": .string(w), "score": JSONValue(Rules.score(w)), "ready": true]) }
            } else {
                screen = mode == .advanced && g.round == 1 ? .planWords : .pickWord
            }

        case "battle":
            if previous?.status != "battle" || screen != .fight {
                winsAtFight = [.red: g.red.wins, .blue: g.blue.wins]
                let free = Rules.freeReveals(mine: g[me].word, theirs: g[them].word)
                myRevealed = zip(free, g[me].revealed).map { $0 || $1 }
                wasMyTurn = false
            }
            screen = .fight
            let theirCount = theirView().filter { $0 }.count
            if theirCount > lastTheirRevealed, previous?.status == "battle" { onEvent?(.theyHit(theirCount - lastTheirRevealed)) }
            else if previous?.currentTurn == them, g.currentTurn == me, previous?.status == "battle" { onEvent?(.theyMissed) }
            lastTheirRevealed = theirCount
            if isMyTurn && !wasMyTurn { onEvent?(.myTurn) }
            wasMyTurn = isMyTurn

        case "round_over":
            if screen != .roundOver {
                let iWon = g[me].wins > (winsAtFight[me] ?? 0)
                lastRound = (iWon, g[me].word, g[them].word, g.round)
                onEvent?(iWon ? .roundWon : .roundLost)
            }
            screen = .roundOver
            if sentReadyForRound != g.round {
                sentReadyForRound = g.round
                let r = g.round
                Task { [weak self] in
                    try? await Task.sleep(nanoseconds: 4_000_000_000)
                    guard let self, self.node?.round == r, self.node?.status == "round_over" else { return }
                    try? await self.fb.put("games/\(self.code)/\(self.me.rawValue)/readyForNextRound", true)
                }
            }
            if me == .red, g.red.readyForNextRound, g.blue.readyForNextRound, advancedRound != g.round {
                advancedRound = g.round
                Task {
                    try? await fb.patch("games/\(code)", [
                        "status": "setup", "round": JSONValue(g.round + 1), "currentTurn": nil,
                        "red/ready": false, "red/readyForNextRound": false, "red/word": nil, "red/revealed": nil,
                        "blue/ready": false, "blue/readyForNextRound": false, "blue/word": nil, "blue/revealed": nil,
                    ])
                }
            }

        case "finished":
            if g.forfeitedBy == me { break }   // my own forfeit was recorded when I gave up
            if g.red.wantsRematch && g.blue.wantsRematch { beginRematch(g); break }
            if let w = g.disconnectWinner { finish(iWon: w == me, how: w == me ? "Opponent disconnected" : "You were away too long") }
            else { finish(iWon: g[me].wins >= Rules.winsNeeded, how: "\(g[me].wins)-\(g[them].wins)") }

        default:
            break
        }

        checkAway(g)
    }

    /// Both words in: red starts the fight; blue does it too if red hasn't after two seconds (triggerBattleStart).
    private func maybeStartFight(_ g: GameNode) {
        guard g.red.ready, g.blue.ready, g.status == "setup", startedFightFor != g.round else { return }
        startedFightFor = g.round
        let r = g.round
        Task { [weak self] in
            guard let self else { return }
            if self.me == .blue { try? await Task.sleep(nanoseconds: 2_000_000_000) }
            guard let n = self.node, n.round == r, n.status == "setup", n.red.ready, n.blue.ready else { return }
            let first: Corner = n.red.score <= n.blue.score ? .red : .blue
            try? await self.fb.patch("games/\(self.code)", ["status": "battle", "currentTurn": .string(first.rawValue)])
        }
    }

    private func finish(iWon: Bool, how: String) {
        screen = .matchOver
        guard !recorded, let g = node else { return }
        recorded = true
        outcome = Outcome(iWon: iWon, how: how, rating: nil)
        onEvent?(iWon ? .matchWon : .matchLost)
        guard g.isRated, account.signedIn else { return }
        let opp = g[them]
        Task {
            let change = await account.record(won: iWon, opponentId: opp.odid, opponentName: opp.displayName,
                                              opponentRating: opp.rating, score: how)
            outcome?.rating = change
        }
    }

    // MARK: What I see

    /// Their word as I see it.
    func theirWordView() -> [Character?] {
        let w = Array(theirs?.word ?? "")
        return (0..<Rules.length).map { i in i < w.count && myRevealed[i] ? w[i] : nil }
    }

    /// Which letters of my word they can see: what they've written, plus their free letters.
    func theirView() -> [Bool] {
        guard let g = node else { return [Bool](repeating: false, count: Rules.length) }
        let free = Rules.freeReveals(mine: g[them].word, theirs: g[me].word)
        return zip(free, g[them].revealed).map { $0 || $1 }
    }

    func freeForMe() -> [Bool] {
        guard let g = node else { return [Bool](repeating: false, count: Rules.length) }
        return Rules.freeReveals(mine: g[me].word, theirs: g[them].word)
    }

    // MARK: My moves

    /// selectMode (red): the mode for this match.
    func chooseMode(_ m: Mode) async {
        try? await fb.patch("games/\(code)", ["mode": .string(m.rawValue), "status": "setup"])
    }

    /// submitWord.
    func submit(word: String) async -> Bool {
        let w = word.uppercased()
        guard Words.isWord(w) else { return false }
        screen = .waitingForWord
        do {
            try await fb.patch("games/\(code)/\(me.rawValue)", ["word": .string(w), "score": JSONValue(Rules.score(w)), "ready": true])
            return true
        } catch { problem = "Couldn't send your word. Try again."; return false }
    }

    /// submitPlan (Advanced): all three words now; round 1's goes in as this round's word.
    func submit(plan words: [String]) async -> Bool {
        let ws = words.map { $0.uppercased() }
        guard Rules.checkPlan(ws).ok else { return false }
        plan = ws
        screen = .waitingForWord
        do {
            try await fb.patch("games/\(code)/\(me.rawValue)", ["plannedWords": JSONValue(ws), "word": .string(ws[0]),
                                                                  "score": JSONValue(Rules.score(ws[0])), "ready": true])
            return true
        } catch { problem = "Couldn't send your words. Try again."; return false }
    }

    /// guessLetter then endTurn, in one write. Returns the positions uncovered.
    @discardableResult
    func guess(_ letter: Character) async -> [Int]? {
        guard isMyTurn, let g = node, !myGuessed.contains(letter) else { return nil }
        myGuessed.append(letter)
        var rev = myRevealed
        let hit = Rules.reveal(letter, in: g[them].word, revealed: &rev)
        myRevealed = rev
        let update: [String: JSONValue] = [
            "\(me.rawValue)/revealed": JSONValue(rev), "\(me.rawValue)/guessedLetters": JSONValue(myGuessed.map(String.init)),
            "currentTurn": .string(them.rawValue),
        ]
        tree.patch("/", .object(update))   // show it at once; the server echoes the same
        self.update()
        do { try await fb.patch("games/\(code)", update) } catch { problem = "Couldn't send your guess." }
        return hit
    }

    /// attemptSolve: right wins the round, wrong loses it.
    @discardableResult
    func solve(_ word: String) async -> Bool? {
        guard isMyTurn, let g = node else { return nil }
        let right = word.uppercased() == g[them].word
        let winner = right ? me : them
        let wins = g[winner].wins + 1
        do {
            try await fb.patch("games/\(code)", ["\(winner.rawValue)/wins": JSONValue(wins),
                                                 "status": .string(wins >= Rules.winsNeeded ? "finished" : "round_over")])
        } catch { problem = "Couldn't send your knockout." }
        return right
    }

    /// executeForfeit.
    func forfeit() async {
        guard let g = node else { return }
        let movesStarted = !myGuessed.isEmpty || myRevealed.contains(true) || g.round > 1
        recorded = true
        screen = .matchOver
        outcome = Outcome(iWon: false, how: "You forfeited", rating: nil)
        try? await fb.patch("games/\(code)", ["status": "finished", "forfeitedBy": .string(me.rawValue),
                                              "\(me.rawValue)/wins": 0, "\(them.rawValue)/wins": JSONValue(Rules.winsNeeded)])
        if g.isRated, account.signedIn {
            let opp = g[them]
            outcome?.rating = await account.recordForfeit(opponentId: opp.odid, opponentName: opp.displayName,
                                                          opponentRating: opp.rating, penalty: movesStarted)
        }
    }

    /// requestRematch.
    func askRematch() async { try? await fb.put("games/\(code)/\(me.rawValue)/wantsRematch", true) }
    var theyWantRematch: Bool { theirs?.wantsRematch == true && mine?.wantsRematch != true }
    var iWantRematch: Bool { mine?.wantsRematch == true }

    /// startRematch: red resets the game; both start over at round 1.
    private func beginRematch(_ g: GameNode) {
        guard !rematchBegun else { return }
        rematchBegun = true
        resetLocal()
        guard me == .red else { screen = .waitingForMode; return }
        let fresh: [String: JSONValue] = ["word": "", "score": 0, "wins": 0, "revealed": JSONValue([Bool](repeating: false, count: 5)),
                                          "guessedLetters": .array([]), "ready": false, "plannedWords": JSONValue(["", "", ""]),
                                          "wantsRematch": nil, "readyForNextRound": nil]
        var update: [String: JSONValue] = ["status": "rematch_starting", "round": 1, "currentTurn": nil,
                                           "forfeitedBy": nil, "disconnectWinner": nil]
        for c in Corner.allCases { for (k, v) in fresh { update["\(c.rawValue)/\(k)"] = v } }
        screen = .chooseMode
        Task { try? await fb.patch("games/\(code)", update) }
    }

    private func resetLocal() {
        recorded = false
        claimed = false
        outcome = nil
        lastRound = nil
        plan = []
        myGuessed = []
        myRevealed = [Bool](repeating: false, count: Rules.length)
        sentReadyForRound = nil; advancedRound = nil; startedFightFor = nil; autoSubmitted = nil
        round = 1
        lastTheirRevealed = 0
    }

    /// exitToLobby: say I left, then remove the game (cancelGame).
    func leave() async {
        stop()
        if node?.status == "waiting" || node == nil {
            if isPublic { try? await fb.delete("lobby/\(code)") }
        } else {
            try? await fb.put("games/\(code)/\(me.rawValue)/exited", true)
        }
        try? await fb.delete("games/\(code)")
    }

    // MARK: Away

    /// checkOpponentDisconnect: away (connected false) for 60 seconds loses the match (claimDisconnectWin).
    @Published private(set) var awaySeconds: Int?

    private func checkAway(_ g: GameNode) {
        guard g.status != "finished", g.status != "waiting", !g[them].deviceId.isEmpty,
              !g[them].connected, let seen = g[them].lastSeen else {
            awaySeconds = nil; awayTimer?.cancel(); awayTimer = nil; return
        }
        let gone = serverNow - seen
        if gone > 60_000 {
            awaySeconds = nil; awayTimer?.cancel(); awayTimer = nil
            guard !claimed else { return }
            claimed = true
            Task {
                try? await fb.patch("games/\(code)", ["status": "finished", "disconnectWinner": .string(me.rawValue),
                                                      "\(me.rawValue)/wins": JSONValue(Rules.winsNeeded), "\(them.rawValue)/wins": 0])
            }
        } else {
            awaySeconds = Int(((60_000 - gone) / 1000).rounded(.up))
            guard awayTimer == nil else { return }
            awayTimer = Task { [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: 1_000_000_000)
                    guard let self, let n = self.node else { return }
                    self.awayTimer = nil
                    self.checkAway(n)
                    return
                }
            }
        }
    }
}
