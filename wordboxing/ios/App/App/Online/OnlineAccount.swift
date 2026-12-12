import Foundation

/// The online player: a guest (anonymous sign-in, as on the website) with a ring name the game gives (RingNames), and
/// the rating record the website keeps
/// at `users/<uid>` (readable only by its owner) and `leaderboard/<uid>` (readable by every signed-in player).
@MainActor
final class OnlineAccount: ObservableObject {
    struct Profile: Equatable {
        var displayName = "Player"
        var rating = Elo.starting
        var peakRating = Elo.starting
        var gamesPlayed = 0
        var wins = 0
        var losses = 0
        var winStreak = 0
        var bestStreak = 0
        var matchHistory: [JSONValue] = []
    }

    struct Change: Equatable { var before: Int; var after: Int; var delta: Int { after - before } }

    let fb: Firebase
    @Published private(set) var name: String?
    @Published private(set) var uid: String?
    @Published private(set) var profile = Profile()
    @Published private(set) var busy = false
    @Published var problem: String?

    /// A stable id for this phone, like the website's generateDeviceId (it marks which seat is whose).
    let deviceId: String

    init(fb: Firebase = Firebase(), deviceId fixed: String? = nil) {
        self.fb = fb
        let key = "wordboxingDeviceId"
        if let fixed { deviceId = fixed } else if let d = UserDefaults.standard.string(forKey: key) { deviceId = d } else {
            deviceId = "ios_" + UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(16).lowercased()
            UserDefaults.standard.set(deviceId, forKey: key)
        }
        if let s = fb.session { name = s.name; uid = s.uid }
    }

    var signedIn: Bool { uid != nil }
    private static let nameKey = "wordboxingNickname"
    private var profileLoaded = false

    /// This player's ring name: the one on their record if it is ours, else the one this phone last used, else the one
    /// the game gives their account. Never a typed name: there is nowhere to type one.
    var ringName: String {
        if profileLoaded, RingNames.isRingName(profile.displayName) { return profile.displayName }
        if RingNames.isRingName(name) { return name! }
        let saved = UserDefaults.standard.string(forKey: Self.nameKey)
        if RingNames.isRingName(saved) { return saved! }
        return RingNames.name(for: uid ?? deviceId)
    }

    /// Signs in as a guest, gives the ring name and loads the rating.
    func signIn() async -> Bool {
        busy = true; defer { busy = false }
        do {
            let s = try await fb.signIn(name: ringName)
            uid = s.uid; name = s.name
            await loadProfile()
            await keepName()
            problem = nil
            return true
        } catch {
            problem = "Couldn't sign in. Check your connection and try again."
            return false
        }
    }

    /// Back on a phone that is already signed in: load the rating (once) and put a ring name on the record if the stored
    /// name isn't one.
    func resume() async {
        guard signedIn, !profileLoaded else { return }
        await loadProfile()
        await keepName()
    }

    /// New name: roll another ring name and keep it on the record and the leaderboard.
    func newName() async {
        guard signedIn else { return }
        var n = RingNames.random()
        while n == profile.displayName { n = RingNames.random() }
        profile.displayName = n
        await keepName()
    }

    /// Makes the sign-in name, this phone's memory and the record all say `ringName`.
    private func keepName() async {
        let n = ringName
        UserDefaults.standard.set(n, forKey: Self.nameKey)
        if name != n { try? await fb.setName(n); name = n }
        if profileLoaded, profile.displayName != n {
            profile.displayName = n
            await saveProfile()
        }
    }

    /// loadUserProfile: read users/<uid>, or make a new record and leaderboard row.
    func loadProfile() async {
        guard let uid else { return }
        do {
            let j = try await fb.get("users/\(uid)")
            if j.object != nil {
                let stored = j["displayName"].string
                profileLoaded = true
                let use = RingNames.isRingName(stored) ? stored! : ringName
                profile = Profile(displayName: use,
                                  rating: j["rating"].int ?? Elo.starting, peakRating: j["peakRating"].int ?? Elo.starting,
                                  gamesPlayed: j["gamesPlayed"].int ?? 0, wins: j["wins"].int ?? 0, losses: j["losses"].int ?? 0,
                                  winStreak: j["winStreak"].int ?? 0, bestStreak: j["bestStreak"].int ?? 0,
                                  matchHistory: j["matchHistory"].list)
                if use != stored || j["photoURL"].string != nil { await saveProfile() }
            } else {
                profile = Profile(displayName: ringName)
                profileLoaded = true
                try await fb.put("users/\(uid)", userRecord())
                try await fb.put("leaderboard/\(uid)", leaderRecord())
            }
        } catch {
            problem = "Couldn't load your rating."
        }
    }

