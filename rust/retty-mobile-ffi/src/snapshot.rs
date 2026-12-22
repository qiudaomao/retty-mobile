//! Clean mobile workspace DTO projected from `retty_core::state::host::HostSnapshot`.

use retty_core::config::{AppConfig, HostBackend};
use retty_core::mobile::{ordered_session_panes, OrderedPaneRef};
use retty_core::rex::protocol::{status_rank, WindowView};
use retty_core::state::host::{
    block_title, pretty_path, program_name, ConnStatus, HostSnapshot,
};
use retty_core::theme::Theme;
use serde::Serialize;
use std::collections::HashMap;

#[derive(Serialize)]
pub struct ThemeDto {
    pub id: &'static str,
    pub name: &'static str,
    pub dark: bool,
    pub sidebar_bg: u32,
    pub sidebar_hover: u32,
    pub sidebar_active: u32,
    pub workspace_bg: u32,
    pub tabbar_bg: u32,
    pub tab_active_bg: u32,
    pub tab_hover_bg: u32,
    pub pane_bg: u32,
    pub pane_header_bg: u32,
    pub border: u32,
    pub border_subtle: u32,
    pub text: u32,
    pub text_dim: u32,
    pub text_faint: u32,
    pub accent: u32,
    pub online: u32,
    pub working: u32,
    pub blocked: u32,
    pub error: u32,
    pub term_fg: u32,
    pub term_bg: u32,
    pub term_cursor: u32,
}

impl From<Theme> for ThemeDto {
    fn from(t: Theme) -> Self {
        Self {
            id: t.id,
            name: t.name,
            dark: t.dark,
            sidebar_bg: t.sidebar_bg,
            sidebar_hover: t.sidebar_hover,
            sidebar_active: t.sidebar_active,
            workspace_bg: t.workspace_bg,
            tabbar_bg: t.tabbar_bg,
            tab_active_bg: t.tab_active_bg,
            tab_hover_bg: t.tab_hover_bg,
            pane_bg: t.pane_bg,
            pane_header_bg: t.pane_header_bg,
            border: t.border,
            border_subtle: t.border_subtle,
            text: t.text,
            text_dim: t.text_dim,
            text_faint: t.text_faint,
            accent: t.accent,
            online: t.online,
            working: t.working,
            blocked: t.blocked,
            error: t.error,
            term_fg: t.term_fg,
            term_bg: t.term_bg,
            term_cursor: t.term_cursor,
        }
    }
}

#[derive(Serialize)]
pub struct BlockDto {
    pub block_id: String,
    pub session_id: String,
    pub title: String,
    pub program: String,
    pub glyph: String,
    pub pwd: Option<String>,
    pub raw_pwd: Option<String>,
    pub status_state: Option<String>,
    pub status_title: Option<String>,
    pub status_msg: Option<String>,
    pub unseen: bool,
    pub exited: bool,
    pub last_activity_ms: u64,
    pub git_branch: Option<String>,
    pub git_worktree_count: usize,
    pub peer_owner: Option<String>,
    pub agent_chat_kind: Option<String>,
}

#[derive(Serialize)]
pub struct SessionDto {
    pub session_id: String,
    pub label: String,
    pub active_window_id: Option<String>,
    pub windows: Vec<WindowView>,
    pub ordered_panes: Vec<OrderedPaneRef>,
    pub top_status_state: Option<String>,
    pub top_status_title: Option<String>,
    pub unseen: bool,
    pub last_activity_ms: u64,
    pub glyphs: Vec<String>,
}

#[derive(Serialize)]
pub struct JumpHopDto {
    pub host: String,
    pub has_password: bool,
}

#[derive(Serialize)]
pub struct HostMetricsDto {
    pub cpu_percent: u8,
    pub mem_percent: u8,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub cpu_cores: Option<u32>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub mem_used_bytes: Option<u64>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub mem_total_bytes: Option<u64>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub load_avg_1m: Option<f32>,
}

