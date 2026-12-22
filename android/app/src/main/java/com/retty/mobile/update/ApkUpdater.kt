package com.retty.mobile.update

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import org.json.JSONArray
import org.json.JSONObject
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileOutputStream
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest
import java.util.concurrent.ConcurrentHashMap

data class ReleaseUpdate(
    val version: String,
    val tagName: String,
    val releaseName: String,
    val notes: String,
    val htmlUrl: String,
    val assetName: String,
    val assetApiUrl: String,
    val assetBrowserUrl: String,
    val assetSize: Long,
    val sha256AssetApiUrl: String?,
    val sha256AssetBrowserUrl: String?,
)

data class ReleaseHistoryEntry(
    val version: String,
    val tagName: String,
    val releaseName: String,
    val notes: String,
    val publishedAt: String,
    val htmlUrl: String,
)

sealed class UpdateCheckOutcome {
    data class UpToDate(val current: String, val latest: String) : UpdateCheckOutcome()
    data class Available(val update: ReleaseUpdate) : UpdateCheckOutcome()
}

sealed class UpdateStatus {
    data object Idle : UpdateStatus()
    data object Checking : UpdateStatus()
    data class UpToDate(val latest: String) : UpdateStatus()
    data class Available(val update: ReleaseUpdate) : UpdateStatus()
    data class Downloading(
        val update: ReleaseUpdate,
        val downloadedBytes: Long,
        val totalBytes: Long,
    ) : UpdateStatus()
    data class Verifying(val update: ReleaseUpdate) : UpdateStatus()
    data class ReadyToInstall(val update: ReleaseUpdate, val apkFile: File) : UpdateStatus()
    data class NeedsInstallPermission(val update: ReleaseUpdate, val apkFile: File) : UpdateStatus()
    data class Error(val message: String) : UpdateStatus()
}

data class SemVer(
    val major: Long,
    val minor: Long,
    val patch: Long,
    val pre: String?,
) : Comparable<SemVer> {
    override fun compareTo(other: SemVer): Int {
        if (major != other.major) return major.compareTo(other.major)
        if (minor != other.minor) return minor.compareTo(other.minor)
        if (patch != other.patch) return patch.compareTo(other.patch)
        return when {
            pre == null && other.pre == null -> 0
            pre == null -> 1 // stable > pre-release
            other.pre == null -> -1
            else -> pre.compareTo(other.pre)
        }
    }

    companion object {
        fun parse(raw: String): SemVer? {
            val cleaned = raw.trim().trimStart('v', 'V').substringBefore('+')
            if (cleaned.isEmpty()) return null
            val dashIdx = cleaned.indexOf('-')
            val core = if (dashIdx >= 0) cleaned.substring(0, dashIdx) else cleaned
            val pre = if (dashIdx >= 0) cleaned.substring(dashIdx + 1).ifBlank { null } else null
            val parts = core.split('.')
            val major = parts.getOrNull(0)?.toLongOrNull() ?: return null
            val minor = parts.getOrNull(1)?.toLongOrNull() ?: 0L
            val patch = parts.getOrNull(2)?.toLongOrNull() ?: 0L
            return SemVer(major, minor, patch, pre)
        }
    }
}

object ApkUpdater {
    const val DEFAULT_REPO = "qiudaomao/retty-mobile"
    private const val USER_AGENT = "Retty-Android-Updater"
    private const val MAX_APK_BYTES = 250L * 1024L * 1024L
    private data class CachedHttpResponse(val etag: String?, val body: String)
    private val etagCache = ConcurrentHashMap<String, CachedHttpResponse>()

    fun currentAppVersion(context: Context): String {
        return runCatching {
            @Suppress("DEPRECATION")
            val info = context.packageManager.getPackageInfo(context.packageName, 0)
            info.versionName?.takeIf { it.isNotBlank() } ?: "0.1.6"
        }.getOrDefault("0.1.6")
    }

    fun isNewerVersion(current: String, candidate: String): Boolean {
        val normalizedCurrent = current.trim().removeSuffix("-debug")
        val cur = SemVer.parse(normalizedCurrent)
        val cand = SemVer.parse(candidate)
        return if (cur != null && cand != null) {
            cand > cur
        } else {
            val a = normalizedCurrent.trimStart('v', 'V')
            val b = candidate.trim().trimStart('v', 'V')
            b.isNotEmpty() && b != a
        }
    }

    fun normalizeRepo(raw: String): String {
        val trimmed = raw.trim()
            .removePrefix("https://github.com/")
            .removePrefix("http://github.com/")
            .removeSuffix(".git")
            .trim('/')
        val parts = trimmed.split('/').filter { it.isNotBlank() }
        return if (parts.size >= 2) "${parts[0]}/${parts[1]}" else DEFAULT_REPO
    }

