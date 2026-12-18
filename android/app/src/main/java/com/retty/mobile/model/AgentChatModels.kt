package com.retty.mobile.model

import org.json.JSONArray
import org.json.JSONObject

data class AgentSessionCandidate(
    val id: String,
    val agent: String,
    val path: String,
    val title: String,
    val cwd: String?,
    val modifiedMs: Long,
    val fileBytes: Long,
    val cwdMatch: Boolean,
) {
    val agentDisplayName: String
        get() = when (agent) {
            "claude" -> "Claude Code"
            "codex" -> "Codex"
            "agy" -> "Antigravity"
            else -> "Agent"
        }

    val agentGlyph: String
        get() = when (agent) {
            "claude" -> "claude"
            "codex" -> "codex"
            "agy" -> "antigravity"
            else -> "terminal"
        }

    companion object {
        fun fromJson(o: JSONObject): AgentSessionCandidate = AgentSessionCandidate(
            id = o.optString("id"),
            agent = o.optString("agent", "unknown"),
            path = o.optString("path"),
            title = o.optString("title", "Agent"),
            cwd = o.optStringOrNull("cwd"),
            modifiedMs = o.optLong("modified_ms", 0L),
            fileBytes = o.optLong("file_bytes", 0L),
            cwdMatch = o.optBoolean("cwd_match", false),
        )
    }
}

data class AgentImageRef(
    val path: String,
    val filename: String,
    val mimeType: String?,
) {
    companion object {
        fun fromJson(o: JSONObject): AgentImageRef = AgentImageRef(
            path = o.optString("path"),
            filename = o.optString("filename"),
            mimeType = o.optStringOrNull("mime_type"),
        )
    }
}

data class AgentToolCall(
    val id: String,
    val name: String,
    val category: String,
    val title: String,
    val inputPreview: String,
    val diffPreview: String?,
    val outputPreview: String?,
    val isError: Boolean,
    val durationSecs: Long?,
    val timestampMs: Long?,
) {
    companion object {
        fun fromJson(o: JSONObject): AgentToolCall = AgentToolCall(
            id = o.optString("id"),
            name = o.optString("name", "tool"),
            category = o.optString("category", "other"),
            title = o.optString("title"),
            inputPreview = o.optString("input_preview"),
            diffPreview = o.optStringOrNull("diff_preview"),
            outputPreview = o.optStringOrNull("output_preview"),
            isError = o.optBoolean("is_error", false),
            durationSecs = if (o.has("duration_secs") && !o.isNull("duration_secs")) o.optLong("duration_secs") else null,
            timestampMs = if (o.has("timestamp_ms") && !o.isNull("timestamp_ms")) o.optLong("timestamp_ms") else null,
        )
    }
}

sealed class TimelineBlock {
    abstract val id: String

    data class StepGroup(
        override val id: String,
        val summary: String,
        val iconKind: String,
        val durationSecs: Long?,
        val toolCalls: List<AgentToolCall>,
        val images: List<AgentImageRef>,
    ) : TimelineBlock()

    data class AgentNote(
        override val id: String,
        val text: String,
        val isThinking: Boolean,
    ) : TimelineBlock()

    companion object {
        fun fromJson(o: JSONObject): TimelineBlock {
            val kind = o.optString("kind")
            val id = o.optString("id")
            return if (kind == "step_group") {
                val callsArr = o.optJSONArray("tool_calls")
                val calls = if (callsArr != null) {
                    (0 until callsArr.length()).mapNotNull { idx ->
                        callsArr.optJSONObject(idx)?.let { AgentToolCall.fromJson(it) }
                    }
                } else {
                    emptyList()
                }
                val imgsArr = o.optJSONArray("images")
                val imgs = if (imgsArr != null) {
                    (0 until imgsArr.length()).mapNotNull { idx ->
                        imgsArr.optJSONObject(idx)?.let { AgentImageRef.fromJson(it) }
                    }
                } else {
                    emptyList()
                }
                StepGroup(
                    id = id,
                    summary = o.optString("summary"),
                    iconKind = o.optString("icon_kind", "tool"),
                    durationSecs = if (o.has("duration_secs") && !o.isNull("duration_secs")) o.optLong("duration_secs") else null,
                    toolCalls = calls,
                    images = imgs,
                )
            } else {
                AgentNote(
                    id = id,
                    text = o.optString("text"),
                    isThinking = o.optBoolean("is_thinking", false),
                )
            }
        }
    }
}

data class TurnWorkSummary(
    val durationSecs: Long,
    val stepCount: Int,
    val filesTouched: Int,
    val imagesCount: Int,
    val commandsCount: Int,
    val headline: String,
) {
    companion object {
        fun fromJson(o: JSONObject): TurnWorkSummary = TurnWorkSummary(
            durationSecs = o.optLong("duration_secs", 0L),
            stepCount = o.optInt("step_count", 0),
            filesTouched = o.optInt("files_touched", 0),
            imagesCount = o.optInt("images_count", 0),
            commandsCount = o.optInt("commands_count", 0),
            headline = o.optString("headline"),
        )
    }
}