#[derive(Serialize)]
pub struct HostDto {
    pub id: String,
    pub label: String,
    pub url: String,
    pub backup_url: Option<String>,
    pub active_url: String,
    pub using_backup: bool,
    pub backend: &'static str,
    pub jump_host: Option<String>,
    pub jump_hops: Vec<JumpHopDto>,
    pub has_password: bool,
    pub has_private_key: bool,
    pub status: &'static str,
    pub error: Option<String>,
    pub missing_server: bool,
    pub metrics: Option<HostMetricsDto>,
    pub sessions: Vec<SessionDto>,
    pub blocks: HashMap<String, BlockDto>,
}

#[derive(Serialize)]
pub struct WaitingItemDto {
    pub host_id: String,
    pub host_label: String,
    pub session_id: String,
    pub session_label: String,
    pub window_id: String,
    pub block_id: String,
    pub title: String,
    pub program: String,
    pub glyph: String,
    pub state: String,
    pub status_title: Option<String>,
    pub status_msg: Option<String>,
    pub updated_ms: u64,
}

#[derive(Serialize)]
pub struct MobileWorkspaceDto {
    pub appearance: String,
    pub light_theme: String,
    pub dark_theme: String,
    pub language: String,
    pub font_size: f32,
    pub hosts: Vec<HostDto>,
    pub waiting_items: Vec<WaitingItemDto>,
    pub themes: Vec<ThemeDto>,
}

/// Resolve a process/agent name into its canonical glyph filename key (`rex_glyph_<key>.png`).
pub fn resolve_glyph_key(program: &str) -> &'static str {
    let raw = program
        .trim()
        .trim_matches(|c| c == '"' || c == '\'')
        .to_ascii_lowercase();
    let base = raw
        .rsplit(['/', '\\'])
        .next()
        .unwrap_or("")
        .trim_matches(|c| c == '"' || c == '\'')
        .trim_start_matches('-');
    let p = base
        .strip_suffix(".exe")
        .or_else(|| base.strip_suffix(".cmd"))
        .or_else(|| base.strip_suffix(".bat"))
        .unwrap_or(base);

    if p.starts_with("claude") {
        "claude"
    } else if p == "codex" || p.starts_with("codex-") || p == "openai-codex" {
        "codex"
    } else if p == "gemini" || p.starts_with("gemini-") {
        "gemini"
    } else if p == "agy" || p.starts_with("agy-") || p.starts_with("antigravity") {
        "antigravity"
    } else if p.starts_with("opencode") || p == "open-code" {
        "opencode"
    } else if p == "pi" || p == "omp" || p.starts_with("pi-") {
        "pi"
    } else if p.starts_with("hermes") {
        "hermes"
    } else if p.starts_with("openclaw") {
        "openclaw"
    } else if p.starts_with("cursor") {
        "cursor"
    } else if p.starts_with("copilot") {
        "copilot"
    } else if p == "amp" || p == "ampcode" {
        "amp"
    } else if p == "grok" {
        "grok"
    } else if p == "nvim" || p == "neovim" {
        "neovim"
    } else if p == "vim" || p == "vi" {
        "vim"
    } else if p == "hx" || p == "helix" {
        "hx"
    } else if p == "emacs" {
        "emacs"
    } else if p == "cargo" {
        "cargo"
    } else if p == "rustc" || p == "rust" {
        "rust"
    } else if p.starts_with("python") {
        "python"
    } else if p == "node" || p == "npm" || p == "npx" {
        "node"
    } else if p == "bun" {
        "bun"
    } else if p == "pnpm" {
        "pnpm"
    } else if p == "go" {
        "go"
    } else if p == "zig" {
        "zig"
    } else if p == "swift" {
        "swift"
    } else if p == "git" || p == "lazygit" {
        "git"
    } else if p == "jj" {
        "jj"
    } else if p == "docker" {
        "docker"
    } else if p == "kubectl" || p == "k9s" {
        "kube"
    } else if p == "ssh" {
        "ssh"
    } else if p == "tmux" {
        "tmux"
    } else if p == "zellij" {
        "zellij"
    } else if p == "htop" || p == "btop" || p == "top" {
        "htop"
    } else if p == "zsh" || p.starts_with("zsh-") {
        "zsh"
    } else if p == "bash" || p.starts_with("bash-") {
        "bash"
    } else if p == "fish" {
        "fish"
    } else if p == "nu" || p == "nushell" {
        "nushell"
    } else if p.starts_with("pwsh") || p.starts_with("powershell") {
        "pwsh"
    } else if p == "cmd" {
        "cmd"
    } else {
        "terminal"
    }
}

