import Foundation
import Security

/// The `word-boxing` Firebase project over its REST APIs, with no SDK: guest (anonymous) sign-in through Identity
/// Toolkit, and the Realtime Database through REST and its streaming API. The same project, key and database the
/// website uses (wordboxing/index.html firebaseConfig), so iPhone and web players share one lobby. Nothing about the
/// project's sign-in settings or rules changes for the app.
final class Firebase: @unchecked Sendable {
    /// The website's browser key. It is restricted by API (no referrer lock), so the app can use it as is.
    static let apiKey = "AIzaSyBQVwn8vOrFTzLlm2MYIPBwgZV2xR9AuhM"
    static let databaseURL = URL(string: "https://word-boxing-default-rtdb.firebaseio.com")!

    struct Session: Codable, Equatable {
        var uid: String
        var idToken: String
        var refreshToken: String
        var expires: Date
        var name: String
    }

    enum Failure: LocalizedError {
        case http(Int, String)
        case notSignedIn
        var errorDescription: String? {
            switch self {
            case .http(let code, let body): return "The server said \(code): \(body.prefix(160))"
            case .notSignedIn: return "Not signed in"
            }
        }
    }

    private let http: URLSession
    private let keychainKey: String
    private let lock = NSLock()
    private var _session: Session?

    /// `slot` keeps more than one guest apart (two players in one test run); the app uses the default.
    init(slot: String = "guest") {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 30
        cfg.waitsForConnectivity = false
        http = URLSession(configuration: cfg)
        keychainKey = "com.runmast.wordboxing.\(slot)"
        _session = Keychain.read(keychainKey).flatMap { try? JSONDecoder().decode(Session.self, from: $0) }
    }

    var session: Session? { lock.lock(); defer { lock.unlock() }; return _session }

    private func store(_ s: Session?) {
        lock.lock(); _session = s; lock.unlock()
        if let s, let d = try? JSONEncoder().encode(s) { Keychain.write(keychainKey, d) } else { Keychain.delete(keychainKey) }
    }

    // MARK: Guest sign-in

    /// Signs in as a guest under this ring name: a new anonymous account the first time, the same one after that.
    @discardableResult
    func signIn(name: String) async throws -> Session {
        if var s = session {
            if s.name != name { try await setName(name); s.name = name }
            return s
        }
        let r = try await identity("accounts:signUp", ["returnSecureToken": true])
        var s = Session(uid: r["localId"].string ?? "", idToken: r["idToken"].string ?? "",
                        refreshToken: r["refreshToken"].string ?? "",
                        expires: Date().addingTimeInterval(Double(r["expiresIn"].string ?? "3600") ?? 3600), name: name)
        store(s)
        try await setName(name)
        s.name = name
        return s
    }

    /// The guest's display name, as the website sets it (updateProfile).
    func setName(_ name: String) async throws {
        let token = try await idToken()
        _ = try await identity("accounts:update", ["idToken": .string(token), "displayName": .string(name), "returnSecureToken": false])
        if var s = session { s.name = name; store(s) }
    }

    /// A token that is good for at least another minute.
    func idToken() async throws -> String {
        guard let s = session else { throw Failure.notSignedIn }
        if s.expires.timeIntervalSinceNow > 60 { return s.idToken }
        var req = URLRequest(url: URL(string: "https://securetoken.googleapis.com/v1/token?key=\(Self.apiKey)")!)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        req.httpBody = "grant_type=refresh_token&refresh_token=\(s.refreshToken)".data(using: .utf8)
        let r = try await send(req)
        var n = s
        n.idToken = r["id_token"].string ?? s.idToken
        n.refreshToken = r["refresh_token"].string ?? s.refreshToken
        n.expires = Date().addingTimeInterval(Double(r["expires_in"].string ?? "3600") ?? 3600)
        store(n)
        return n.idToken
    }

    /// Deletes the guest account itself (after the app has removed its data), and forgets it on this phone.
    func deleteAccount() async throws {
        if session != nil {
            let token = try await idToken()
            _ = try await identity("accounts:delete", ["idToken": .string(token)])
        }
        store(nil)
    }

    /// Forgets the guest on this phone without touching the server (tests).
    func forget() { store(nil) }

    private func identity(_ method: String, _ body: [String: JSONValue]) async throws -> JSONValue {
        var req = URLRequest(url: URL(string: "https://identitytoolkit.googleapis.com/v1/\(method)?key=\(Self.apiKey)")!)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONValue.object(body).data()
        return try await send(req)
    }

