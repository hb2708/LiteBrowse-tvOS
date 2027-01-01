import Foundation
import CoreGraphics

enum ControlMode: String, Codable {
    case cursor
    case scroll

    var label: String {
        switch self {
        case .cursor: return "Cursor"
        case .scroll: return "Scroll"
        }
    }

    var systemImage: String {
        switch self {
        case .cursor: return "cursorarrow"
        case .scroll: return "arrow.up.and.down"
        }
    }
}

enum UserAgentMode: String, Codable, CaseIterable {
    case desktop
    case mobile

    var label: String {
        switch self {
        case .desktop: return "Desktop"
        case .mobile: return "Mobile"
        }
    }

    var userAgentString: String {
        switch self {
        case .desktop:
            return "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.2 Safari/605.1.15"
        case .mobile:
            return "Mozilla/5.0 (iPhone; CPU iPhone OS 18_2 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.2 Mobile/15E148 Safari/604.1"
        }
    }
}

enum ZoomLevel {
    static let options: [CGFloat] = [0.75, 1.0, 1.25, 1.5, 1.75, 2.0]

    static func percentageString(_ scale: CGFloat) -> String {
        "\(Int((scale * 100).rounded()))%"
    }

    static func stepped(from current: CGFloat, delta: Int) -> CGFloat {
        let nearestIndex = options.enumerated().min(by: {
            abs($0.element - current) < abs($1.element - current)
        })?.offset ?? 1
        let targetIndex = max(0, min(options.count - 1, nearestIndex + delta))
        return options[targetIndex]
    }
}

struct Bookmark: Identifiable, Codable, Equatable {
    var id: UUID
    var title: String
    var urlString: String

    init(id: UUID = UUID(), title: String, urlString: String) {
        self.id = id
        self.title = title
        self.urlString = urlString
    }

    var hostDisplay: String {
        guard let host = URL(string: urlString)?.host else { return urlString }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }

    var initialLetter: String {
        let source = title.isEmpty ? hostDisplay : title
        return String(source.prefix(1)).uppercased()
    }

    static let defaults: [Bookmark] = [
        Bookmark(title: "Google", urlString: "https://www.google.com"),
        Bookmark(title: "Wikipedia", urlString: "https://www.wikipedia.org"),
        Bookmark(title: "YouTube", urlString: "https://www.youtube.com"),
        Bookmark(title: "GitHub", urlString: "https://github.com"),
        Bookmark(title: "Reddit", urlString: "https://www.reddit.com"),
        Bookmark(title: "Hacker News", urlString: "https://news.ycombinator.com"),
    ]
}

struct WebTextInputRequest: Identifiable, Equatable {
    let id = UUID()
    let token: String
    let label: String
    let placeholder: String
    let initialValue: String
    let isPassword: Bool
    let isMultiline: Bool
}

enum URLNormalizer {
    private static let queryAllowed: CharacterSet = {
        var cs = CharacterSet.urlQueryAllowed
        cs.remove(charactersIn: "&+=#%?")
        return cs
    }()

    static func normalize(_ raw: String) -> URL? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let lower = trimmed.lowercased()
        if lower.hasPrefix("http://") || lower.hasPrefix("https://") {
            return URL(string: trimmed)
        }

        if looksLikeURL(trimmed) {
            let scheme = isLocalAddress(lower) ? "http://" : "https://"
            return URL(string: scheme + trimmed)
        }

        let encoded = trimmed.addingPercentEncoding(withAllowedCharacters: queryAllowed) ?? trimmed
        return URL(string: "https://www.google.com/search?q=\(encoded)")
    }

    private static func looksLikeURL(_ text: String) -> Bool {
        if text.contains(where: { $0.isWhitespace }) { return false }
        let lower = text.lowercased()
        if lower == "localhost" || lower.hasPrefix("localhost:") || lower.hasPrefix("localhost/") {
            return true
        }
        let hostPart = text.split(separator: "/", maxSplits: 1).first.map(String.init) ?? text
        let hostOnly = hostPart.split(separator: ":", maxSplits: 1).first.map(String.init) ?? hostPart
        if hostOnly.contains(".") && !hostOnly.hasPrefix(".") && !hostOnly.hasSuffix(".") {
            return true
        }
        return false
    }

    private static func isLocalAddress(_ lower: String) -> Bool {
        if lower.hasPrefix("localhost") || lower.hasPrefix("127.") || lower.hasPrefix("10.") || lower.hasPrefix("192.168.") {
            return true
        }
        if lower.hasPrefix("172.") {
            let parts = lower.split(separator: ".")
            if parts.count >= 2, let second = Int(parts[1]), (16...31).contains(second) {
                return true
            }
        }
        let host = lower.split(separator: "/", maxSplits: 1).first.map(String.init) ?? lower
        let hostOnly = host.split(separator: ":", maxSplits: 1).first.map(String.init) ?? host
        return hostOnly.hasSuffix(".local")
    }
}