    private func userRecord() -> JSONValue {
        [
            "odid": JSONValue(uid), "displayName": .string(profile.displayName), "photoURL": nil,
            "rating": JSONValue(profile.rating), "peakRating": JSONValue(profile.peakRating),
            "gamesPlayed": JSONValue(profile.gamesPlayed), "wins": JSONValue(profile.wins), "losses": JSONValue(profile.losses),
            "winStreak": JSONValue(profile.winStreak), "bestStreak": JSONValue(profile.bestStreak),
            "matchHistory": .array(Array(profile.matchHistory.prefix(20))),
        ]
    }

    private func leaderRecord() -> JSONValue {
        [
            "odid": JSONValue(uid), "displayName": .string(profile.displayName), "photoURL": nil,
            "rating": JSONValue(profile.rating), "gamesPlayed": JSONValue(profile.gamesPlayed),
            "wins": JSONValue(profile.wins), "losses": JSONValue(profile.losses),
            "lastActive": JSONValue(Int(Date().timeIntervalSince1970 * 1000)),
        ]
    }

    /// saveUserProfile: the record, then the public leaderboard row.
    func saveProfile() async {
        guard let uid else { return }
        do {
            var rec = userRecord().object ?? [:]
            rec.removeValue(forKey: "odid")
            try await fb.patch("users/\(uid)", rec)
            try await fb.put("leaderboard/\(uid)", leaderRecord())
        } catch {
            problem = "Couldn't save your rating."
        }
    }

    /// recordMatchResult: the Elo change for a finished online match.
    func record(won: Bool, opponentId: String?, opponentName: String, opponentRating: Int, score: String) async -> Change {
        let before = profile.rating
        let after = Elo.newRating(before, opponentRating, won: won, gamesPlayed: profile.gamesPlayed)
        apply(after: after, won: won, opponentId: opponentId, opponentName: opponentName, opponentRating: opponentRating,
              result: won ? "win" : "loss", score: score)
        await saveProfile()
        return Change(before: before, after: after)
    }

    /// recordForfeitResult: a loss, with the 25-point penalty once moves were made.
    func recordForfeit(opponentId: String?, opponentName: String, opponentRating: Int, penalty: Bool) async -> Change {
        let before = profile.rating
        let after = Elo.forfeitRating(before, opponentRating, gamesPlayed: profile.gamesPlayed, penalty: penalty)
        apply(after: after, won: false, opponentId: opponentId, opponentName: opponentName, opponentRating: opponentRating,
              result: "forfeit", score: "Forfeit")
        await saveProfile()
        return Change(before: before, after: after)
    }

    private func apply(after: Int, won: Bool, opponentId: String?, opponentName: String, opponentRating: Int, result: String, score: String) {
        let change = after - profile.rating
        profile.rating = after
        profile.gamesPlayed += 1
        if won {
            profile.wins += 1; profile.winStreak += 1
            profile.bestStreak = max(profile.bestStreak, profile.winStreak)
        } else {
            profile.losses += 1; profile.winStreak = 0
        }
        profile.peakRating = max(profile.peakRating, after)
        let entry: JSONValue = [
            "odponentId": JSONValue(opponentId), "opponentName": .string(opponentName), "opponentRating": JSONValue(opponentRating),
            "result": .string(result), "score": .string(score), "ratingChange": JSONValue(change),
            "timestamp": JSONValue(Int(Date().timeIntervalSince1970 * 1000)),
        ]
        profile.matchHistory = Array(([entry] + profile.matchHistory).prefix(20))
    }

    /// The top of the online leaderboard (the website's showLeaderboard query).
    func leaders(limit: Int = 50) async -> [LeaderRow] {
        guard signedIn else { return [] }
        guard let j = try? await fb.get("leaderboard", query: ["orderBy": "\"rating\"", "limitToLast": String(limit)]),
              let o = j.object else { return [] }
        return o.map { k, v in
            LeaderRow(id: k, name: RingNames.shown(v["displayName"].string, id: k), rating: v["rating"].int ?? Elo.starting,
                      wins: v["wins"].int ?? 0, losses: v["losses"].int ?? 0)
        }
        .sorted { $0.rating > $1.rating }
    }

    /// "Delete my online profile": the rating record, the leaderboard row, then the guest account itself.
    func deleteEverything() async -> Bool {
        busy = true; defer { busy = false }
        do {
            if let uid {
                try await fb.delete("leaderboard/\(uid)")
                try await fb.delete("users/\(uid)")
            }
            try await fb.deleteAccount()
            uid = nil; name = nil; profile = Profile(); profileLoaded = false
            UserDefaults.standard.removeObject(forKey: Self.nameKey)
            return true
        } catch {
            problem = "Couldn't delete your online profile. Check your connection and try again."
            return false
        }
    }
}