    // MARK: Database

    private func url(_ path: String, _ query: [String: String] = [:]) async throws -> URL {
        var c = URLComponents(url: Self.databaseURL.appendingPathComponent(path + ".json"), resolvingAgainstBaseURL: false)!
        var items = [URLQueryItem(name: "auth", value: try await idToken())]
        for (k, v) in query.sorted(by: { $0.key < $1.key }) { items.append(URLQueryItem(name: k, value: v)) }
        c.queryItems = items
        return c.url!
    }

    func get(_ path: String, query: [String: String] = [:]) async throws -> JSONValue {
        try await send(URLRequest(url: try await url(path, query)))
    }

    /// Writes a value (the response is the value as stored, server time filled in).
    @discardableResult
    func put(_ path: String, _ value: JSONValue) async throws -> JSONValue { try await write("PUT", path, value) }

    /// Writes several children at once, each a path under `path` (a multi-path update, like the website's update()).
    @discardableResult
    func patch(_ path: String, _ value: [String: JSONValue]) async throws -> JSONValue { try await write("PATCH", path, .object(value)) }

    func delete(_ path: String) async throws { _ = try await write("DELETE", path, nil) }

    private func write(_ method: String, _ path: String, _ value: JSONValue?) async throws -> JSONValue {
        var req = URLRequest(url: try await url(path))
        req.httpMethod = method
        if let value {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try value.data()
        }
        return try await send(req)
    }

    private func send(_ req: URLRequest) async throws -> JSONValue {
        let (data, resp) = try await http.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else { throw Failure.http(code, String(decoding: data, as: UTF8.self)) }
        return data.isEmpty ? .null : ((try? JSONValue.parse(data)) ?? .null)
    }

    // MARK: Streaming

    enum Event: Equatable { case put(String, JSONValue), patch(String, JSONValue) }

    /// Listens to a path the way the website's on('value') does: every change, as put/patch events, until cancelled.
    /// Reconnects by itself (with a fresh token) when the connection drops or the token runs out.
    func listen(_ path: String) -> AsyncStream<Event> {
        AsyncStream { cont in
            let task = Task {
                var wait: UInt64 = 500_000_000
                while !Task.isCancelled {
                    do {
                        var req = URLRequest(url: try await url(path))
                        req.setValue("text/event-stream", forHTTPHeaderField: "Accept")
                        req.timeoutInterval = 120
                        let (bytes, resp) = try await http.bytes(for: req)
                        guard (resp as? HTTPURLResponse)?.statusCode == 200 else { throw Failure.http((resp as? HTTPURLResponse)?.statusCode ?? 0, "stream") }
                        wait = 500_000_000
                        var event = ""
                        streaming: for try await line in bytes.lines {
                            if line.hasPrefix("event:") { event = line.dropFirst(6).trimmingCharacters(in: .whitespaces); continue }
                            guard line.hasPrefix("data:") else { continue }
                            let body = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
                            switch event {
                            case "put", "patch":
                                guard let v = try? JSONValue.parse(Data(body.utf8)) else { continue }
                                let p = v["path"].string ?? "/"
                                cont.yield(event == "put" ? .put(p, v["data"]) : .patch(p, v["data"]))
                            case "auth_revoked", "cancel":
                                break streaming   // reconnect with a fresh token
                            default:
                                continue          // keep-alive
                            }
                        }
                    } catch {
                        if Task.isCancelled { break }
                    }
                    try? await Task.sleep(nanoseconds: wait)
                    wait = min(wait * 2, 8_000_000_000)
                }
                cont.finish()
            }
            cont.onTermination = { _ in task.cancel() }
        }
    }
}

/// The guest's sign-in, kept in the keychain so the same phone keeps the same guest (and rating).
enum Keychain {
    private static func query(_ key: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "wordboxing", kSecAttrAccount as String: key]
    }
    static func read(_ key: String) -> Data? {
        var q = query(key)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: CFTypeRef?
        return SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess ? out as? Data : nil
    }
    static func write(_ key: String, _ data: Data) {
        let q = query(key)
        if SecItemUpdate(q as CFDictionary, [kSecValueData as String: data] as CFDictionary) == errSecItemNotFound {
            var add = q
            add[kSecValueData as String] = data
            add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
            SecItemAdd(add as CFDictionary, nil)
        }
    }
    static func delete(_ key: String) { SecItemDelete(query(key) as CFDictionary) }
}
