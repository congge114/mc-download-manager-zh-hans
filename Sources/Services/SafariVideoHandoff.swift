import Foundation

// Safari sends only a video ID. Rebuild the destination rather than accepting a URL, flags, cookies, or a playlist.
enum SafariVideoHandoff {
    static let scheme = "mcdmzh-download"
    static let keyName = "safari-one-click.key"

    static func savedKey() -> String? {
        guard let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return nil }
        let file = support.appendingPathComponent("MC Download Manager 简体中文", isDirectory: true)
            .appendingPathComponent(keyName)
        guard let data = try? Data(contentsOf: file), data.count <= 65 else { return nil }
        return String(data: data, encoding: .utf8)?.trimmingCharacters(in: .newlines)
    }

    static func validID(_ id: String) -> Bool {
        let bytes = id.utf8
        return bytes.count == 11 && bytes.allSatisfy {
            (65...90).contains($0) || (97...122).contains($0) || (48...57).contains($0) || $0 == 45 || $0 == 95
        }
    }

    static func destination(_ request: URL, key: String?) -> URL? {
        guard let key, key.utf8.count == 32, key.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) }),
              request.absoluteString.utf8.count <= 100,
              let c = URLComponents(url: request, resolvingAgainstBaseURL: false),
              c.scheme == scheme, c.host == "youtube", c.user == nil, c.password == nil,
              c.port == nil, c.fragment == nil, c.percentEncodedQuery == "key=" + key,
              c.percentEncodedPath.hasPrefix("/") else { return nil }
        let id = String(c.percentEncodedPath.dropFirst())
        guard validID(id) else { return nil }
        return URL(string: "https://www.youtube.com/watch?v=" + id)
    }

    static func matchingID(_ url: URL) -> String? {
        guard let c = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let host = c.host?.lowercased(), ["youtube.com", "www.youtube.com", "m.youtube.com", "youtu.be"].contains(host) else { return nil }
        var id: String?
        if c.path == "/watch", host != "youtu.be" {
            id = c.queryItems?.first(where: { $0.name == "v" })?.value
        } else {
            let parts = c.path.split(separator: "/")
            if host == "youtu.be", parts.count == 1 {
                id = String(parts[0])
            } else if host != "youtu.be", parts.count == 2, ["shorts", "live"].contains(parts[0]) {
                id = String(parts[1])
            }
        }
        guard let id, validID(id) else { return nil }
        return id
    }
}