data class AgentTurn(
    val id: String,
    val userText: String,
    val userImages: List<AgentImageRef>,
    val startedAtMs: Long?,
    val finishedAtMs: Long?,
    val durationSecs: Long?,
    val workSummary: TurnWorkSummary?,
    val timeline: List<TimelineBlock>,
    val finalResponse: String?,
    val inProgress: Boolean,
) {
    companion object {
        fun fromJson(o: JSONObject): AgentTurn {
            val uImgs = o.optJSONArray("user_images").toObjectList { AgentImageRef.fromJson(it) }
            val tl = o.optJSONArray("timeline").toObjectList { TimelineBlock.fromJson(it) }
            val wsObj = o.optJSONObject("work_summary")
            return AgentTurn(
                id = o.optString("id"),
                userText = o.optString("user_text"),
                userImages = uImgs,
                startedAtMs = if (o.has("started_at_ms") && !o.isNull("started_at_ms")) o.optLong("started_at_ms") else null,
                finishedAtMs = if (o.has("finished_at_ms") && !o.isNull("finished_at_ms")) o.optLong("finished_at_ms") else null,
                durationSecs = if (o.has("duration_secs") && !o.isNull("duration_secs")) o.optLong("duration_secs") else null,
                workSummary = wsObj?.let { TurnWorkSummary.fromJson(it) },
                timeline = tl,
                finalResponse = o.optStringOrNull("final_response"),
                inProgress = o.optBoolean("in_progress", false),
            )
        }
    }
}

data class AgentTaskItem(
    val id: String,
    val title: String,
    val activeForm: String?,
    val status: String, // "pending" | "in_progress" | "done" | "skipped" | "failed"
) {
    companion object {
        fun fromJson(o: JSONObject): AgentTaskItem = AgentTaskItem(
            id = o.optString("id"),
            title = o.optString("title"),
            activeForm = o.optStringOrNull("active_form"),
            status = o.optString("status", "pending"),
        )
    }
}

data class AgentConversationSnapshot(
    val sessionId: String,
    val sessionPath: String,
    val agent: String,
    val driver: String,
    val title: String,
    val model: String?,
    val cwd: String?,
    val fileBytes: Long,
    val totalSteps: Int,
    val turns: List<AgentTurn>,
    val availableSessions: List<AgentSessionCandidate>,
    val liveTailLines: List<String>,
    val tasks: List<AgentTaskItem>,
) {
    val agentDisplayName: String
        get() = when (agent) {
            "claude" -> "Claude Code"
            "codex" -> "Codex"
            "agy" -> "Antigravity"
            else -> "Agent"
        }

    val agentGlyph: String
        get() = when (agent) {
            "claude" -> "claude"
            "codex" -> "codex"
            "agy" -> "antigravity"
            else -> "terminal"
        }

    companion object {
        fun fromJsonString(raw: String): AgentConversationSnapshot {
            val o = JSONObject(raw)
            val turns = o.optJSONArray("turns").toObjectList { AgentTurn.fromJson(it) }
            val sessions = o.optJSONArray("available_sessions").toObjectList { AgentSessionCandidate.fromJson(it) }
            val tasks = o.optJSONArray("tasks").toObjectList { AgentTaskItem.fromJson(it) }
            val tailArr = o.optJSONArray("live_tail_lines")
            val tail = if (tailArr != null) {
                (0 until tailArr.length()).mapNotNull { i -> tailArr.optString(i).takeIf { it.isNotBlank() } }
            } else {
                emptyList()
            }
            return AgentConversationSnapshot(
                sessionId = o.optString("session_id"),
                sessionPath = o.optString("session_path"),
                agent = o.optString("agent", "unknown"),
                driver = o.optString("driver", "transcript_pty"),
                title = o.optString("title", "Agent"),
                model = o.optStringOrNull("model"),
                cwd = o.optStringOrNull("cwd"),
                fileBytes = o.optLong("file_bytes", 0L),
                totalSteps = o.optInt("total_steps", 0),
                turns = turns,
                availableSessions = sessions,
                liveTailLines = tail,
                tasks = tasks,
            )
        }
    }
}

private fun JSONObject.optStringOrNull(key: String): String? {
    if (!has(key) || isNull(key)) return null
    return optString(key).takeIf { it.isNotEmpty() }
}

private inline fun <T> JSONArray?.toObjectList(mapper: (JSONObject) -> T): List<T> {
    if (this == null) return emptyList()
    return (0 until length()).mapNotNull { i -> optJSONObject(i)?.let(mapper) }
}
