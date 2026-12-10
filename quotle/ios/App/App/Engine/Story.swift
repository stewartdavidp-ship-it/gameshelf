import Foundation

/// quotle.info's research record for one quote (https://quotle.info/data/quotes/<slug>.json): where the words come from,
/// the fact-check (who it gets wrongly credited to), the story behind it and the author. Every field is optional, so a
/// record the site later extends still reads.
struct Story: Decodable, Equatable, Sendable {
    struct Answer: Decodable, Equatable, Sendable { var label: String?; var authorName: String?; var sourceLine: String? }
    struct Item: Decodable, Equatable, Sendable { var scope: String?; var who: String?; var tag: String?; var why: String? }
    struct Check: Decodable, Equatable, Sendable { var heading: String?; var intro: String?; var items: [Item]? }
    struct Context: Decodable, Equatable, Sendable {
        var heading: String?
        var lead: [String]
        enum CodingKeys: String, CodingKey { case heading, lead }
        init(from d: Decoder) throws {
            let c = try d.container(keyedBy: CodingKeys.self)
            heading = try? c.decode(String.self, forKey: .heading)
            if let many = try? c.decode([String].self, forKey: .lead) { lead = many }
            else if let one = try? c.decode(String.self, forKey: .lead) { lead = [one] }
            else { lead = [] }
        }
    }
    struct Author: Decodable, Equatable, Sendable { var name: String?; var slug: String?; var metaLine: String?; var bio: String? }

    var quoteSlug: String?
    var dayNumber: Int?
    var confidence: String?
    var creditedTo: String?
    var answer: Answer?
    var misattribution: Check?
    var context: Context?
    var author: Author?

    /// The game's other people that the fact-check says this quote gets wrongly credited to. Only names in the game's
    /// own list can be guessed, so only those count; items about a related idea or an older precursor aren't a mix-up
    /// of these words. The website's quoteMixupNames, rule for rule.
    func mixupNames(for quote: Quote, authors: [String]) -> [String] {
        let items = misattribution?.items ?? []
        let skip = try! NSRegularExpression(pattern: "related|precursor|kindred|the idea|concept|different quote|variant",
                                            options: [.caseInsensitive])
        let byKey = Dictionary(authors.map { (Self.nameKey($0), $0) }, uniquingKeysWith: { a, _ in a })
        var names: [String] = []
        for item in items {
            let about = Rich.text(item.tag ?? "") + " " + Rich.text(item.scope ?? "")
            if skip.firstMatch(in: about, range: NSRange(about.startIndex..., in: about)) != nil { continue }
            for part in Self.splitNames(item.who ?? "") {
                if let name = byKey[Self.nameKey(Rich.text(part))], name != quote.author, !names.contains(name) { names.append(name) }
            }
        }
        return names
    }

    /// The research says these aren't quite the words, or the attribution is disputed: the after-game story says so.
    var isVerified: Bool { confidence == "verified" }

    /// "Right person, but not quite these words" when the research names the same person.
    func rightPerson(_ quote: Quote) -> Bool {
        Self.nameKey(Rich.text(answer?.authorName ?? "")) == Self.nameKey(quote.author)
            || Self.nameKey(creditedTo ?? "") == Self.nameKey(quote.author)
    }

    /// Lowercase letters only, as the website compares names.
    static func nameKey(_ s: String) -> String {
        String(s.lowercased().unicodeScalars.filter { ("a"..."z").contains($0) }.map(Character.init))
    }

    /// The website splits "who" on "/", ";", "," and " and ".
    static func splitNames(_ who: String) -> [String] {
        who.replacingOccurrences(of: " and ", with: "\u{1}")
            .split(whereSeparator: { $0 == "/" || $0 == ";" || $0 == "," || $0 == "\u{1}" })
            .map(String.init)
    }
}

