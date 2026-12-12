import Foundation

/// The website's game record at `games/<CODE>`, read from the database tree. Field names are the website's
/// (wordboxing/index.html createGame / joinGame / submitWord / endTurn / handleRoundWin…), including its `odid` spelling
/// for the player's sign-in id, so iPhone and web clients read and write the same record.
struct GameNode: Equatable {
    struct Player: Equatable {
        var deviceId = ""
        var odid: String?
        var displayName = "Player"
        var rating = Elo.starting
        var word = ""
        var score = 0
        var wins = 0
        var revealed = [Bool](repeating: false, count: Rules.length)
        var connected = false
        var lastSeen: Double?
        var ready = false
        var plannedWords: [String] = []
        var readyForNextRound = false
        var wantsRematch = false
        var exited = false

        init() {}
        init(_ j: JSONValue) {
            deviceId = j["deviceId"].string ?? ""
            odid = j["odid"].string
            // Only a name the game gave is shown; anything else (from before ring names) shows as the name the game
            // gives this player's id. An empty seat keeps the website's "Waiting...".
            let raw = j["displayName"].string
            let id = j["odid"].string.flatMap { $0.isEmpty ? nil : $0 } ?? deviceId
            displayName = (raw == GameNode.waiting && id.isEmpty) ? GameNode.waiting : RingNames.shown(raw, id: id)
            rating = j["rating"].int ?? Elo.starting
            word = j["word"].string ?? ""
            score = j["score"].int ?? 0
            wins = j["wins"].int ?? 0
            let r = j["revealed"].list.map { $0.bool ?? false }
            revealed = (0..<Rules.length).map { $0 < r.count ? r[$0] : false }
            connected = j["connected"].bool ?? false
            lastSeen = j["lastSeen"].double
            ready = j["ready"].bool ?? false
            plannedWords = j["plannedWords"].list.compactMap(\.string)
            readyForNextRound = j["readyForNextRound"].bool ?? false
            wantsRematch = j["wantsRematch"].bool ?? false
            exited = j["exited"].bool ?? false
        }
    }

    var status = "waiting"
    var mode: Mode?
    var round = 1
    var currentTurn: Corner?
    var isRated = false
    var isPublic = false
    var createdAt: Double?
    var red = Player()
    var blue = Player()
    var forfeitedBy: Corner?
    var disconnectWinner: Corner?

    init() {}
    init?(_ j: JSONValue) {
        guard j.object != nil else { return nil }
        status = j["status"].string ?? "waiting"
        mode = j["mode"].string.flatMap(Mode.init(rawValue:))
        round = j["round"].int ?? 1
        currentTurn = j["currentTurn"].string.flatMap(Corner.init(rawValue:))
        isRated = j["isRated"].bool ?? false
        isPublic = j["isPublic"].bool ?? false
        createdAt = j["createdAt"].double
        red = Player(j["red"])
        blue = Player(j["blue"])
        forfeitedBy = j["forfeitedBy"].string.flatMap(Corner.init(rawValue:))
        disconnectWinner = j["disconnectWinner"].string.flatMap(Corner.init(rawValue:))
    }

    subscript(c: Corner) -> Player { c == .red ? red : blue }

    /// The website's name for an empty seat.
    static let waiting = "Waiting..."

    /// A fresh player record, as createGame writes the host's (and the empty seat).
    static func newPlayer(deviceId: String, uid: String?, name: String, rating: Int, connected: Bool) -> JSONValue {
        [
            "deviceId": .string(deviceId), "odid": JSONValue(uid), "displayName": .string(name), "rating": JSONValue(rating),
            "word": "", "score": 0, "wins": 0, "revealed": JSONValue([Bool](repeating: false, count: Rules.length)),
            "guessedLetters": .array([]), "connected": JSONValue(connected), "ready": false,
        ]
    }
}

/// A public match waiting in the lobby (`lobby/<CODE>`).
struct LobbyEntry: Identifiable, Equatable {
    var id: String { code }
    var code: String
    var hostId: String
    var hostName: String
    var hostRating: Int
    var createdAt: Double

    init?(code: String, _ j: JSONValue) {
        guard j.object != nil else { return nil }
        self.code = code
        hostId = j["hostId"].string ?? ""
        hostName = RingNames.shown(j["hostName"].string, id: hostId.isEmpty ? code : hostId)
        hostRating = j["hostRating"].int ?? Elo.starting
        createdAt = j["createdAt"].double ?? 0
    }
}

/// A row of the online leaderboard (`leaderboard/<uid>`).
struct LeaderRow: Identifiable, Equatable {
    var id: String
    var name: String
    var rating: Int
    var wins: Int
    var losses: Int
}

/// Five letters without I or O (they look like 1 and 0), as the website's generateGameCode makes them.
enum GameCode {
    static let letters = Array("ABCDEFGHJKLMNPQRSTUVWXYZ")
    static func make() -> String { String((0..<5).map { _ in letters.randomElement()! }) }
    static func clean(_ s: String) -> String {
        String(s.uppercased().filter { letters.contains($0) }.prefix(5))
    }
}
