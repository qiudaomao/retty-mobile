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

    private struct GhManifestDTO: Decodable {
        let tag_name: String?
        let name: String?
        let body: String?
        let published_at: String?
        let html_url: String?
        let draft: Bool?
        let history: [GhReleaseDTO]?
    }

    private struct CachedResponse {
        let etag: String?
        let data: Data
    }

    private static let cacheLock = NSLock()
    private static var etagCache: [String: CachedResponse] = [:]

    private static func cachedResponse(for key: String) -> CachedResponse? {
        cacheLock.lock()
        defer { cacheLock.unlock() }
        return etagCache[key]
    }

    private static func storeCachedResponse(_ entry: CachedResponse, for key: String) {
        cacheLock.lock()
        defer { cacheLock.unlock() }
        if etagCache.count > 24 {
            etagCache.removeAll()
        }
        etagCache[key] = entry
    }

    private static func httpGetCached(
        url: URL,
        accept: String,
        isGitHubApi: Bool
    ) async throws -> (Int, Data) {
        let key = url.absoluteString
        let cached = cachedResponse(for: key)
        var req = URLRequest(url: url)
        req.timeoutInterval = 20
        req.cachePolicy = .reloadIgnoringLocalCacheData
        req.setValue(accept, forHTTPHeaderField: "Accept")
        req.setValue("Retty-iOS", forHTTPHeaderField: "User-Agent")
        if isGitHubApi {
            req.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")
        }
        if let etag = cached?.etag, !etag.isEmpty {
            req.setValue(etag, forHTTPHeaderField: "If-None-Match")
        }

        let (data, response) = try await URLSession.shared.data(for: req)
        guard let http = response as? HTTPURLResponse else {
            return (200, data)
        }
        if http.statusCode == 304, let cached {
            return (200, cached.data)
        }
        if (200...299).contains(http.statusCode) {
            let etag = http.value(forHTTPHeaderField: "ETag")
            if let etag, !etag.isEmpty {
                storeCachedResponse(CachedResponse(etag: etag, data: data), for: key)
            }
        }
        return (http.statusCode, data)
    }

    private static func mapReleaseDTOs(_ list: [GhReleaseDTO]) -> [ReleaseHistoryEntry] {
        list.compactMap { dto in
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

    /// Fetch recent published releases using a 3-tier zero-API-rate-limit strategy:
    /// 1. Static `latest.json` release asset (`history` array in raw Markdown)
    /// 2. Public `releases.atom` Atom feed (converted cleanly to Markdown)
    /// 3. Fallback to `api.github.com/repos/{repo}/releases` (with ETag `If-None-Match` cache).
    static func fetchRecentReleases(
        repo: String = defaultRepo,
        limit: Int = 12
    ) async throws -> [ReleaseHistoryEntry] {
        let cleanRepo = repo.trimmingCharacters(in: CharacterSet(charactersIn: "/ \t\n\r"))
        let perPage = max(1, min(30, limit))

        // Tier 1: Static `latest.json` release asset (zero API quota)
        if let manifestURL = URL(string: "https://github.com/\(cleanRepo)/releases/latest/download/latest.json"),
           let (status, data) = try? await httpGetCached(url: manifestURL, accept: "application/json", isGitHubApi: false),
           status == 200,
           let manifest = try? JSONDecoder().decode(GhManifestDTO.self, from: data)
        {
            if let hist = manifest.history, !hist.isEmpty {
                let mapped = Array(mapReleaseDTOs(hist).prefix(perPage))
                if !mapped.isEmpty { return mapped }
            } else if let tag = manifest.tag_name, !tag.isEmpty {
                let single = GhReleaseDTO(
                    tag_name: tag,
                    name: manifest.name,
                    body: manifest.body,
                    published_at: manifest.published_at,
                    html_url: manifest.html_url,
                    draft: manifest.draft
                )
                let mapped = mapReleaseDTOs([single])
                if !mapped.isEmpty { return mapped }
            }
        }

        // Tier 2: Public GitHub `releases.atom` feed (zero API quota)
        if let atomURL = URL(string: "https://github.com/\(cleanRepo)/releases.atom"),
           let (status, data) = try? await httpGetCached(url: atomURL, accept: "application/atom+xml,text/xml", isGitHubApi: false),
           status == 200,
           let xml = String(data: data, encoding: .utf8)
        {
            let parsed = parseReleasesAtom(xml, limit: perPage)
            if !parsed.isEmpty {
                return parsed
            }
        }

        // Tier 3: Fallback to GitHub REST API (with ETag cache)
        guard let url = URL(string: "https://api.github.com/repos/\(cleanRepo)/releases?per_page=\(perPage)") else {
            throw URLError(.badURL)
        }
        let (status, data) = try await httpGetCached(
            url: url,
            accept: "application/vnd.github+json",
            isGitHubApi: true
        )
        if !(200...299).contains(status) {
            throw NSError(
                domain: "RettyReleaseNotes",
                code: status,
                userInfo: [NSLocalizedDescriptionKey: "GitHub API returned HTTP \(status)"]
            )
        }
        let decoded = try JSONDecoder().decode([GhReleaseDTO].self, from: data)
        return mapReleaseDTOs(decoded)
    }

    private static func xmlUnescape(_ raw: String) -> String {
        guard raw.contains("&") else { return raw }
        var out = ""
        out.reserveCapacity(raw.count)
        var idx = raw.startIndex
        while idx < raw.endIndex {
            if raw[idx] == "&", let semi = raw[idx...].firstIndex(of: ";") {
                let ent = String(raw[raw.index(after: idx)..<semi])
                let decoded: String?
                switch ent {
                case "amp": decoded = "&"
                case "lt": decoded = "<"
                case "gt": decoded = ">"
                case "quot": decoded = "\""
                case "apos": decoded = "'"
                case "nbsp": decoded = " "
                default:
                    if ent.hasPrefix("#x") || ent.hasPrefix("#X"),
                       let code = UInt32(ent.dropFirst(2), radix: 16),
                       let scalar = UnicodeScalar(code)
                    {
                        decoded = String(scalar)
                    } else if ent.hasPrefix("#"),
                              let code = UInt32(ent.dropFirst(1), radix: 10),
                              let scalar = UnicodeScalar(code)
                    {
                        decoded = String(scalar)
                    } else {
                        decoded = nil
                    }
                }
                if let decoded {
                    out.append(decoded)
                    idx = raw.index(after: semi)
                    continue
                }
            }
            out.append(raw[idx])
            idx = raw.index(after: idx)
        }
        return out
    }

    private static func extractXmlAttr(_ tagBody: String, attr: String) -> String? {
        for q in ["\"", "'"] {
            let pat = "\(attr)=\(q)"
            if let r = tagBody.range(of: pat) {
                let after = tagBody[r.upperBound...]
                if let end = after.range(of: q) {
                    return String(after[..<end.lowerBound])
                }
            }
        }
        return nil
    }

    private static func extractXmlTag(_ block: String, tag: String) -> String? {
        guard let openStart = block.range(of: "<\(tag)") else { return nil }
        let afterOpen = block[openStart.upperBound...]
        guard let gt = afterOpen.firstIndex(of: ">") else { return nil }
        let bodyStart = afterOpen.index(after: gt)
        guard let closeRange = block[bodyStart...].range(of: "</\(tag)>") else { return nil }
        return String(block[bodyStart..<closeRange.lowerBound])
    }

    private static func htmlToMarkdown(_ html: String) -> String {
        var out = ""
        out.reserveCapacity(html.count)
        var idx = html.startIndex
        var inPre = false
        var linkHref: String? = nil

        while idx < html.endIndex {
            if html[idx] == "<", let gt = html[idx...].firstIndex(of: ">") {
                let tagRaw = html[html.index(after: idx)..<gt].trimmingCharacters(in: .whitespacesAndNewlines)
                let closing = tagRaw.hasPrefix("/")
                let body = tagRaw
                    .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                let name = body.split(whereSeparator: \.isWhitespace).first.map { $0.lowercased() } ?? ""
                switch (closing, name) {
                case (false, "h1"): out += "\n\n# "
                case (false, "h2"): out += "\n\n## "
                case (false, "h3"): out += "\n\n### "
                case (false, "h4"), (false, "h5"), (false, "h6"): out += "\n\n#### "
                case (true, "h1"), (true, "h2"), (true, "h3"), (true, "h4"), (true, "h5"), (true, "h6"): out += "\n"
                case (false, "p"): out += "\n\n"
                case (true, "p"): out += "\n"
                case (false, "br"): out += "\n"
                case (false, "hr"): out += "\n\n---\n\n"
                case (false, "li"): out += "\n- "
                case (true, "ul"), (true, "ol"): out += "\n"
                case (false, "blockquote"): out += "\n> "
                case (true, "blockquote"): out += "\n"
                case (false, "strong"), (false, "b"), (true, "strong"), (true, "b"): out += "**"
                case (false, "em"), (false, "i"), (true, "em"), (true, "i"): out += "*"
                case (false, "pre"):
                    inPre = true
                    out += "\n```\n"
                case (true, "pre"):
                    inPre = false
                    out += "\n```\n"
                case (false, "code") where !inPre, (true, "code") where !inPre:
                    out += "`"
                case (false, "a"):
                    if let href = extractXmlAttr(body, attr: "href") {
                        linkHref = xmlUnescape(href)
                        out += "["
                    }
                case (true, "a"):
                    if let href = linkHref {
                        linkHref = nil
                        out += "](\(href))"
                    }
                default:
                    break
                }
                idx = html.index(after: gt)
                continue
            }
            let nextLt = html[idx...].firstIndex(of: "<") ?? html.endIndex
            let chunk = xmlUnescape(String(html[idx..<nextLt]))
            if inPre {
                out += chunk
            } else {
                let norm = chunk.replacingOccurrences(of: "\r\n", with: "\n")
                if norm.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    if !out.isEmpty && !out.hasSuffix("\n") && !out.hasSuffix(" ") {
                        out += " "
                    }
                } else {
                    out += norm
                }
            }
            idx = nextLt
        }

        var lines: [String] = []
        var prevBlank = true
        for rawLine in out.components(separatedBy: "\n") {
            let line = rawLine.replacingOccurrences(of: "\\s+$", with: "", options: .regularExpression)
            if line.isEmpty {
                if !prevBlank {
                    lines.append("")
                    prevBlank = true
                }
            } else {
                lines.append(line)
                prevBlank = false
            }
        }
        while lines.last?.isEmpty == true {
            lines.removeLast()
        }
        return lines.joined(separator: "\n")
    }

    private static func parseReleasesAtom(_ xml: String, limit: Int) -> [ReleaseHistoryEntry] {
        var out: [ReleaseHistoryEntry] = []
        var searchStart = xml.startIndex
        while out.count < limit,
              let openRange = xml[searchStart...].range(of: "<entry>"),
              let closeRange = xml[openRange.upperBound...].range(of: "</entry>")
        {
            let entry = String(xml[openRange.upperBound..<closeRange.lowerBound])
            searchStart = closeRange.upperBound

            var htmlUrl = ""
            if let linkRange = entry.range(of: "<link "),
               let gt = entry[linkRange.lowerBound...].firstIndex(of: ">"),
               let href = extractXmlAttr(String(entry[linkRange.lowerBound..<gt]), attr: "href")
            {
                htmlUrl = xmlUnescape(href)
            }

            var tagName = ""
            if let tagRange = htmlUrl.range(of: "/releases/tag/") {
                let after = htmlUrl[tagRange.upperBound...]
                let rawTag = after.split(whereSeparator: { $0 == "?" || $0 == "#" || $0 == "/" }).first.map(String.init) ?? ""
                tagName = rawTag.removingPercentEncoding ?? rawTag
            }
            if tagName.isEmpty, let idText = extractXmlTag(entry, tag: "id") {
                tagName = idText.split(separator: "/").last.map(String.init)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            }
            guard !tagName.isEmpty else { continue }

            let ver = tagName.hasPrefix("v") || tagName.hasPrefix("V") ? String(tagName.dropFirst()) : tagName
            let titleRaw = extractXmlTag(entry, tag: "title").map { xmlUnescape($0).trimmingCharacters(in: .whitespacesAndNewlines) } ?? ""
            let published = extractXmlTag(entry, tag: "updated")?
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .split(separator: "T")
                .first
                .map(String.init) ?? ""
            let notes = extractXmlTag(entry, tag: "content").map { htmlToMarkdown(xmlUnescape($0)) } ?? ""

            out.append(
                ReleaseHistoryEntry(
                    id: tagName,
                    version: ver,
                    tagName: tagName,
                    releaseName: titleRaw.isEmpty ? tagName : titleRaw,
                    notes: notes,
                    publishedAt: published,
                    htmlUrl: htmlUrl
                )
            )
        }
        return out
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