    fun checkLatestRelease(
        context: Context,
        repoRaw: String,
        token: String?,
    ): UpdateCheckOutcome {
        val repo = normalizeRepo(repoRaw)
        val current = currentAppVersion(context)

        // Tier 1: Static release manifest `latest.json` (zero API rate limit)
        val manifestUrl = "https://github.com/$repo/releases/latest/download/latest.json"
        val tier1 = runCatching {
            val (code, body) = httpGetText(manifestUrl, token = null, accept = "application/json")
            if (code in 200..299 && body.trimStart().startsWith("{")) {
                parseReleaseOutcomeFromJson(JSONObject(body), repo, current)
            } else {
                null
            }
        }.getOrNull()
        if (tier1 != null) return tier1

        // Tier 2: Zero-API static web redirect + SHA256SUMS.txt + releases.atom
        val tier2 = runCatching {
            val tagName = resolveLatestTagViaRedirect(repo) ?: return@runCatching null
            val latestVersion = tagName.trimStart('v', 'V')
            if (!isNewerVersion(current, latestVersion)) {
                return@runCatching UpdateCheckOutcome.UpToDate(current = current, latest = latestVersion)
            }
            val sumsUrl = "https://github.com/$repo/releases/download/$tagName/SHA256SUMS.txt"
            val (sCode, sBody) = httpGetText(sumsUrl, token = null, accept = "text/plain")
            val hasSums = sCode in 200..299
            val sumsNames = if (hasSums) extractSha256SumsNames(sBody) else emptyList()
            val syntheticAssets = JSONArray()
            for (name in sumsNames) {
                syntheticAssets.put(
                    JSONObject()
                        .put("name", name)
                        .put("url", "")
                        .put("browser_download_url", "https://github.com/$repo/releases/download/$tagName/$name")
                        .put("size", 0L),
                )
            }
            var bestApk = pickBestApkAsset(syntheticAssets)
            if (bestApk == null) {
                val fallbackName = "Retty-android-universal.apk"
                val fallbackUrl = "https://github.com/$repo/releases/download/$tagName/$fallbackName"
                if (httpHeadOk(fallbackUrl)) {
                    bestApk = JSONObject()
                        .put("name", fallbackName)
                        .put("url", "")
                        .put("browser_download_url", fallbackUrl)
                        .put("size", 0L)
                }
            }
            if (bestApk == null) return@runCatching null

            val atomEntry = runCatching {
                val (aCode, aXml) = httpGetText(
                    "https://github.com/$repo/releases.atom",
                    token = null,
                    accept = "application/atom+xml,text/xml",
                )
                if (aCode in 200..299) {
                    parseReleasesAtom(aXml, 10).firstOrNull { it.tagName.equals(tagName, ignoreCase = true) }
                } else {
                    null
                }
            }.getOrNull()

            UpdateCheckOutcome.Available(
                ReleaseUpdate(
                    version = latestVersion,
                    tagName = tagName,
                    releaseName = atomEntry?.releaseName ?: tagName,
                    notes = atomEntry?.notes ?: "",
                    htmlUrl = "https://github.com/$repo/releases/tag/$tagName",
                    assetName = bestApk.optString("name", "Retty-android-universal.apk"),
                    assetApiUrl = "",
                    assetBrowserUrl = bestApk.optString("browser_download_url", ""),
                    assetSize = bestApk.optLong("size", 0L),
                    sha256AssetApiUrl = null,
                    sha256AssetBrowserUrl = if (hasSums) sumsUrl else null,
                ),
            )
        }.getOrNull()
        if (tier2 != null) return tier2

        // Tier 3: Fallback to GitHub REST API (supports private repos with token)
        val releaseJson = fetchLatestReleaseJson(repo, token)
        return parseReleaseOutcomeFromJson(releaseJson, repo, current)
    }

    private fun parseReleaseOutcomeFromJson(
        releaseJson: JSONObject,
        repo: String,
        current: String,
    ): UpdateCheckOutcome {
        val tagName = releaseJson.optString("tag_name", "").trim()
        if (tagName.isEmpty()) error("GitHub release has no tag_name")
        val latestVersion = tagName.trimStart('v', 'V')

        if (!isNewerVersion(current, latestVersion)) {
            return UpdateCheckOutcome.UpToDate(current = current, latest = latestVersion)
        }

        val assets = releaseJson.optJSONArray("assets") ?: JSONArray()
        val bestApk = pickBestApkAsset(assets)
            ?: error("Release $tagName does not contain an .apk asset")
        val shaAsset = findSha256Asset(assets)

        val update = ReleaseUpdate(
            version = latestVersion,
            tagName = tagName,
            releaseName = releaseJson.optString("name", "").ifBlank { tagName },
            notes = releaseJson.optString("body", "").trim(),
            htmlUrl = releaseJson.optString("html_url", "https://github.com/$repo/releases/tag/$tagName"),
            assetName = bestApk.optString("name", "Retty.apk"),
            assetApiUrl = bestApk.optString("url", ""),
            assetBrowserUrl = bestApk.optString("browser_download_url", ""),
            assetSize = bestApk.optLong("size", 0L),
            sha256AssetApiUrl = shaAsset?.optString("url", "")?.takeIf { it.isNotBlank() },
            sha256AssetBrowserUrl = shaAsset?.optString("browser_download_url", "")?.takeIf { it.isNotBlank() },
        )
        return UpdateCheckOutcome.Available(update)
    }

