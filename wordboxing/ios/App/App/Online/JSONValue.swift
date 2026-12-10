import Foundation

/// A JSON tree, the shape the Realtime Database speaks. The streaming API sends changes as "put this at a path" and
/// "merge these at a path"; the tree applies them so the app always holds the whole game node, as the website's
/// listener does.
enum JSONValue: Codable, Equatable {
    case null
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let b = try? c.decode(Bool.self) { self = .bool(b) }
        else if let n = try? c.decode(Double.self) { self = .number(n) }
        else if let s = try? c.decode(String.self) { self = .string(s) }
        else if let a = try? c.decode([JSONValue].self) { self = .array(a) }
        else { self = .object(try c.decode([String: JSONValue].self)) }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .null: try c.encodeNil()
        case .bool(let b): try c.encode(b)
        case .number(let n):
            if n == n.rounded(), abs(n) < 9e15 { try c.encode(Int64(n)) } else { try c.encode(n) }
        case .string(let s): try c.encode(s)
        case .array(let a): try c.encode(a)
        case .object(let o): try c.encode(o)
        }
    }

    static func parse(_ data: Data) throws -> JSONValue { try JSONDecoder().decode(JSONValue.self, from: data) }
    func data() throws -> Data { try JSONEncoder().encode(self) }

    /// The server's clock, filled in by the database when it stores the value.
    static let serverTime: JSONValue = .object([".sv": .string("timestamp")])

    // MARK: Reading

    subscript(key: String) -> JSONValue {
        switch self {
        case .object(let o): return o[key] ?? .null
        case .array(let a): if let i = Int(key), a.indices.contains(i) { return a[i] }; return .null
        default: return .null
        }
    }

    var isNull: Bool { self == .null }
    var string: String? { if case .string(let s) = self { return s }; return nil }
    var double: Double? { if case .number(let n) = self { return n }; return nil }
    var int: Int? { double.map { Int($0) } }
    var bool: Bool? { if case .bool(let b) = self { return b }; return nil }
    var object: [String: JSONValue]? { if case .object(let o) = self { return o }; return nil }

    /// A list, also when the database hands back an array with gaps as an object keyed "0", "1"…
    var list: [JSONValue] {
        switch self {
        case .array(let a): return a
        case .object(let o):
            let keyed = o.compactMap { k, v in Int(k).map { ($0, v) } }
            guard let top = keyed.map(\.0).max() else { return [] }
            var out = [JSONValue](repeating: .null, count: top + 1)
            for (i, v) in keyed { out[i] = v }
            return out
        default: return []
        }
    }

    // MARK: Changing

    /// "put": replace the value at a path ("/" is the whole tree). A null deletes.
    mutating func put(_ path: String, _ value: JSONValue) {
        let keys = path.split(separator: "/").map(String.init)
        self = Self.setting(self, keys[...], value)
    }

    /// "patch": put each child of the object at path/child.
    mutating func patch(_ path: String, _ value: JSONValue) {
        guard case .object(let o) = value else { return }
        let base = path.hasSuffix("/") ? path : path + "/"
        for (k, v) in o { put(base + k, v) }
    }

    private static func setting(_ node: JSONValue, _ keys: ArraySlice<String>, _ value: JSONValue) -> JSONValue {
        guard let key = keys.first else { return value.pruned }
        var o: [String: JSONValue]
        switch node {
        case .object(let x): o = x
        case .array(let a): o = Dictionary(uniqueKeysWithValues: a.enumerated().map { (String($0.offset), $0.element) })
        default: o = [:]
        }
        let child = setting(o[key] ?? .null, keys.dropFirst(), value)
        if child.isNull { o.removeValue(forKey: key) } else { o[key] = child }
        return o.isEmpty ? .null : .object(o)
    }

    /// Nulls inside an object mean "no child" in the database.
    var pruned: JSONValue {
        switch self {
        case .object(let o):
            let kept = o.compactMapValues { v -> JSONValue? in let p = v.pruned; return p.isNull ? nil : p }
            return kept.isEmpty ? .null : .object(kept)
        case .array(let a): return .array(a.map(\.pruned))
        default: return self
        }
    }
}

extension JSONValue: ExpressibleByStringLiteral, ExpressibleByBooleanLiteral, ExpressibleByIntegerLiteral,
    ExpressibleByArrayLiteral, ExpressibleByDictionaryLiteral, ExpressibleByNilLiteral {
    init(stringLiteral v: String) { self = .string(v) }
    init(booleanLiteral v: Bool) { self = .bool(v) }
    init(integerLiteral v: Int) { self = .number(Double(v)) }
    init(arrayLiteral elements: JSONValue...) { self = .array(elements) }
    init(dictionaryLiteral elements: (String, JSONValue)...) { self = .object(Dictionary(elements, uniquingKeysWith: { $1 })) }
    init(nilLiteral: ()) { self = .null }
    init(_ s: String?) { self = s.map { .string($0) } ?? .null }
    init(_ n: Int) { self = .number(Double(n)) }
    init(_ b: Bool) { self = .bool(b) }
    init(_ bs: [Bool]) { self = .array(bs.map { .bool($0) }) }
    init(_ ss: [String]) { self = .array(ss.map { .string($0) }) }
}