pub fn build_workspace_dto(cfg: &AppConfig, snaps: &[HostSnapshot]) -> MobileWorkspaceDto {
    let mut hosts = Vec::with_capacity(snaps.len());
    let mut waiting_items = Vec::new();

    for snap in snaps {
        let mut blocks_dto = HashMap::with_capacity(snap.blocks.len());
        for (block_id, meta) in &snap.blocks {
            let prog = program_name(Some(meta));
            let glyph = resolve_glyph_key(&prog).to_string();
            let top = meta.top_status();
            let (git_branch, git_wt_count) = meta
                .pwd
                .as_deref()
                .and_then(|cwd| snap.worktree_for_cwd(cwd))
                .map(|(repo, wt)| (Some(wt.branch.clone()), repo.worktrees.len()))
                .unwrap_or((None, 0));
            let peer_owner = snap.block_peer_owner_label(&meta.session_id, block_id);

            blocks_dto.insert(
                block_id.clone(),
                BlockDto {
                    block_id: block_id.clone(),
                    session_id: meta.session_id.clone(),
                    title: block_title(Some(meta)),
                    program: prog,
                    glyph,
                    pwd: pretty_path(meta.pwd.as_deref()),
                    raw_pwd: meta.pwd.clone(),
                    status_state: top.map(|s| s.state.clone()),
                    status_title: top.and_then(|s| s.title.clone()),
                    status_msg: top.and_then(|s| s.msg.clone()),
                    unseen: meta.unseen,
                    exited: meta.exited,
                    last_activity_ms: meta.status_updated_ms(),
                    git_branch,
                    git_worktree_count: git_wt_count,
                    peer_owner,
                    agent_chat_kind: match retty_core::agent_chat::detect_pane_agent(Some(meta)) {
                        retty_core::agent_chat::AgentKind::Unknown => None,
                        kind => Some(kind.as_str().to_string()),
                    },
                },
            );
        }

        let mut sessions_dto = Vec::with_capacity(snap.sessions.len());
        for s in &snap.sessions {
            let view = snap.views.get(&s.session_id);
            let windows = view.map(|v| v.windows.clone()).unwrap_or_default();
            let active_window_id = view.and_then(|v| v.active_window_id.clone());
            let ordered_panes = ordered_session_panes(snap, &s.session_id);

            let mut top_rank = 0u8;
            let mut top_state: Option<String> = None;
            let mut top_title: Option<String> = None;
            let mut any_unseen = false;
            let mut max_ts = 0u64;
            let mut glyphs: Vec<String> = Vec::new();

            for pane in &ordered_panes {
                if let Some(meta) = snap.blocks.get(&pane.block_id) {
                    if meta.unseen {
                        any_unseen = true;
                    }
                    let ts = meta.status_updated_ms();
                    if ts > max_ts {
                        max_ts = ts;
                    }
                    let g = resolve_glyph_key(&pane.program).to_string();
                    if !glyphs.contains(&g) && glyphs.len() < 3 {
                        glyphs.push(g.clone());
                    }
                    if let Some(st) = meta.top_status() {
                        let r = status_rank(&st.state);
                        if r > top_rank {
                            top_rank = r;
                            top_state = Some(st.state.clone());
                            top_title = st.title.clone();
                        }
                        if matches!(st.state.as_str(), "blocked" | "error" | "working" | "done") {
                            waiting_items.push(WaitingItemDto {
                                host_id: snap.config.id.clone(),
                                host_label: snap.config.label.clone(),
                                session_id: s.session_id.clone(),
                                session_label: if s.label.trim().is_empty() {
                                    s.session_id.clone()
                                } else {
                                    s.label.clone()
                                },
                                window_id: pane.window_id.clone(),
                                block_id: pane.block_id.clone(),
                                title: pane.pane_title.clone(),
                                program: pane.program.clone(),
                                glyph: g,
                                state: st.state.clone(),
                                status_title: st.title.clone(),
                                status_msg: st.msg.clone(),
                                updated_ms: ts,
                            });
                        }
                    }
                }
            }

            if glyphs.is_empty() {
                glyphs.push("terminal".to_string());
            }

            let session_label = if s.label.trim().is_empty() {
                s.session_id.clone()
            } else {
                s.label.clone()
            };

            sessions_dto.push(SessionDto {
                session_id: s.session_id.clone(),
                label: session_label,
                active_window_id,
                windows,
                ordered_panes,
                top_status_state: top_state,
                top_status_title: top_title,
                unseen: any_unseen,
                last_activity_ms: max_ts,
                glyphs,
            });
        }

        let status = match snap.status {
            ConnStatus::Connecting => "connecting",
            ConnStatus::Online => "online",
            ConnStatus::Offline => "offline",
        };
        let backend = match snap.config.backend {
            HostBackend::Rex => "rex",
            HostBackend::HerdrCore => "herdr-core",
        };
        let transport_url = snap.config.transport_url();
        let has_private_key = retty_core::ssh::lookup_host_private_key(&transport_url).is_some();

        let jump_hops: Vec<JumpHopDto> = snap
            .config
            .effective_jump_hops()
            .into_iter()
            .map(|h| JumpHopDto {
                host: h.host,
                has_password: h.password.as_deref().is_some_and(|p| !p.is_empty()),
            })
            .collect();

        hosts.push(HostDto {
            id: snap.config.id.clone(),
            label: snap.config.label.clone(),
            url: snap.config.url.clone(),
            backup_url: snap.config.backup_url.clone(),
            active_url: snap.active_transport_url(),
            using_backup: snap.using_backup,
            backend,
            jump_host: snap.config.effective_jump_host_string(),
            jump_hops,
            has_password: snap
                .config
                .ssh_password
                .as_deref()
                .is_some_and(|p| !p.is_empty()),
            has_private_key,
            status,
            error: snap.error.clone(),
            missing_server: snap
                .error
                .as_deref()
                .is_some_and(retty_core::state::host::is_server_not_installed_error),
            metrics: snap.metrics.as_ref().map(|m| HostMetricsDto {
                cpu_percent: m.cpu_percent,
                mem_percent: m.mem_percent,
                cpu_cores: m.cpu_cores,
                mem_used_bytes: m.mem_used_bytes,
                mem_total_bytes: m.mem_total_bytes,
                load_avg_1m: m.load_avg_1m,
            }),
            sessions: sessions_dto,
            blocks: blocks_dto,
        });
    }

    // Sort waiting items by status priority desc, then recency desc
    waiting_items.sort_by(|a, b| {
        status_rank(&b.state)
            .cmp(&status_rank(&a.state))
            .then_with(|| b.updated_ms.cmp(&a.updated_ms))
    });

    MobileWorkspaceDto {
        appearance: cfg.appearance.clone(),
        light_theme: cfg.light_theme.clone(),
        dark_theme: cfg.dark_theme.clone(),
        language: cfg.language.clone(),
        font_size: cfg.font_size,
        hosts,
        waiting_items,
        themes: Theme::ALL.iter().copied().map(ThemeDto::from).collect(),
    }
}
