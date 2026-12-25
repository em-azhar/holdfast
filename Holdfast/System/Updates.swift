import Foundation

/// Asks GitHub whether there is a newer version. It only tells: nothing is downloaded or installed.
@MainActor
final class UpdateChecker: ObservableObject {
    enum State: Equatable {
        case idle, checking, current, failed
        case newer(String, URL)
    }

    @Published private(set) var state: State = .idle

    nonisolated static let feed = URL(string: "https://api.github.com/repos/em-azhar/holdfast/releases/latest")!
    nonisolated static let page = URL(string: "https://github.com/em-azhar/holdfast/releases/latest")!
    nonisolated static let day: TimeInterval = 24 * 60 * 60

    let version: String
    private let defaults: UserDefaults
    private let fetch: () async throws -> Data
    private static let lastKey = "lastUpdateCheck"

    init(version: String = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0",
         defaults: UserDefaults = .standard, fetch: @escaping () async throws -> Data = UpdateChecker.ask) {
        self.version = version
        self.defaults = defaults
        self.fetch = fetch
    }

    /// The daily look. Does nothing when it has already been done today.
    func checkIfDue(now: Date = Date()) async {
        let last = defaults.object(forKey: Self.lastKey) as? Date
        if let last, now >= last, now.timeIntervalSince(last) < Self.day { return }
        await check(now: now)
    }

    func check(now: Date = Date()) async {
        guard state != .checking else { return }
        let before = state
        state = .checking
        guard let data = try? await fetch(), let r = try? JSONDecoder().decode(Release.self, from: data) else {
            // Being offline must not hide a new version that was already found.
            if case .newer = before { state = before } else { state = .failed }
            return
        }
        defaults.set(now, forKey: Self.lastKey)
        state = Self.isNewer(r.tag_name, than: version)
            ? .newer(Self.numbers(r.tag_name)!.map(String.init).joined(separator: "."), Self.safePage(r.html_url)) : .current
    }

    private struct Release: Decodable {
        var tag_name: String
        var html_url: String?
    }

    /// "v1.10" is newer than "1.9". Anything that is not a plain version number never counts as newer.
    nonisolated static func isNewer(_ a: String, than b: String) -> Bool {
        guard var x = numbers(a), var y = numbers(b) else { return false }
        while x.count < y.count { x.append(0) }
        while y.count < x.count { y.append(0) }
        return y.lexicographicallyPrecedes(x)
    }

    nonisolated static func numbers(_ s: String) -> [Int]? {
        let t = s.hasPrefix("v") ? String(s.dropFirst()) : s
        let parts = t.split(separator: ".", omittingEmptySubsequences: false).map { Int($0) }
        guard !parts.isEmpty, parts.allSatisfy({ $0 != nil && $0! >= 0 }) else { return nil }
        return parts.map { $0! }
    }

    /// Only ever opens this project's own pages, whatever the answer says.
    nonisolated static func safePage(_ s: String?) -> URL {
        guard let s, let u = URL(string: s), u.scheme == "https", u.host() == "github.com",
              u.path().hasPrefix("/em-azhar/holdfast/") else { return page }
        return u
    }

    /// No cookies, nothing stored, and a name that says nothing about this Mac.
    nonisolated static func ask() async throws -> Data {
        let c = URLSessionConfiguration.ephemeral
        c.httpCookieStorage = nil
        c.urlCache = nil
        c.timeoutIntervalForRequest = 15
        var r = URLRequest(url: feed)
        r.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        r.setValue("Holdfast", forHTTPHeaderField: "User-Agent")
        r.setValue("en", forHTTPHeaderField: "Accept-Language")
        let session = URLSession(configuration: c)
        defer { session.finishTasksAndInvalidate() }
        let (data, answer) = try await session.data(for: r)
        guard (answer as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return data
    }
}
