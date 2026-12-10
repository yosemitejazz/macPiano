import Foundation

// MARK: - Versions (semver with pre-releases: 1.0.0-rc1 < 1.0.0-rc2 < 1.0.0 < 1.0.1)

struct AppVersion: Comparable, Equatable {
    enum Part: Equatable {
        case num(Int)
        case text(String)
        // Semver: numeric identifiers sort before alphanumeric ones.
        static func < (a: Part, b: Part) -> Bool {
            switch (a, b) {
            case let (.num(x), .num(y)): return x < y
            case let (.text(x), .text(y)): return x < y
            case (.num, .text): return true
            case (.text, .num): return false
            }
        }
    }

    var core: [Int]        // major, minor, patch
    var pre: [Part]        // empty = final release

    var isPrerelease: Bool { !pre.isEmpty }

    // Parses tags and version strings robustly: "v1.0.0-rc1", "1.0.0-rc.1", "1.0.0 RC1", "1.0.0RC1", "V1.2", "1.0.0+build5".
    static func parse(_ raw: String) -> AppVersion? {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let plus = s.firstIndex(of: "+") { s = String(s[..<plus]) }   // build metadata never counts
        for prefix in ["version", "release", "v"] where s.hasPrefix(prefix) {
            s = String(s.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
            break
        }
        let pattern = "^(\\d+)(?:\\.(\\d+))?(?:\\.(\\d+))?(?:(?:[-_ ]+|(?=[a-z]))([a-z0-9][a-z0-9._-]*))?$"
        guard let re = try? NSRegularExpression(pattern: pattern),
              let m = re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) else { return nil }
        func group(_ i: Int) -> String? {
            guard let r = Range(m.range(at: i), in: s) else { return nil }
            return String(s[r])
        }
        guard let major = group(1).flatMap({ Int($0) }) else { return nil }
        let core = [major, group(2).flatMap { Int($0) } ?? 0, group(3).flatMap { Int($0) } ?? 0]
        return AppVersion(core: core, pre: group(4).map(parts) ?? [])
    }

    // "rc.1" and "rc1" both become [text rc, num 1].
    private static func parts(_ s: String) -> [Part] {
        var out: [Part] = []
        for token in s.split(whereSeparator: { ".-_".contains($0) }) {
            var current = ""
            var digits = false
            func flush() {
                guard !current.isEmpty else { return }
                out.append(digits ? .num(Int(current) ?? 0) : .text(current))
                current = ""
            }
            for ch in token {
                let isDigit = ch.isNumber
                if !current.isEmpty && isDigit != digits { flush() }
                digits = isDigit
                current.append(ch)
            }
            flush()
        }
        return out
    }

    static func < (a: AppVersion, b: AppVersion) -> Bool {
        if a.core != b.core { return a.core.lexicographicallyPrecedes(b.core) }
        if a.pre.isEmpty != b.pre.isEmpty { return !a.pre.isEmpty }   // a pre-release sorts below its final release
        for (x, y) in zip(a.pre, b.pre) where x != y { return x < y }
        return a.pre.count < b.pre.count
    }

    // "1.0.0" or "1.0.0 RC1"
    var display: String {
        var s = core.map(String.init).joined(separator: ".")
        if !pre.isEmpty {
            var label = ""
            var previousText = false
            for p in pre {
                switch p {
                case .text(let t): label += (label.isEmpty || previousText ? "" : ".") + t.uppercased(); previousText = true
                case .num(let n): label += (previousText ? "" : ".") + String(n); previousText = false
                }
            }
            s += " " + label
        }
        return s
    }

    // The running app: CFBundleShortVersionString (numeric) plus the MacPianoPrerelease label (RC1, empty for a final release).
    static var current: AppVersion {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "1.0.0"
        let label = (info?["MacPianoPrerelease"] as? String ?? "").trimmingCharacters(in: .whitespaces)
        return parse(label.isEmpty ? short : short + "-" + label) ?? AppVersion(core: [1, 0, 0], pre: [])
    }
    static var currentBuild: String { Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1" }
    // "1.0.0 RC1 (172)"
    static var currentDisplay: String { current.display + " (" + currentBuild + ")" }
    static var isBeta: Bool { current.isPrerelease }
}

// MARK: - GitHub releases

struct GitHubRelease: Decodable, Equatable {
    struct Asset: Decodable, Equatable {
        let name: String
        let browserDownloadUrl: URL
    }
    let tagName: String
    let name: String?
    let body: String?
    let draft: Bool
    let prerelease: Bool
    let htmlUrl: URL
    let assets: [Asset]

    var version: AppVersion? { AppVersion.parse(tagName) }

