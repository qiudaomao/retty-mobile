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
            "opencode" -> "OpenCode"
            "hermes" -> "Hermes"
            "omp" -> "Oh My Pi"
            "pi" -> "Pi"
            else -> "Agent"
        }

    val agentGlyph: String
        get() = when (agent) {
            "claude" -> "claude"
            "codex" -> "codex"
            "agy" -> "antigravity"
            "opencode" -> "opencode"
            "hermes" -> "hermes"
            "omp", "pi" -> "pi"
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

data class AgentQuotaWindow(
    val label: String,
    val usedPercent: Int,
    val resetHint: String?,
) {
    companion object {
        fun fromJson(o: JSONObject): AgentQuotaWindow = AgentQuotaWindow(
            label = o.optString("label", "Quota"),
            usedPercent = o.optInt("used_percent", 0).coerceIn(0, 100),
            resetHint = o.optStringOrNull("reset_hint"),
        )
    }
}

data class AgentUsageSummary(
    val model: String?,
    val thinkingLevel: String?,
    val modeLabel: String?,
    val planLabel: String?,
    val contextTokens: Long,
    val contextWindow: Long?,
    val contextPercent: Int?,
    val totalInputTokens: Long,
    val totalOutputTokens: Long,
    val costLabel: String?,
    val quotaWindows: List<AgentQuotaWindow>,
) {
    val isEmpty: Boolean
        get() = model == null && thinkingLevel == null && modeLabel == null && planLabel == null &&
            contextTokens == 0L && contextPercent == null &&
            totalInputTokens == 0L && totalOutputTokens == 0L && costLabel == null && quotaWindows.isEmpty()

    fun mergingQuota(fresh: AgentUsageSummary): AgentUsageSummary = copy(
        model = model ?: fresh.model,
        thinkingLevel = thinkingLevel ?: fresh.thinkingLevel,
        modeLabel = modeLabel ?: fresh.modeLabel,
        planLabel = fresh.planLabel ?: planLabel,
        contextWindow = contextWindow ?: fresh.contextWindow,
        contextPercent = contextPercent ?: fresh.contextPercent,
        costLabel = fresh.costLabel ?: costLabel,
        quotaWindows = if (fresh.quotaWindows.isNotEmpty()) fresh.quotaWindows else quotaWindows,
    )

    companion object {
        fun fromJson(o: JSONObject): AgentUsageSummary = AgentUsageSummary(
            model = o.optStringOrNull("model"),
            thinkingLevel = o.optStringOrNull("thinking_level"),
            modeLabel = o.optStringOrNull("mode_label"),
            planLabel = o.optStringOrNull("plan_label"),
            contextTokens = o.optLong("context_tokens", 0L),
            contextWindow = if (o.has("context_window") && !o.isNull("context_window")) o.optLong("context_window") else null,
            contextPercent = if (o.has("context_percent") && !o.isNull("context_percent")) o.optInt("context_percent").coerceIn(0, 100) else null,
            totalInputTokens = o.optLong("total_input_tokens", 0L),
            totalOutputTokens = o.optLong("total_output_tokens", 0L),
            costLabel = o.optStringOrNull("cost_label"),
            quotaWindows = o.optJSONArray("quota_windows").toObjectList { AgentQuotaWindow.fromJson(it) },
        )
    }
}

data class AgentSlashCommand(
    val command: String,
    val description: String,
    val isInteractive: Boolean,
    val isSessionReset: Boolean,
    val takesArgs: Boolean,
) {
    companion object {
        fun builtIn(agent: String): List<AgentSlashCommand> = when (agent) {
            "codex" -> listOf(
                AgentSlashCommand("/model", "Model & effort", true, false, false),
                AgentSlashCommand("/status", "Status & limits", true, false, false),
                AgentSlashCommand("/compact", "Compact context", true, false, false),
                AgentSlashCommand("/new", "New session", false, true, false),
                AgentSlashCommand("/resume", "Resume session", true, false, false),
                AgentSlashCommand("/plan", "Plan task", false, false, true),
                AgentSlashCommand("/review", "Code review", false, false, false),
                AgentSlashCommand("/approvals", "Approval policy", true, false, false),
                AgentSlashCommand("/diff", "Show git diff", true, false, false),
                AgentSlashCommand("/mcp", "MCP tools", true, false, false),
                AgentSlashCommand("/help", "Help", true, false, false),
                AgentSlashCommand("/exit", "Exit to terminal", false, false, false),
            )
            "agy" -> listOf(
                AgentSlashCommand("/compact", "Compact context", true, false, false),
                AgentSlashCommand("/model", "Switch model", true, false, false),
                AgentSlashCommand("/plan", "Step-by-step plan", false, false, true),
                AgentSlashCommand("/grill-me", "Design interview", false, false, false),
                AgentSlashCommand("/goal", "Long-running goal", false, false, true),
                AgentSlashCommand("/boost", "Deep work mode", false, false, true),
                AgentSlashCommand("/clear", "Clear session", false, true, false),
                AgentSlashCommand("/usage", "Account quota (5h / 7d)", true, false, false),
                AgentSlashCommand("/credits", "AI credits balance", true, false, false),
                AgentSlashCommand("/help", "Help", true, false, false),
                AgentSlashCommand("/exit", "Exit to terminal", false, false, false),
            )
            "opencode" -> listOf(
                AgentSlashCommand("/models", "Switch model & variant", true, false, false),
                AgentSlashCommand("/sessions", "Browse sessions", true, false, false),
                AgentSlashCommand("/new", "New session", false, true, false),
                AgentSlashCommand("/compact", "Compact context", true, false, false),
                AgentSlashCommand("/undo", "Undo last turn", true, false, false),
                AgentSlashCommand("/redo", "Redo last turn", true, false, false),
                AgentSlashCommand("/thinking", "Toggle reasoning", true, false, false),
                AgentSlashCommand("/share", "Share session", true, false, false),
                AgentSlashCommand("/help", "Help", true, false, false),
                AgentSlashCommand("/exit", "Exit to terminal", false, false, false),
            )
            "hermes" -> listOf(
                AgentSlashCommand("/model", "Switch model", true, false, true),
                AgentSlashCommand("/reasoning", "Reasoning effort", true, false, true),
                AgentSlashCommand("/sessions", "Browse sessions", true, false, false),
                AgentSlashCommand("/resume", "Resume session", true, false, true),
                AgentSlashCommand("/new", "New session", false, true, false),
                AgentSlashCommand("/compress", "Compress context", true, false, false),
                AgentSlashCommand("/undo", "Undo last turn", true, false, false),
                AgentSlashCommand("/status", "Session & token status", true, false, false),
                AgentSlashCommand("/usage", "Usage & limits", true, false, false),
                AgentSlashCommand("/approvals", "Approval mode", true, false, true),
                AgentSlashCommand("/yolo", "Toggle YOLO mode", true, false, false),
                AgentSlashCommand("/skills", "Manage skills", true, false, true),
                AgentSlashCommand("/quit", "Exit to terminal", false, false, false),
            )
            "omp" -> listOf(
                AgentSlashCommand("/model", "Switch model", true, false, false),
                AgentSlashCommand("/compact", "Compact context", true, false, false),
                AgentSlashCommand("/tree", "Session branch tree", true, false, false),
                AgentSlashCommand("/fork", "Fork session", true, false, false),
                AgentSlashCommand("/new", "New session", false, true, false),
                AgentSlashCommand("/resume", "Resume session", true, false, false),
                AgentSlashCommand("/plan", "Plan mode", false, false, true),
                AgentSlashCommand("/thinking", "Thinking level", true, false, false),
                AgentSlashCommand("/session", "Session info", true, false, false),
                AgentSlashCommand("/settings", "OMP settings", true, false, false),
                AgentSlashCommand("/mcp", "MCP servers", true, false, false),
                AgentSlashCommand("/quit", "Exit to terminal", false, false, false),
            )
            "pi" -> listOf(
                AgentSlashCommand("/model", "Switch model", true, false, false),
                AgentSlashCommand("/compact", "Compact context", true, false, false),
                AgentSlashCommand("/tree", "Session tree", true, false, false),
                AgentSlashCommand("/fork", "Fork session", true, false, false),
                AgentSlashCommand("/new", "New session", false, true, false),
                AgentSlashCommand("/resume", "Resume session", true, false, false),
                AgentSlashCommand("/session", "Session stats", true, false, false),
                AgentSlashCommand("/settings", "Pi settings", true, false, false),
                AgentSlashCommand("/name", "Rename session", true, false, true),
                AgentSlashCommand("/reload", "Reload extensions", true, false, false),
                AgentSlashCommand("/quit", "Exit to terminal", false, false, false),
            )
            else -> listOf(
                AgentSlashCommand("/compact", "Compact context", true, false, false),
                AgentSlashCommand("/model", "Switch model", true, false, false),
                AgentSlashCommand("/clear", "Clear session", false, true, false),
                AgentSlashCommand("/resume", "Resume session", true, false, false),
                AgentSlashCommand("/usage", "Account quota", true, false, false),
                AgentSlashCommand("/context", "Context usage", true, false, false),
                AgentSlashCommand("/cost", "Token cost", true, false, false),
                AgentSlashCommand("/status", "Session status", true, false, false),
                AgentSlashCommand("/plan", "Plan mode", false, false, true),
                AgentSlashCommand("/review", "Code review", false, false, false),
                AgentSlashCommand("/permissions", "Permissions", true, false, false),
                AgentSlashCommand("/mcp", "MCP servers", true, false, false),
                AgentSlashCommand("/help", "Help", true, false, false),
                AgentSlashCommand("/exit", "Exit to terminal", false, false, false),
            )
        }

        fun classify(text: String): Triple<Boolean, Boolean, Boolean>? {
            val trimmed = text.trim()
            if (!trimmed.startsWith("/") || trimmed.length < 2) return null
            val tok = trimmed.split(Regex("\\s+")).firstOrNull()?.lowercase() ?: return null
            return when (tok) {
                "/exit", "/quit" -> Triple(false, false, true)
                "/clear", "/new", "/reset" -> Triple(false, true, false)
                "/model", "/models", "/resume", "/permissions", "/approvals", "/mcp", "/config",
                "/settings", "/theme", "/status", "/cost", "/context", "/usage", "/credits", "/diff",
                "/compact", "/help", "/memory", "/agents", "/hooks", "/fast", "/effort",
                "/login", "/logout", "/doctor", "/stats", "/tree", "/fork", "/session",
                "/thinking", "/reload", "/hotkeys", "/name", "/export", "/copy", "/share",
                "/sessions", "/undo", "/redo", "/summarize" -> Triple(true, false, false)
                else -> Triple(false, false, false)
            }
        }
    }
}

data class AgentApprovalOption(
    val label: String,
    val inputSeq: String,
    val style: String,
) {
    companion object {
        fun fromJson(o: JSONObject): AgentApprovalOption = AgentApprovalOption(
            label = o.optString("label", "Approve"),
            inputSeq = o.optString("input_seq", "enter"),
            style = o.optString("style", "neutral"),
        )
    }
}

data class AgentPendingApproval(
    val toolName: String,
    val summary: String,
    val commandPreview: String?,
    val filePath: String?,
    val diffPreview: String?,
    val options: List<AgentApprovalOption>,
) {
    companion object {
        fun fromJson(o: JSONObject): AgentPendingApproval = AgentPendingApproval(
            toolName = o.optString("tool_name", "Approval"),
            summary = o.optString("summary", "Waiting for approval"),
            commandPreview = o.optStringOrNull("command_preview"),
            filePath = o.optStringOrNull("file_path"),
            diffPreview = o.optStringOrNull("diff_preview"),
            options = o.optJSONArray("options").toObjectList { AgentApprovalOption.fromJson(it) },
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
    val usage: AgentUsageSummary?,
    val vtScreenLines: List<String>,
    val pendingApproval: AgentPendingApproval?,
    val hasEarlierHistory: Boolean = false,
    val earlierBytes: Long = 0L,
    val snapshotRev: Long? = null,
) {
    val agentDisplayName: String
        get() = when (agent) {
            "claude" -> "Claude Code"
            "codex" -> "Codex"
            "agy" -> "Antigravity"
            "opencode" -> "OpenCode"
            "hermes" -> "Hermes"
            "omp" -> "Oh My Pi"
            "pi" -> "Pi"
            else -> "Agent"
        }

    val agentGlyph: String
        get() = when (agent) {
            "claude" -> "claude"
            "codex" -> "codex"
            "agy" -> "antigravity"
            "opencode" -> "opencode"
            "hermes" -> "hermes"
            "omp", "pi" -> "pi"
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
            val vtArr = o.optJSONArray("vt_screen_lines")
            val vtLines = if (vtArr != null) {
                (0 until vtArr.length()).map { i -> vtArr.optString(i) }
            } else {
                emptyList()
            }
            val usageObj = o.optJSONObject("usage")
            val approvalObj = o.optJSONObject("pending_approval")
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
                usage = usageObj?.let { AgentUsageSummary.fromJson(it) },
                vtScreenLines = vtLines,
                pendingApproval = approvalObj?.let { AgentPendingApproval.fromJson(it) },
                hasEarlierHistory = o.optBoolean("has_earlier_history", false),
                earlierBytes = o.optLong("earlier_bytes", 0L),
                snapshotRev = if (o.has("snapshot_rev") && !o.isNull("snapshot_rev")) o.optLong("snapshot_rev") else null,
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

data class AgentModelEffortVariant(
    val label: String,
    val effort: String,
    val modelId: String?,
) {
    companion object {
        fun fromJson(o: JSONObject): AgentModelEffortVariant = AgentModelEffortVariant(
            label = o.optString("label"),
            effort = o.optString("effort"),
            modelId = o.optStringOrNull("model_id"),
        )
    }
}

data class AgentModelOption(
    val id: String,
    val label: String,
    val group: String?,
    val description: String?,
    val effortVariants: List<AgentModelEffortVariant>,
    val defaultEffort: String?,
) {
    companion object {
        fun fromJson(o: JSONObject): AgentModelOption = AgentModelOption(
            id = o.optString("id"),
            label = o.optString("label"),
            group = o.optStringOrNull("group"),
            description = o.optStringOrNull("description"),
            effortVariants = o.optJSONArray("effort_variants").toObjectList { AgentModelEffortVariant.fromJson(it) },
            defaultEffort = o.optStringOrNull("default_effort"),
        )
    }
}

data class AgentModelCatalog(
    val agent: String,
    val supportsDirectSwitch: Boolean,
    val currentModel: String?,
    val models: List<AgentModelOption>,
    val effortOptions: List<AgentModelEffortVariant>,
) {
    companion object {
        fun fromJsonString(raw: String): AgentModelCatalog {
            val o = JSONObject(raw)
            return AgentModelCatalog(
                agent = o.optString("agent", "unknown"),
                supportsDirectSwitch = o.optBoolean("supports_direct_switch", true),
                currentModel = o.optStringOrNull("current_model"),
                models = o.optJSONArray("models").toObjectList { AgentModelOption.fromJson(it) },
                effortOptions = o.optJSONArray("effort_options").toObjectList { AgentModelEffortVariant.fromJson(it) },
            )
        }
    }
}