    private fun extractSha256SumsNames(sumsText: String): List<String> {
        val names = mutableListOf<String>()
        for (rawLine in sumsText.lines()) {
            val line = rawLine.trim()
            if (line.isEmpty() || line.startsWith("#")) continue
            val parts = line.split(Regex("\\s+"), limit = 2)
            if (parts.size == 2 && parts[0].length == 64) {
                val cleaned = parts[1].trim().removePrefix("*").removePrefix("./")
                if (cleaned.isNotEmpty()) names.add(cleaned)
            }
        }
        return names
    }

    private fun resolveLatestTagViaRedirect(repo: String): String? {
        val url = URL("https://github.com/$repo/releases/latest")
        val conn = (url.openConnection() as HttpURLConnection).apply {
            instanceFollowRedirects = false
            connectTimeout = 15_000
            readTimeout = 20_000
            requestMethod = "HEAD"
            setRequestProperty("User-Agent", USER_AGENT)
        }
        try {
            val code = conn.responseCode
            if (code in setOf(301, 302, 303, 307, 308)) {
                val loc = conn.getHeaderField("Location") ?: return null
                val idx = loc.indexOf("/releases/tag/")
                if (idx >= 0) {
                    val raw = loc.substring(idx + "/releases/tag/".length)
                        .substringBefore('?')
                        .substringBefore('#')
                        .substringBefore('/')
                        .trim()
                    if (raw.isNotEmpty()) return Uri.decode(raw)
                }
            }
            return null
        } finally {
            conn.disconnect()
        }
    }

    private fun httpHeadOk(urlStr: String): Boolean {
        return runCatching {
            val conn = openFollowingRedirects(urlStr, token = null, accept = "*/*", method = "HEAD")
            try {
                conn.responseCode in 200..299
            } finally {
                conn.disconnect()
            }
        }.getOrDefault(false)
    }

    private fun fetchLatestReleaseJson(repo: String, token: String?): JSONObject {
        val latestUrl = "https://api.github.com/repos/$repo/releases/latest"
        val (code, body) = httpGetText(latestUrl, token = token, accept = "application/vnd.github+json")
        if (code in 200..299) {
            return JSONObject(body)
        }
        // Fallback: if /releases/latest is 404 (e.g. only pre-releases published), inspect /releases
        if (code == 404) {
            val listUrl = "https://api.github.com/repos/$repo/releases?per_page=8"
            val (listCode, listBody) = httpGetText(listUrl, token = token, accept = "application/vnd.github+json")
            if (listCode in 200..299) {
                val arr = JSONArray(listBody)
                for (i in 0 until arr.length()) {
                    val item = arr.optJSONObject(i) ?: continue
                    if (item.optBoolean("draft", false)) continue
                    val assets = item.optJSONArray("assets") ?: continue
                    if (pickBestApkAsset(assets) != null) {
                        return item
                    }
                }
                error("No published Android APK release found in $repo")
            }
            if (token.isNullOrBlank()) {
                error("No public release found in $repo (HTTP 404 — if this repo is private, add a GitHub token in Settings)")
            }
            error("Repository or release not found in $repo (HTTP 404)")
        }
        if (code == 401 || code == 403) {
            error("GitHub API authorization/rate-limit error (HTTP $code)")
        }
        error("GitHub API error (HTTP $code)")
    }

