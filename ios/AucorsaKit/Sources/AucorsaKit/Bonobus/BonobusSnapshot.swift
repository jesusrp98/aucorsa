import Foundation

/// The bonobus the iPhone app holds, as `BonobusSyncCubit` sends it to the watch.
///
/// Only carries what the phone already downloaded. The AUCORSA session that
/// fetches the movement history never leaves the phone, so `movements` is the
/// history the phone last showed, or nil when it never loaded one.
public struct BonobusSnapshot: Codable, Hashable, Sendable {
    public static let currentVersion = 1

    public enum Provider: String, Codable, Sendable {
        case aucorsa, consorcio
    }

    public let version: Int
    public let provider: Provider
    public let id: String
    public var name: String?
    public var balance: String?
    /// Milliseconds since 1970, as Dart's `millisecondsSinceEpoch` writes it.
    public var lastUpdated: Double?
    public var movements: [BonobusMovement]?

    public init(version: Int = currentVersion, provider: Provider, id: String, name: String? = nil,
                balance: String? = nil, lastUpdated: Date? = nil, movements: [BonobusMovement]? = nil) {
        self.version = version
        self.provider = provider
        self.id = id
        self.name = name
        self.balance = balance
        self.lastUpdated = lastUpdated.map { $0.timeIntervalSince1970 * 1000 }
        self.movements = movements
    }

    public var lastUpdatedDate: Date? {
        get { lastUpdated.map { Date(timeIntervalSince1970: $0 / 1000) } }
        set { lastUpdated = newValue.map { $0.timeIntervalSince1970 * 1000 } }
    }

    /// Decodes a payload, rejecting versions this build does not understand.
    public static func decode(_ data: Data?) -> BonobusSnapshot? {
        guard let data, let snapshot = try? JSONDecoder().decode(Self.self, from: data),
              snapshot.version == currentVersion else { return nil }
        return snapshot
    }
}

/// One row of the AUCORSA movement history, in the site's own words.
public struct BonobusMovement: Codable, Hashable, Sendable {
    public enum Activation: String, Codable, Sendable {
        case activated, pending
    }

    public enum Kind: Sendable {
        case topUp, transfer, journey, other
    }

    public let date: String
    public let time: String
    public let operation: String
    public let amount: String
    /// Only top-ups carry one.
    public let activation: Activation?

    public init(date: String, time: String, operation: String, amount: String, activation: Activation? = nil) {
        self.date = date
        self.time = time
        self.operation = operation
        self.amount = amount
        self.activation = activation
    }

    /// Mirrors `_MovementTile` in `aucorsa_movements_page.dart`.
    public var kind: Kind {
        let operation = operation.lowercased()
        if operation.contains("recarga") { return .topUp }
        if operation.contains("transbordo") { return .transfer }
        if operation.contains("validaci") { return .journey }
        return .other
    }

    public var isPending: Bool { kind == .topUp && activation == .pending }

    /// The amount with the sign the app shows: top-ups add, transfers are free.
    public var signedAmount: String {
        let unsigned = amount.replacingOccurrences(of: #"^[+\-−]\s*"#, with: "", options: .regularExpression)
        switch kind {
        case .topUp: return "+" + unsigned
        case .transfer: return unsigned
        case .journey, .other: return "−" + unsigned
        }
    }

    /// The site writes dates as `dd-MM-yyyy` or `dd/MM/yyyy`, times as `HH:mm`.
    public func day(in calendar: Calendar = .current) -> Date? {
        Self.parse(date, format: ["dd-MM-yyyy", "dd/MM/yyyy"], calendar: calendar)
    }

    public func moment(in calendar: Calendar = .current) -> Date? {
        Self.parse("\(date) \(time)", format: ["dd-MM-yyyy HH:mm", "dd/MM/yyyy HH:mm"], calendar: calendar)
    }

    private static func parse(_ value: String, format: [String], calendar: Calendar) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.isLenient = false
        for pattern in format {
            formatter.dateFormat = pattern
            if let date = formatter.date(from: value) { return date }
        }
        return nil
    }
}

/// The card details the public AUCORSA recharge form returns for a number.
public struct BonobusCard: Hashable, Sendable {
    public let title: String
    public let balance: String

    public init(title: String, balance: String) {
        self.title = title
        self.balance = balance
    }
}

/// Port of `AucorsaCardParser.parseCard`, without an HTML parser: the form is
/// a small fragment and only two elements matter.
public enum BonobusCardParser {
    public static func parse(_ html: String) -> BonobusCard? {
        guard let title = text(ofClass: "card-number-content", in: html), !title.isEmpty,
              let balance = text(ofClass: "card-real-balance", in: html), !balance.isEmpty
        else { return nil }
        return BonobusCard(title: titleCased(title), balance: balance)
    }

    static func text(ofClass name: String, in html: String) -> String? {
        let pattern = #"<(\w+)[^>]*class\s*=\s*["'][^"']*\b"# + NSRegularExpression.escapedPattern(for: name)
            + #"\b[^"']*["'][^>]*>(.*?)</\1\s*>"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators]),
              let match = regex.firstMatch(in: html, range: NSRange(html.startIndex..., in: html)),
              let inner = Range(match.range(at: 2), in: html) else { return nil }
        let stripped = html[inner].replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        return decodeEntities(stripped)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static let namedEntities = [
        "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": " ", "euro": "€",
        "aacute": "á", "eacute": "é", "iacute": "í", "oacute": "ó", "uacute": "ú", "ntilde": "ñ", "uuml": "ü",
        "Aacute": "Á", "Eacute": "É", "Iacute": "Í", "Oacute": "Ó", "Uacute": "Ú", "Ntilde": "Ñ", "Uuml": "Ü",
        "ordf": "ª", "ordm": "º",
    ]

    static func decodeEntities(_ value: String) -> String {
        guard value.contains("&"),
              let regex = try? NSRegularExpression(pattern: "&(#x[0-9a-fA-F]+|#[0-9]+|[A-Za-z]+);") else { return value }
        var result = ""
        var cursor = value.startIndex
        for match in regex.matches(in: value, range: NSRange(value.startIndex..., in: value)) {
            guard let whole = Range(match.range, in: value), let body = Range(match.range(at: 1), in: value) else { continue }
            result += value[cursor..<whole.lowerBound]
            let entity = String(value[body])
            let scalar: UnicodeScalar? = if entity.hasPrefix("#x") {
                UInt32(entity.dropFirst(2), radix: 16).flatMap(UnicodeScalar.init)
            } else if entity.hasPrefix("#") {
                UInt32(entity.dropFirst()).flatMap(UnicodeScalar.init)
            } else {
                nil
            }
            result += scalar.map { String(Character($0)) } ?? namedEntities[entity] ?? String(value[whole])
            cursor = whole.upperBound
        }
        return result + value[cursor...]
    }

    private static func titleCased(_ value: String) -> String {
        value.lowercased().split(whereSeparator: \.isWhitespace)
            .map { $0.prefix(1).uppercased() + $0.dropFirst() }
            .joined(separator: " ")
    }
}
