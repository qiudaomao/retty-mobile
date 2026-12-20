import Foundation

struct ReleaseHistoryEntry: Identifiable, Equatable {
    let id: String
    let version: String
    let tagName: String
    let releaseName: String
    let notes: String
    let publishedAt: String
    let htmlUrl: String
}

enum ReleaseNotesService {
    static let defaultRepo = "qiudaomao/retty-mobile"

    private struct GhReleaseDTO: Decodable {
        let tag_name: String
        let name: String?
        let body: String?
        let published_at: String?
        let html_url: String?
        let draft: Bool?
    }

    static func fetchRecentReleases(
        repo: String = defaultRepo,
        limit: Int = 12
    ) async throws -> [ReleaseHistoryEntry] {
        let cleanRepo = repo.trimmingCharacters(in: CharacterSet(charactersIn: "/ \t\n\r"))
        let perPage = max(1, min(30, limit))
        guard let url = URL(string: "https://api.github.com/repos/\(cleanRepo)/releases?per_page=\(perPage)") else {
            throw URLError(.badURL)
        }
        var req = URLRequest(url: url)
        req.timeoutInterval = 20
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")
        req.setValue("Retty-iOS", forHTTPHeaderField: "User-Agent")

        let (data, response) = try await URLSession.shared.data(for: req)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw NSError(
                domain: "RettyReleaseNotes",
                code: http.statusCode,
                userInfo: [NSLocalizedDescriptionKey: "GitHub API returned HTTP \(http.statusCode)"]
            )
        }
        let decoded = try JSONDecoder().decode([GhReleaseDTO].self, from: data)
        return decoded.compactMap { dto in
            if dto.draft == true { return nil }
            let tag = dto.tag_name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !tag.isEmpty else { return nil }
            let ver = tag.hasPrefix("v") || tag.hasPrefix("V") ? String(tag.dropFirst()) : tag
            let name = dto.name?.trimmingCharacters(in: .whitespacesAndNewlines)
            let published = (dto.published_at ?? "").split(separator: "T").first.map(String.init) ?? ""
            return ReleaseHistoryEntry(
                id: tag,
                version: ver,
                tagName: tag,
                releaseName: (name?.isEmpty == false) ? name! : tag,
                notes: (dto.body ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
                publishedAt: published,
                htmlUrl: dto.html_url ?? ""
            )
        }
    }

    /// Extract the matching language section (`en-US` first half, `zh-CN` second half) from
    /// bilingual GitHub release notes.
    static func selectLocalizedReleaseNotes(_ raw: String, isZh: Bool) -> String {
        let normalized = raw.replacingOccurrences(of: "\r\n", with: "\n")
        let body = stripAfterEndMarker(normalized)

        if let (enRaw, zhRaw) = splitByZhMarker(body) {
            let en = cleanSection(enRaw)
            let zh = cleanSection(zhRaw)
            if !en.isEmpty && !zh.isEmpty {
                return isZh ? zh : en
            }
        }

        if let (enRaw, zhRaw) = splitByHrHeuristic(body) {
            let en = cleanSection(enRaw)
            let zh = cleanSection(zhRaw)
            if !en.isEmpty && !zh.isEmpty {
                return isZh ? zh : en
            }
        }

        return cleanSection(body)
    }

    private static func stripAfterEndMarker(_ s: String) -> String {
        let lines = s.components(separatedBy: "\n")
        if let idx = lines.firstIndex(where: {
            let t = $0.trimmingCharacters(in: .whitespaces).lowercased()
            return t == "<!-- lang:end -->" || t == "<!-- lang:common -->"
        }) {
            return lines.prefix(idx).joined(separator: "\n")
        }
        return s
    }

    private static func splitByZhMarker(_ s: String) -> (String, String)? {
        let lines = s.components(separatedBy: "\n")
        guard let idx = lines.firstIndex(where: {
            let t = $0.trimmingCharacters(in: .whitespaces).lowercased()
            return t == "<!-- lang:zh-cn -->"
                || t == "<!-- lang:zh -->"
                || t == "<!-- zh-cn -->"
                || t == "<!-- lang:zh-hans -->"
        }) else {
            return nil
        }
        let en = lines.prefix(idx).joined(separator: "\n")
        let zh = lines.dropFirst(idx + 1).joined(separator: "\n")
        return (en, zh)
    }

    private static func isHrLine(_ line: String) -> Bool {
        let t = line.trimmingCharacters(in: .whitespaces)
        guard t.count >= 3 else { return false }
        return t.allSatisfy { $0 == "-" } || t.allSatisfy { $0 == "*" } || t.allSatisfy { $0 == "_" }
    }

    private static func countCjk(_ s: String) -> Int {
        var count = 0
        for scalar in s.unicodeScalars {
            let v = scalar.value
            if (0x4E00...0x9FFF).contains(v) || (0x3400...0x4DBF).contains(v) {
                count += 1
            }
        }
        return count
    }

    private static func splitByHrHeuristic(_ s: String) -> (String, String)? {
        let lines = s.components(separatedBy: "\n")
        for i in lines.indices where isHrLine(lines[i]) {
            let before = lines.prefix(i).joined(separator: "\n")
            let after = lines.dropFirst(i + 1).joined(separator: "\n")
            if countCjk(before) < 4 && countCjk(after) >= 6 {
                return (before, after)
            }
        }
        return nil
    }

    private static func cleanSection(_ s: String) -> String {
        var lines = s.components(separatedBy: "\n")
        while let first = lines.first {
            let t = first.trimmingCharacters(in: .whitespaces)
            let low = t.lowercased()
            if t.isEmpty || isHrLine(t) || low == "<!-- lang:en-us -->" || low == "<!-- lang:en -->" || low == "<!-- en-us -->" {
                lines.removeFirst()
            } else {
                break
            }
        }
        while let last = lines.last {
            let t = last.trimmingCharacters(in: .whitespaces)
            if t.isEmpty || isHrLine(t) {
                lines.removeLast()
            } else {
                break
            }
        }
        return lines.joined(separator: "\n")
    }
}