    private fun pickBestApkAsset(assets: JSONArray): JSONObject? {
        val apkAssets = mutableListOf<JSONObject>()
        for (i in 0 until assets.length()) {
            val obj = assets.optJSONObject(i) ?: continue
            val name = obj.optString("name", "")
            if (name.endsWith(".apk", ignoreCase = true)) {
                apkAssets.add(obj)
            }
        }
        if (apkAssets.isEmpty()) return null
        if (apkAssets.size == 1) return apkAssets[0]

        val abis = Build.SUPPORTED_ABIS.map { it.lowercase() }
        // 1. Exact ABI match (e.g. arm64-v8a)
        for (abi in abis) {
            apkAssets.firstOrNull { it.optString("name", "").lowercase().contains(abi) }?.let { return it }
            if (abi.contains("arm64")) {
                apkAssets.firstOrNull {
                    val n = it.optString("name", "").lowercase()
                    n.contains("arm64") || n.contains("aarch64")
                }?.let { return it }
            }
        }
        // 2. Universal APK
        apkAssets.firstOrNull {
            val n = it.optString("name", "").lowercase()
            n.contains("universal") || (!n.contains("x86") && !n.contains("armeabi"))
        }?.let { return it }

        return apkAssets[0]
    }

    private fun findSha256Asset(assets: JSONArray): JSONObject? {
        for (i in 0 until assets.length()) {
            val obj = assets.optJSONObject(i) ?: continue
            val n = obj.optString("name", "").lowercase()
            if (n == "sha256sums.txt" || n == "sha256sums" || n.endsWith(".sha256")) {
                return obj
            }
        }
        return null
    }

    fun downloadAndVerifyApk(
        context: Context,
        update: ReleaseUpdate,
        token: String?,
        onProgress: (downloaded: Long, total: Long) -> Unit,
        onVerifying: () -> Unit,
    ): File {
        val updatesDir = File(context.cacheDir, "updates").apply { mkdirs() }
        // Clean up older downloaded APKs
        updatesDir.listFiles()?.forEach { old ->
            runCatching { old.delete() }
        }

        val safeName = update.assetName.replace(Regex("[^A-Za-z0-9._-]"), "_").ifBlank { "Retty.apk" }
        val partFile = File(updatesDir, "$safeName.part")
        val finalFile = File(updatesDir, safeName)

        val useApiAsset = !token.isNullOrBlank() && update.assetApiUrl.isNotBlank()
        val downloadUrl = if (useApiAsset) update.assetApiUrl else update.assetBrowserUrl.ifBlank { update.assetApiUrl }
        val accept = if (useApiAsset) "application/octet-stream" else "*/*"

        val conn = openFollowingRedirects(downloadUrl, token = token, accept = accept)
        val sha256 = MessageDigest.getInstance("SHA-256")
        try {
            val code = conn.responseCode
            if (code !in 200..299) {
                error("Failed to download APK (HTTP $code)")
            }
            val total = conn.contentLengthLong.takeIf { it > 0 } ?: update.assetSize
            var downloaded = 0L
            var lastReported = 0L
            onProgress(0L, total)

            conn.inputStream.use { input ->
                FileOutputStream(partFile).use { output ->
                    val buf = ByteArray(32 * 1024)
                    while (true) {
                        val n = input.read(buf)
                        if (n <= 0) break
                        downloaded += n
                        if (downloaded > MAX_APK_BYTES) {
                            error("APK exceeds maximum size limit")
                        }
                        sha256.update(buf, 0, n)
                        output.write(buf, 0, n)
                        if (downloaded - lastReported >= 64 * 1024 || (total > 0 && downloaded >= total)) {
                            lastReported = downloaded
                            onProgress(downloaded, total)
                        }
                    }
                }
            }
            onProgress(downloaded, total.coerceAtLeast(downloaded))
        } catch (t: Throwable) {
            runCatching { partFile.delete() }
            throw t
        } finally {
            conn.disconnect()
        }

        // Verify SHA-256 if release includes SHA256SUMS.txt
        val shaUrl = if (!token.isNullOrBlank() && !update.sha256AssetApiUrl.isNullOrBlank()) {
            update.sha256AssetApiUrl
        } else {
            update.sha256AssetBrowserUrl ?: update.sha256AssetApiUrl
        }
        if (!shaUrl.isNullOrBlank()) {
            onVerifying()
            val shaAccept = if (!token.isNullOrBlank() && shaUrl == update.sha256AssetApiUrl) {
                "application/octet-stream"
            } else {
                "text/plain"
            }
            val (sCode, sBody) = httpGetText(shaUrl, token = token, accept = shaAccept)
            if (sCode in 200..299) {
                val expected = parseExpectedSha256(sBody, update.assetName)
                if (expected != null) {
                    val actual = sha256.digest().joinToString("") { "%02x".format(it) }
                    if (!actual.equals(expected, ignoreCase = true)) {
                        runCatching { partFile.delete() }
                        error("APK SHA-256 checksum mismatch")
                    }
                }
            }
        }

        if (finalFile.exists()) finalFile.delete()
        if (!partFile.renameTo(finalFile)) {
            partFile.copyTo(finalFile, overwrite = true)
            partFile.delete()
        }
        return finalFile
    }