/// The light HTML in quotle.info's records (em, strong, links, named entities) as styled text, and as plain text.
enum Rich {
    static func text(_ html: String) -> String {
        String(attributed(html).characters).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Keeps bold, italics and https links (relative ones resolved against quotle.info); drops every other tag.
    static func attributed(_ html: String) -> AttributedString {
        var out = AttributedString()
        var bold = 0, italic = 0
        var links: [URL?] = []
        var i = html.startIndex
        var buffer = ""
        func flush() {
            guard !buffer.isEmpty else { return }
            var piece = AttributedString(decode(buffer))
            var intent: InlinePresentationIntent = []
            if bold > 0 { intent.insert(.stronglyEmphasized) }
            if italic > 0 { intent.insert(.emphasized) }
            if !intent.isEmpty { piece.inlinePresentationIntent = intent }
            if let url = links.last ?? nil { piece.link = url }
            out += piece
            buffer = ""
        }
        while i < html.endIndex {
            if html[i] == "<", let close = html[i...].firstIndex(of: ">") {
                flush()
                let tag = html[html.index(after: i)..<close].trimmingCharacters(in: .whitespaces)
                let closing = tag.hasPrefix("/")
                let name = tag.drop(while: { $0 == "/" }).prefix(while: { $0.isLetter }).lowercased()
                switch name {
                case "strong", "b": bold += closing ? -1 : 1
                case "em", "i": italic += closing ? -1 : 1
                case "a":
                    if closing { if !links.isEmpty { links.removeLast() } } else { links.append(href(in: tag)) }
                case "br": buffer += "\n"
                case "p": if closing { buffer += "\n" }
                default: break
                }
                bold = max(0, bold); italic = max(0, italic)
                i = html.index(after: close)
            } else {
                buffer.append(html[i])
                i = html.index(after: i)
            }
        }
        flush()
        return out
    }

    private static func href(in tag: String) -> URL? {
        guard let r = tag.range(of: #"href\s*=\s*"([^"]*)""#, options: .regularExpression) else { return nil }
        let raw = tag[r].split(separator: "\"", omittingEmptySubsequences: false).dropFirst().first.map(String.init) ?? ""
        guard let url = URL(string: decode(raw), relativeTo: URL(string: "https://quotle.info/")!)?.absoluteURL,
              url.scheme == "https" else { return nil }
        return url
    }

    private static let named: [String: String] = [
        "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": "\u{00A0}",
        "rsquo": "\u{2019}", "lsquo": "\u{2018}", "rdquo": "\u{201D}", "ldquo": "\u{201C}",
        "mdash": "\u{2014}", "ndash": "\u{2013}", "hellip": "\u{2026}", "middot": "\u{00B7}", "eacute": "é",
        "egrave": "è", "aacute": "á", "agrave": "à", "oacute": "ó", "uuml": "ü", "ouml": "ö", "auml": "ä", "ccedil": "ç",
        "iacute": "í", "ntilde": "ñ", "times": "×", "deg": "°", "frac12": "½", "prime": "′", "Prime": "″",
    ]

    static func decode(_ s: String) -> String {
        guard s.contains("&") else { return s }
        var out = ""
        var i = s.startIndex
        while i < s.endIndex {
            if s[i] == "&", let semi = s[i...].prefix(12).firstIndex(of: ";") {
                let name = String(s[s.index(after: i)..<semi])
                var value: String?
                if name.hasPrefix("#x") || name.hasPrefix("#X") {
                    value = UInt32(name.dropFirst(2), radix: 16).flatMap(Unicode.Scalar.init).map { String(Character($0)) }
                } else if name.hasPrefix("#") {
                    value = UInt32(name.dropFirst()).flatMap(Unicode.Scalar.init).map { String(Character($0)) }
                } else {
                    value = named[name]
                }
                if let value { out += value; i = s.index(after: semi); continue }
            }
            out.append(s[i])
            i = s.index(after: i)
        }
        return out
    }
}
