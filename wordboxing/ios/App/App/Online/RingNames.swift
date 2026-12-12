import Foundation

/// Ring names: online play never takes a typed name. The game gives every player an adjective, an animal and a number
/// ("Swift Fox 42") from these fixed lists, so no player-written text reaches other players. The lists and the rules are
/// the website's (wordboxing/index.html, RING-NAMES-BEGIN); `node wordboxing/tools/ring-names.mjs --check` fails if they
/// drift, and RingNamesTests checks this file against the website's own answers. Any stored name that isn't one of ours,
/// from before ring names, is shown as the name the game gives that player's id.
enum RingNames {
    static let adjectives = [
        "Agile", "Bold", "Brave", "Breezy", "Bright", "Brisk", "Bubbly", "Calm", "Cheery", "Clever",
        "Cosmic", "Cozy", "Crafty", "Curious", "Daring", "Dapper", "Dashing", "Eager", "Fearless", "Feisty", "Gallant",
        "Gentle", "Golden", "Graceful", "Happy", "Honest", "Jaunty", "Jazzy", "Jolly", "Keen", "Kind", "Lively", "Loyal",
        "Lucky", "Mellow", "Merry", "Mighty", "Nifty", "Nimble", "Noble", "Peppy", "Plucky", "Proud", "Quick", "Quiet",
        "Quirky", "Radiant", "Rapid", "Snappy", "Snowy", "Speedy", "Spry", "Steady", "Stellar", "Sturdy", "Sunny", "Swift",
        "Trusty", "Valiant", "Vivid", "Wise", "Witty", "Zesty", "Zippy",
    ]
    static let animals = [
        "Alpaca", "Badger", "Bear", "Bison", "Bobcat", "Condor", "Crane", "Cricket", "Dolphin", "Eagle",
        "Falcon", "Finch", "Flamingo", "Fox", "Gazelle", "Gecko", "Giraffe", "Hamster", "Hare", "Hawk", "Hedgehog", "Heron",
        "Jaguar", "Kiwi", "Koala", "Lemur", "Leopard", "Lion", "Llama", "Lynx", "Macaw", "Magpie", "Meerkat", "Moose",
        "Narwhal", "Octopus", "Orca", "Osprey", "Ostrich", "Otter", "Owl", "Panda", "Panther", "Parrot", "Pelican",
        "Penguin", "Pony", "Puffin", "Puma", "Rabbit", "Raven", "Rhino", "Robin", "Sparrow", "Stork", "Swan", "Tiger",
        "Toucan", "Turtle", "Wolf", "Wombat", "Wren", "Yak", "Zebra",
    ]
    /// 1 to 99, leaving out numbers with a hateful or crude meaning.
    static let excluded: Set<Int> = [14, 18, 69, 88]
    static let numbers: [Int] = (1...99).filter { !excluded.contains($0) }

    private static let adjectiveSet = Set(adjectives)
    private static let animalSet = Set(animals)

    /// FNV-1a, 32 bits, over the id's UTF-8 bytes: the same number as the website's ringNameHash.
    static func hash(_ id: String) -> UInt32 {
        var h: UInt32 = 0x811c9dc5
        for b in id.utf8 {
            h ^= UInt32(b)
            h = h &* 0x01000193
        }
        return h
    }

    /// The name the game gives this player id, always the same one.
    static func name(for id: String) -> String {
        let h = hash(id)
        let a = UInt32(adjectives.count), b = UInt32(animals.count)
        return "\(adjectives[Int(h % a)]) \(animals[Int((h / a) % b)]) \(numbers[Int((h / (a * b)) % UInt32(numbers.count))])"
    }

    /// A fresh name, for the New name button.
    static func random() -> String {
        "\(adjectives.randomElement()!) \(animals.randomElement()!) \(numbers.randomElement()!)"
    }

    /// True only for a name the game could have given.
    static func isRingName(_ name: String?) -> Bool {
        guard let name else { return false }
        let parts = name.split(separator: " ", omittingEmptySubsequences: false)
        guard parts.count == 3, adjectiveSet.contains(String(parts[0])), animalSet.contains(String(parts[1])) else { return false }
        let n = parts[2]
        guard (1...2).contains(n.count), n.first != "0", n.allSatisfy({ $0.isASCII && $0.isNumber }), let v = Int(n) else { return false }
        return numbers.contains(v)
    }

    /// What to show for a stored name: ours as it is, anything else as the name the game gives that id.
    static func shown(_ stored: String?, id: String?) -> String {
        isRingName(stored) ? stored! : name(for: id ?? "")
    }
}