    private fun parseExpectedSha256(sumsText: String, assetName: String): String? {
        for (rawLine in sumsText.lines()) {
            val line = rawLine.trim()
            if (line.isEmpty() || line.startsWith("#")) continue
            val parts = line.split(Regex("\\s+"), limit = 2)
            if (parts.size == 2) {
                val hash = parts[0].trim()
                val file = parts[1].trim().trimStart('*').substringAfterLast('/')
                if (file == assetName && hash.length == 64 && hash.all { it in '0'..'9' || it in 'a'..'f' || it in 'A'..'F' }) {
                    return hash
                }
            }
        }
        return null
    }

    fun canInstallPackages(context: Context): Boolean {
        return Build.VERSION.SDK_INT < Build.VERSION_CODES.O ||
            context.packageManager.canRequestPackageInstalls()
    }

    fun openInstallPermissionSettings(context: Context) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val intent = Intent(
                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                Uri.parse("package:${context.packageName}"),
            ).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            context.startActivity(intent)
        }
    }

    /**
     * Launches Android's native package installer for [apkFile].
     * Returns `true` if installer launched, or `false` if the user must grant unknown-sources permission first.
     */
    fun launchApkInstaller(context: Context, apkFile: File): Boolean {
        if (!canInstallPackages(context)) {
            openInstallPermissionSettings(context)
            return false
        }
        val uri = FileProvider.getUriForFile(
            context,
            "${context.packageName}.fileprovider",
            apkFile,
        )
        val intent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, "application/vnd.android.package-archive")
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        context.startActivity(intent)
        return true
    }

    private fun httpGetText(urlStr: String, token: String?, accept: String): Pair<Int, String> {
        val cached = etagCache[urlStr]
        val conn = openFollowingRedirects(
            urlStr,
            token = token,
            accept = accept,
            ifNoneMatch = cached?.etag,
        )
        try {
            val code = conn.responseCode
            if (code == 304 && cached != null) {
                return 200 to cached.body
            }
            val stream = if (code in 200..299) conn.inputStream else conn.errorStream
            val text = stream?.use { input ->
                val out = ByteArrayOutputStream()
                val buf = ByteArray(8 * 1024)
                while (true) {
                    val n = input.read(buf)
                    if (n <= 0) break
                    out.write(buf, 0, n)
                    if (out.size() > 2 * 1024 * 1024) break
                }
                out.toString(Charsets.UTF_8.name())
            }.orEmpty()
            if (code in 200..299) {
                val etag = conn.getHeaderField("ETag")?.trim()?.takeIf { it.isNotEmpty() }
                if (etag != null) {
                    if (etagCache.size > 32) etagCache.clear()
                    etagCache[urlStr] = CachedHttpResponse(etag, text)
                }
            }
            return code to text
        } finally {
            conn.disconnect()
        }
    }

    /**
     * Follows HTTP redirects manually while stripping `Authorization` when redirected off `api.github.com`
     * (GitHub private release asset downloads redirect to pre-signed S3/Azure URLs that reject Bearer auth headers).
     */
    private fun openFollowingRedirects(
        startUrl: String,
        token: String?,
        accept: String,
        method: String = "GET",
        ifNoneMatch: String? = null,
    ): HttpURLConnection {
        var currentUrl = startUrl
        var redirects = 0
        while (true) {
            val url = URL(currentUrl)
            val isGitHubApi = url.host.equals("api.github.com", ignoreCase = true)
            val conn = (url.openConnection() as HttpURLConnection).apply {
                instanceFollowRedirects = false
                connectTimeout = 20_000
                readTimeout = 30_000
                requestMethod = method
                setRequestProperty("User-Agent", USER_AGENT)
                setRequestProperty("Accept", accept)
                if (!ifNoneMatch.isNullOrBlank() && redirects == 0) {
                    setRequestProperty("If-None-Match", ifNoneMatch)
                }
                if (isGitHubApi) {
                    setRequestProperty("X-GitHub-Api-Version", "2022-11-28")
                    if (!token.isNullOrBlank()) {
                        setRequestProperty("Authorization", "Bearer ${token.trim()}")
                    }
                }
            }
            val code = conn.responseCode
            if (code in setOf(301, 302, 303, 307, 308)) {
                val loc = conn.getHeaderField("Location")
                conn.disconnect()
                if (loc.isNullOrBlank() || redirects >= 6) {
                    error("Too many or invalid redirects while downloading update")
                }
                currentUrl = URL(url, loc).toString()
                redirects++
                continue
            }
            return conn
        }
    }

    private fun parseHistoryJsonArray(arr: JSONArray, limit: Int): List<ReleaseHistoryEntry> {
        val out = mutableListOf<ReleaseHistoryEntry>()
        for (i in 0 until arr.length()) {
            val obj = arr.optJSONObject(i) ?: continue
            if (obj.optBoolean("draft", false)) continue
            val tag = obj.optString("tag_name", "").trim()
            if (tag.isEmpty()) continue
            val ver = tag.trimStart('v', 'V')
            val relName = obj.optString("name", "").trim().ifEmpty { tag }
            val notes = obj.optString("body", "").trim()
            val published = obj.optString("published_at", "").substringBefore("T")
            val htmlUrl = obj.optString("html_url", "")
            out.add(
                ReleaseHistoryEntry(
                    version = ver,
                    tagName = tag,
                    releaseName = relName,
                    notes = notes,
                    publishedAt = published,
                    htmlUrl = htmlUrl,
                ),
            )
            if (out.size >= limit) break
        }
        return out
    }

    private fun xmlUnescape(raw: String): String {
        if (!raw.contains('&')) return raw
        val out = StringBuilder(raw.length)
        var i = 0
        while (i < raw.length) {
            if (raw[i] == '&') {
                val semi = raw.indexOf(';', i + 1)
                if (semi > i + 1) {
                    val ent = raw.substring(i + 1, semi)
                    val decoded = when {
                        ent == "amp" -> "&"
                        ent == "lt" -> "<"
                        ent == "gt" -> ">"
                        ent == "quot" -> "\""
                        ent == "apos" -> "'"
                        ent == "nbsp" -> " "
                        ent.startsWith("#x", ignoreCase = true) -> {
                            ent.substring(2).toIntOrNull(16)?.let { String(Character.toChars(it)) }
                        }
                        ent.startsWith("#") -> {
                            ent.substring(1).toIntOrNull(10)?.let { String(Character.toChars(it)) }
                        }
                        else -> null
                    }
                    if (decoded != null) {
                        out.append(decoded)
                        i = semi + 1
                        continue
                    }
                }
            }
            out.append(raw[i])
            i++
        }
        return out.toString()
    }

    private fun extractXmlAttr(tagBody: String, attr: String): String? {
        for (q in charArrayOf('"', '\'')) {
            val pat = "$attr=$q"
            val idx = tagBody.indexOf(pat)
            if (idx >= 0) {
                val start = idx + pat.length
                val end = tagBody.indexOf(q, start)
                if (end >= start) return tagBody.substring(start, end)
            }
        }
        return null
    }

    private fun extractXmlTag(block: String, tag: String): String? {
        val start = block.indexOf("<$tag")
        if (start < 0) return null
        val gt = block.indexOf('>', start + tag.length + 1)
        if (gt < 0) return null
        val end = block.indexOf("</$tag>", gt + 1)
        if (end < 0) return null
        return block.substring(gt + 1, end)
    }

    private fun htmlToMarkdown(html: String): String {
        val out = StringBuilder(html.length)
        var i = 0
        var inPre = false
        var linkHref: String? = null
        while (i < html.length) {
            if (html[i] == '<') {
                val gt = html.indexOf('>', i + 1)
                if (gt > i) {
                    val tagRaw = html.substring(i + 1, gt).trim()
                    val closing = tagRaw.startsWith("/")
                    val body = tagRaw.trim('/').trim()
                    val name = body.substringBefore(' ').substringBefore('\t').substringBefore('\n').lowercase()
                    when {
                        !closing && name == "h1" -> out.append("\n\n# ")
                        !closing && name == "h2" -> out.append("\n\n## ")
                        !closing && name == "h3" -> out.append("\n\n### ")
                        !closing && (name == "h4" || name == "h5" || name == "h6") -> out.append("\n\n#### ")
                        closing && name in setOf("h1", "h2", "h3", "h4", "h5", "h6") -> out.append('\n')
                        !closing && name == "p" -> out.append("\n\n")
                        closing && name == "p" -> out.append('\n')
                        !closing && name == "br" -> out.append('\n')
                        !closing && name == "hr" -> out.append("\n\n---\n\n")
                        !closing && name == "li" -> out.append("\n- ")
                        closing && (name == "ul" || name == "ol") -> out.append('\n')
                        !closing && name == "blockquote" -> out.append("\n> ")
                        closing && name == "blockquote" -> out.append('\n')
                        name == "strong" || name == "b" -> out.append("**")
                        name == "em" || name == "i" -> out.append('*')
                        !closing && name == "pre" -> {
                            inPre = true
                            out.append("\n```\n")
                        }
                        closing && name == "pre" -> {
                            inPre = false
                            out.append("\n```\n")
                        }
                        name == "code" && !inPre -> out.append('`')
                        !closing && name == "a" -> {
                            extractXmlAttr(body, "href")?.let {
                                linkHref = xmlUnescape(it)
                                out.append('[')
                            }
                        }
                        closing && name == "a" -> {
                            linkHref?.let { href ->
                                linkHref = null
                                out.append("](").append(href).append(')')
                            }
                        }
                    }
                    i = gt + 1
                    continue
                }
            }
            val nextLt = html.indexOf('<', i).let { if (it < 0) html.length else it }
            val chunk = xmlUnescape(html.substring(i, nextLt))
            if (inPre) {
                out.append(chunk)
            } else {
                val norm = chunk.replace("\r\n", "\n")
                if (norm.isBlank()) {
                    if (out.isNotEmpty() && !out.endsWith("\n") && !out.endsWith(" ")) {
                        out.append(' ')
                    }
                } else {
                    out.append(norm)
                }
            }
            i = nextLt
        }
        val lines = mutableListOf<String>()
        var prevBlank = true
        for (rawLine in out.toString().lines()) {
            val line = rawLine.trimEnd()
            if (line.isEmpty()) {
                if (!prevBlank) {
                    lines.add("")
                    prevBlank = true
                }
            } else {
                lines.add(line)
                prevBlank = false
            }
        }
        while (lines.lastOrNull()?.isEmpty() == true) lines.removeAt(lines.lastIndex)
        return lines.joinToString("\n")
    }

    private fun parseReleasesAtom(xml: String, limit: Int): List<ReleaseHistoryEntry> {
        val out = mutableListOf<ReleaseHistoryEntry>()
        var pos = 0
        while (out.size < limit) {
            val open = xml.indexOf("<entry>", pos)
            if (open < 0) break
            val close = xml.indexOf("</entry>", open + 7)
            if (close < 0) break
            val entry = xml.substring(open + 7, close)
            pos = close + 8

            var htmlUrl = ""
            val linkIdx = entry.indexOf("<link ")
            if (linkIdx >= 0) {
                val gt = entry.indexOf('>', linkIdx)
                if (gt > linkIdx) {
                    extractXmlAttr(entry.substring(linkIdx, gt), "href")?.let {
                        htmlUrl = xmlUnescape(it)
                    }
                }
            }

            var tagName = ""
            val tagMarker = htmlUrl.indexOf("/releases/tag/")
            if (tagMarker >= 0) {
                val rawTag = htmlUrl.substring(tagMarker + "/releases/tag/".length)
                    .substringBefore('?')
                    .substringBefore('#')
                    .substringBefore('/')
                    .trim()
                tagName = Uri.decode(rawTag)
            }
            if (tagName.isEmpty()) {
                tagName = extractXmlTag(entry, "id")?.substringAfterLast('/')?.trim().orEmpty()
            }
            if (tagName.isEmpty()) continue

            val ver = tagName.trimStart('v', 'V')
            val relName = extractXmlTag(entry, "title")?.let { xmlUnescape(it).trim() }.orEmpty().ifEmpty { tagName }
            val published = extractXmlTag(entry, "updated")?.trim()?.substringBefore("T").orEmpty()
            val notes = extractXmlTag(entry, "content")?.let { htmlToMarkdown(xmlUnescape(it)) }.orEmpty()
            out.add(
                ReleaseHistoryEntry(
                    version = ver,
                    tagName = tagName,
                    releaseName = relName,
                    notes = notes,
                    publishedAt = published,
                    htmlUrl = htmlUrl,
                ),
            )
        }
        return out
    }

    /**
     * Fetch recent published GitHub releases for the in-app Recent Updates sheet using
     * a 3-tier zero-API-rate-limit strategy:
     * 1. Static `latest.json` (`history` array in raw Markdown)
     * 2. Public `releases.atom` feed (converted cleanly to Markdown)
     * 3. Fallback to `api.github.com/repos/{repo}/releases` (with ETag cache & optional token).
     */
    fun fetchRecentReleases(
        repo: String,
        token: String?,
        limit: Int = 12,
    ): List<ReleaseHistoryEntry> {
        val cleanRepo = repo.trim().trim('/')
        if (!cleanRepo.contains('/')) {
            error("Invalid GitHub repository: $cleanRepo (expected owner/repo)")
        }
        val perPage = limit.coerceIn(1, 30)

        // Tier 1: Static `latest.json` manifest
        runCatching {
            val (code, body) = httpGetText(
                "https://github.com/$cleanRepo/releases/latest/download/latest.json",
                token = null,
                accept = "application/json",
            )
            if (code in 200..299 && body.trimStart().startsWith("{")) {
                val root = JSONObject(body)
                val hist = root.optJSONArray("history")
                if (hist != null && hist.length() > 0) {
                    val list = parseHistoryJsonArray(hist, perPage)
                    if (list.isNotEmpty()) return list
                }
            }
        }

        // Tier 2: Public `releases.atom` feed
        runCatching {
            val (code, xml) = httpGetText(
                "https://github.com/$cleanRepo/releases.atom",
                token = null,
                accept = "application/atom+xml,text/xml",
            )
            if (code in 200..299) {
                val list = parseReleasesAtom(xml, perPage)
                if (list.isNotEmpty()) return list
            }
        }

        // Tier 3: Fallback to GitHub REST API (supports private repos with token)
        val url = "https://api.github.com/repos/$cleanRepo/releases?per_page=$perPage"
        val (code, body) = httpGetText(url, token = token, accept = "application/vnd.github+json")
        if (code == 404) error("No published GitHub releases found for $cleanRepo")
        if (code == 401 || code == 403) error("GitHub API rejected credentials ($code)")
        if (code !in 200..299) error("GitHub API returned HTTP $code")
        return parseHistoryJsonArray(JSONArray(body), perPage)
    }

    /**
     * Extract the matching language section (`en-US` first half, `zh-CN` second half) from
     * bilingual GitHub release notes.
     *
     * Supported splitters:
     * 1. Explicit HTML comment marker `<!-- lang:zh-CN -->` (or `<!-- lang:zh -->` / `<!-- zh-CN -->`),
     *    optionally terminated by `<!-- lang:end -->` to strip shared footer metadata.
     * 2. Fallback Markdown horizontal rule (`---`, `***`, `___`) when the first half is English
     *    and the second half contains Chinese text.
     */
    fun selectLocalizedReleaseNotes(raw: String, isZh: Boolean): String {
        val normalized = raw.replace("\r\n", "\n")
        val body = stripAfterEndMarker(normalized)

        splitByZhMarker(body)?.let { (enRaw, zhRaw) ->
            val en = cleanReleaseSection(enRaw)
            val zh = cleanReleaseSection(zhRaw)
            if (en.isNotEmpty() && zh.isNotEmpty()) {
                return if (isZh) zh else en
            }
        }

        splitByHrHeuristic(body)?.let { (enRaw, zhRaw) ->
            val en = cleanReleaseSection(enRaw)
            val zh = cleanReleaseSection(zhRaw)
            if (en.isNotEmpty() && zh.isNotEmpty()) {
                return if (isZh) zh else en
            }
        }

        return cleanReleaseSection(body)
    }

    private fun stripAfterEndMarker(s: String): String {
        val lines = s.split("\n")
        val cutIdx = lines.indexOfFirst {
            val t = it.trim().lowercase()
            t == "<!-- lang:end -->" || t == "<!-- lang:common -->"
        }
        return if (cutIdx >= 0) lines.take(cutIdx).joinToString("\n") else s
    }

    private fun splitByZhMarker(s: String): Pair<String, String>? {
        val lines = s.split("\n")
        val idx = lines.indexOfFirst {
            val t = it.trim().lowercase()
            t == "<!-- lang:zh-cn -->" ||
                t == "<!-- lang:zh -->" ||
                t == "<!-- zh-cn -->" ||
                t == "<!-- lang:zh-hans -->"
        }
        if (idx < 0) return null
        return lines.take(idx).joinToString("\n") to lines.drop(idx + 1).joinToString("\n")
    }

    private fun isHrLine(line: String): Boolean {
        val t = line.trim()
        return t.length >= 3 && (t.all { it == '-' } || t.all { it == '*' } || t.all { it == '_' })
    }

    private fun countCjk(s: String): Int = s.count { ch ->
        val cp = ch.code
        (cp in 0x4E00..0x9FFF) || (cp in 0x3400..0x4DBF)
    }

    private fun splitByHrHeuristic(s: String): Pair<String, String>? {
        val lines = s.split("\n")
        for (i in lines.indices) {
            if (isHrLine(lines[i])) {
                val before = lines.take(i).joinToString("\n")
                val after = lines.drop(i + 1).joinToString("\n")
                if (countCjk(before) < 4 && countCjk(after) >= 6) {
                    return before to after
                }
            }
        }
        return null
    }

    private fun cleanReleaseSection(s: String): String {
        val lines = s.split("\n").toMutableList()
        while (lines.isNotEmpty()) {
            val t = lines.first().trim()
            val low = t.lowercase()
            if (t.isEmpty() ||
                isHrLine(t) ||
                low == "<!-- lang:en-us -->" ||
                low == "<!-- lang:en -->" ||
                low == "<!-- en-us -->"
            ) {
                lines.removeAt(0)
            } else {
                break
            }
        }
        while (lines.isNotEmpty()) {
            val t = lines.last().trim()
            if (t.isEmpty() || isHrLine(t)) {
                lines.removeAt(lines.lastIndex)
            } else {
                break
            }
        }
        return lines.joinToString("\n")
    }
}