    // The .dmg if there is one, else the .zip, else the release page in the browser.
    var downloadURL: URL {
        for ext in [".dmg", ".zip"] {
            if let a = assets.first(where: { $0.name.lowercased().hasSuffix(ext) }) { return a.browserDownloadUrl }
        }
        return htmlUrl
    }
    var title: String {
        let n = (name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return n.isEmpty ? tagName : n
    }
}

enum UpdateError: LocalizedError, Equatable {
    case offline
    case rateLimited
    case http(Int)
    case unreadable

    var errorDescription: String? {
        switch self {
        case .offline: return "macPiano could not reach GitHub. Check your internet connection and try again."
        case .rateLimited: return "GitHub is limiting requests from this network right now. Try again in a little while."
        case .http(let code): return "GitHub answered with an error (HTTP " + String(code) + "). Try again later."
        case .unreadable: return "GitHub's answer could not be read. Try again later."
        }
    }
}

// The 'Include Beta Releases' menu choice. Until the user picks, it follows the running build: ON for a pre-release
// (RC1), OFF for a final release. After that the saved choice sticks.
enum BetaPreference {
    static let key = "s.includeBetaReleases"
    static func isOn(defaults: UserDefaults = .standard, runningIsPrerelease: Bool = AppVersion.isBeta) -> Bool {
        defaults.object(forKey: key) == nil ? runningIsPrerelease : defaults.bool(forKey: key)
    }
    static func set(_ on: Bool, defaults: UserDefaults = .standard) { defaults.set(on, forKey: key) }
}

enum UpdateLogic {
    static let releasesURL = URL(string: "https://api.github.com/repos/yosemitejazz/macPiano/releases?per_page=30")!

    // Turns an HTTP answer into releases (no network here, so tests can feed fixtures).
    static func releases(status: Int, rateLimitRemaining: String?, data: Data) throws -> [GitHubRelease] {
        if status == 429 || (status == 403 && rateLimitRemaining == "0") { throw UpdateError.rateLimited }
        guard (200..<300).contains(status) else { throw UpdateError.http(status) }
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        do { return try decoder.decode([GitHubRelease].self, from: data) } catch { throw UpdateError.unreadable }
    }

    // The newest release that is newer than `current`, or nil if the app is up to date.
    // includeBeta ON considers pre-releases and finals; OFF considers finals only (a running pre-release is then only
    // offered a newer final, e.g. 1.0.0 > 1.0.0-rc1). Drafts and unparsable tags are skipped.
    static func newest(in releases: [GitHubRelease], than current: AppVersion, includeBeta: Bool) -> GitHubRelease? {
        var best: (GitHubRelease, AppVersion)?
        for r in releases where !r.draft {
            guard let v = r.version else { continue }
            if !includeBeta && (r.prerelease || v.isPrerelease) { continue }
            if best == nil || v > best!.1 { best = (r, v) }
        }
        guard let (release, version) = best, version > current else { return nil }
        return release
    }

    static func fetch(url: URL = releasesURL, session: URLSession = .shared) async throws -> [GitHubRelease] {
        var request = URLRequest(url: url, timeoutInterval: 15)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("macPiano", forHTTPHeaderField: "User-Agent")
        request.cachePolicy = .reloadIgnoringLocalCacheData
        let data: Data
        let response: URLResponse
        do { (data, response) = try await session.data(for: request) } catch { throw UpdateError.offline }
        let http = response as? HTTPURLResponse
        return try releases(status: http?.statusCode ?? 200,
                            rateLimitRemaining: http?.value(forHTTPHeaderField: "x-ratelimit-remaining"), data: data)
    }
}

// MARK: - Release notes (Markdown body -> simple blocks; inline Markdown is rendered with AttributedString)

enum ReleaseNotes {
    enum Block: Equatable {
        case heading(String)
        case bullet(String)
        case paragraph(String)
    }

    static func blocks(from body: String) -> [Block] {
        var out: [Block] = []
        for raw in body.replacingOccurrences(of: "\r\n", with: "\n").split(separator: "\n", omittingEmptySubsequences: true) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty { continue }
            if line.hasPrefix("#") {
                out.append(.heading(line.drop(while: { $0 == "#" }).trimmingCharacters(in: .whitespaces)))
            } else if let first = line.first, "-*+".contains(first), line.dropFirst().first == " " {
                out.append(.bullet(String(line.dropFirst(2)).trimmingCharacters(in: .whitespaces)))
            } else {
                out.append(.paragraph(line))
            }
        }
        return out
    }

    static func attributed(_ markdown: String) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        return (try? AttributedString(markdown: markdown, options: options)) ?? AttributedString(markdown)
    }
}
