//! Singleton mobile engine wrapping `retty_core::state::host::Backend`.

use crate::frame_pack::{pack_frame, pack_kitty_rgba};
use crate::snapshot::build_workspace_dto;
use anyhow::{anyhow, Result};
use base64::Engine as _;
use retty_core::agent_chat::{
    detect_agent_from_screen, detect_pane_agent, encode_thumbnail_jpeg,
    extract_live_activity_lines, extract_screen_fingerprints, fetch_transcript_snapshot_with_options,
    AgentConversationSnapshot, AgentKind, TranscriptTailCache,
};
use retty_core::config::{normalize_jump_hops, AppConfig, HostBackend, HostConfig, JumpHopConfig};
use retty_core::image_preview::{
    decode_file_url_to_path, extract_http_url, is_http_url, is_image_extension,
    ImagePreviewSource,
};
use retty_core::ssh::HostSshKey;
use retty_core::state::host::{encode_bracketed_paste, Backend, FileAttachment, HostCommand};
use retty_core::theme::Theme;
use retty_core::vt::ffi::{RETTY_FLAG_SPACER_TAIL, RETTY_FLAG_WIDE};
use retty_core::vt::{ghostty_key_from_name, RenderedFrame};
use serde::{Deserialize, Serialize};
use std::collections::HashMap;
use std::fs;
use std::path::PathBuf;
use std::sync::{Arc, Mutex, OnceLock};

pub struct MobileEngine {
    pub backend: Arc<Backend>,
    pub config: Mutex<AppConfig>,
    pub config_path: PathBuf,
    pub transcript_cache: Arc<TranscriptTailCache>,
    pub chat_snapshot_revs: Mutex<HashMap<(String, String), (u64, AgentConversationSnapshot)>>,
}

static ENGINE: OnceLock<Arc<MobileEngine>> = OnceLock::new();

#[derive(Deserialize)]
pub struct JumpHopInput {
    pub host: String,
    #[serde(default)]
    pub password: Option<String>,
}

#[derive(Deserialize)]
#[serde(tag = "type", rename_all = "snake_case")]
pub enum MobileCommand {
    AddHost {
        label: String,
        url: String,
        #[serde(default)]
        backup_url: Option<String>,
        backend: String,
        jump_host: Option<String>,
        #[serde(default)]
        jump_hops: Option<Vec<JumpHopInput>>,
        ssh_password: Option<String>,
        ssh_private_key: Option<String>,
        ssh_key_passphrase: Option<String>,
        #[serde(default)]
        allow_duplicate: bool,
    },
    UpdateHost {
        host_id: String,
        label: String,
        url: String,
        #[serde(default)]
        backup_url: Option<String>,
        backend: String,
        jump_host: Option<String>,
        #[serde(default)]
        jump_hops: Option<Vec<JumpHopInput>>,
        ssh_password: Option<String>,
        ssh_private_key: Option<String>,
        ssh_key_passphrase: Option<String>,
        #[serde(default)]
        allow_duplicate: bool,
    },
    RemoveHost {
        host_id: String,
    },
    Reconnect {
        host_id: String,
    },
    ReconnectAll,
    NewSession {
        host_id: String,
        label: Option<String>,
    },
    NewWindow {
        host_id: String,
        session_id: String,
        anchor_block_id: Option<String>,
    },
    NewFloatingPane {
        host_id: String,
        session_id: String,
        window_id: Option<String>,
        anchor_block_id: Option<String>,
    },
    FloatBlock {
        host_id: String,
        session_id: String,
        window_id: Option<String>,
        block_id: String,
    },
    UnfloatBlock {
        host_id: String,
        session_id: String,
        block_id: String,
        anchor_tiled_block_id: Option<String>,
    },
    SplitBlock {
        host_id: String,
        session_id: String,
        anchor_block_id: String,
        direction: String,
    },
    CloseBlock {
        host_id: String,
        session_id: String,
        block_id: String,
    },
    CloseWindow {
        host_id: String,
        session_id: String,
        window_id: String,
    },
    CloseSession {
        host_id: String,
        session_id: String,
    },
    ZoomBlock {
        host_id: String,
        session_id: String,
        block_id: String,
    },
    FocusWindow {
        host_id: String,
        session_id: String,
        window_id: String,
    },
    FocusBlock {
        host_id: String,
        session_id: String,
        block_id: String,
    },
    OwnBlock {
        host_id: String,
        session_id: String,
        block_id: String,
    },
    RenameSession {
        host_id: String,
        session_id: String,
        label: String,
    },
    RenameWindow {
        host_id: String,
        session_id: String,
        window_id: String,
        label: String,
    },
    RenameBlock {
        host_id: String,
        session_id: String,
        block_id: String,
        label: String,
    },
    ResizePane {
        host_id: String,
        session_id: String,
        direction: String,
        before_block_id: String,
        after_block_id: String,
        ratio: f64,
    },
    MoveWindow {
        host_id: String,
        session_id: String,
        window_id: String,
        before_window_id: Option<String>,
    },
    MoveBlock {
        host_id: String,
        session_id: String,
        block_id: String,
        anchor_block_id: String,
        direction: String,
        side: String,
    },
    SwapBlocks {
        host_id: String,
        session_id: String,
        block_id: String,
        other_block_id: String,
    },
    ClearBlock {
        host_id: String,
        session_id: String,
        block_id: String,
    },
    MarkSeen {
        host_id: String,
        block_id: String,
    },
    SetAppearance {
        appearance: String,
        light_theme: String,
        dark_theme: String,
        system_dark: bool,
    },
    SetFontSize {
        font_size: f32,
    },
    SetLanguage {
        language: String,
    },
    GenerateSshKey {
        comment: Option<String>,
        passphrase: Option<String>,
    },
    DeriveSshPublicKey {
        private_key_pem: String,
        passphrase: Option<String>,
    },
    CopyKeyToHost {
        host_id: Option<String>,
        url: String,
        #[serde(default)]
        jump_hops: Vec<JumpHopInput>,
        ssh_password: Option<String>,
        ssh_private_key: String,
        ssh_key_passphrase: Option<String>,
    },
    SetHostMetricsEnabled {
        enabled: bool,
    },
    DetectLinkAt {
        host_id: String,
        block_id: String,
        col: u16,
        row: u16,
    },
    FetchRemoteImage {
        host_id: String,
        block_id: String,
        raw_path: String,
    },
    AgentChatListSessions {
        host_id: String,
        block_id: Option<String>,
        agent_hint: Option<String>,
    },
    AgentChatListFiles {
        host_id: String,
        block_id: String,
    },
    AgentChatSnapshot {
        host_id: String,
        block_id: String,
        session_id: Option<String>,
        session_path: Option<String>,
        agent_kind: Option<String>,
        #[serde(default)]
        force_reload: bool,
        #[serde(default)]
        known_rev: Option<u64>,
        #[serde(default)]
        load_earlier: bool,
        #[serde(default)]
        user_selected: bool,
    },
    AgentChatSendPrompt {
        host_id: String,
        session_id: String,
        block_id: String,
        text: String,
        #[serde(default)]
        submit_key: Option<String>,
    },
    AgentChatInterrupt {
        host_id: String,
        session_id: String,
        block_id: String,
    },
    AgentChatQuickInput {
        host_id: String,
        session_id: String,
        block_id: String,
        sequence: String,
    },
    AgentChatProbeUsage {
        host_id: String,
        session_id: String,
        block_id: String,
        agent_kind: Option<String>,
        active_model: Option<String>,
        #[serde(default)]
        manual: bool,
    },
    AgentChatListModels {
        host_id: String,
        session_id: String,
        block_id: String,
        agent_kind: Option<String>,
        #[serde(default)]
        force_refresh: bool,
    },
    AgentChatSwitchModel {
        host_id: String,
        session_id: String,
        block_id: String,
        agent_kind: Option<String>,
        model_id: Option<String>,
        model_label: Option<String>,
        effort: Option<String>,
    },
    AgentChatFetchThumb {
        host_id: String,
        block_id: String,
        raw_path: String,
        #[serde(default)]
        max_dim: Option<u32>,
    },
    StartServerInstall {
        host_id: String,
    },
    GetServerInstallStatus {
        task_id: u64,
    },
    CancelServerInstall {
        task_id: u64,
    },
}

fn parse_backend(s: &str) -> HostBackend {
    if s.eq_ignore_ascii_case("herdr-core") || s.eq_ignore_ascii_case("herdr") {
        HostBackend::HerdrCore
    } else {
        HostBackend::Rex
    }
}

fn normalize_optional_backup_url(
    raw: Option<String>,
    backend: HostBackend,
) -> Result<Option<String>> {
    let Some(raw_str) = raw else {
        return Ok(None);
    };
    let trimmed = raw_str.trim();
    if trimmed.is_empty() {
        return Ok(None);
    }
    let (base, inline_jump) = retty_core::config::split_inline_jump(trimmed);
    let normalized = retty_core::config::normalize_host_url_for_backend(&base, backend)
        .map_err(|e| anyhow!("Backup connection: {e}"))?;
    let resolved_jump = match inline_jump {
        Some(j) => retty_core::config::normalize_jump_host(&j).map_err(|e| anyhow!(e))?,
        None => None,
    };
    Ok(Some(retty_core::config::ssh_url_with_jump(
        &normalized,
        resolved_jump.as_deref(),
    )))
}

impl MobileEngine {
    pub fn init(data_dir: &str, system_dark: bool) -> Arc<Self> {
        ENGINE
            .get_or_init(|| {
                retty_core::vt::init_kitty_graphics();
                let dir = PathBuf::from(data_dir);
                let _ = fs::create_dir_all(&dir);
                let config_path = dir.join("mobile_config.json");

                let mut cfg = fs::read_to_string(&config_path)
                    .ok()
                    .and_then(|txt| serde_json::from_str::<AppConfig>(&txt).ok())
                    .unwrap_or_else(|| {
                        let mut c = AppConfig::default();
                        // Mobile has no local Rex daemon by default; start with an empty host list
                        // so the user adds their Mac/Linux Rex or herdr-core hosts cleanly.
                        c.hosts.clear();
                        c
                    });

                // Strip any accidental `local://` hosts and deduplicate same-protocol same-address
                // hosts on mobile builds (persisting cleaned config immediately if duplicates existed).
                let before_len = cfg.hosts.len();
                cfg.hosts.retain(|h| !h.url.starts_with("local://"));
                let deduped = cfg.deduplicate_hosts();
                if deduped || cfg.hosts.len() != before_len {
                    if let Ok(json) = serde_json::to_string_pretty(&cfg) {
                        let _ = fs::write(&config_path, json);
                    }
                }

                let theme = Theme::resolve(
                    &cfg.appearance,
                    &cfg.light_theme,
                    &cfg.dark_theme,
                    system_dark,
                );
                let backend = Backend::start(cfg.clone(), theme.terminal_spec());

                let quota_cache_path = dir.join("quota_cache.json");
                Arc::new(Self {
                    backend,
                    config: Mutex::new(cfg),
                    config_path,
                    transcript_cache: Arc::new(TranscriptTailCache::with_storage_path(Some(
                        quota_cache_path,
                    ))),
                    chat_snapshot_revs: Mutex::new(HashMap::new()),
                })
            })
            .clone()
    }

    pub fn get() -> Option<Arc<Self>> {
        ENGINE.get().cloned()
    }

    fn save_config(&self, cfg: &AppConfig) {
        if let Ok(json) = serde_json::to_string_pretty(cfg) {
            let _ = fs::write(&self.config_path, json);
        }
    }

    pub fn workspace_json(&self) -> String {
        let snaps = self.backend.snapshots();
        let cfg = self
            .config
            .lock()
            .map(|c| c.clone())
            .unwrap_or_default();
        let dto = build_workspace_dto(&cfg, &snaps);
        serde_json::to_string(&dto).unwrap_or_else(|_| "{}".to_string())
    }

    /// Register an SSH private key in memory (sourced from Android Keystore / iOS Keychain).
    pub fn set_host_private_key(
        &self,
        host_id: &str,
        private_key_pem: Option<String>,
        passphrase: Option<String>,
    ) {
        let urls: Option<(String, Option<String>)> = self
            .config
            .lock()
            .ok()
            .and_then(|c| {
                c.hosts
                    .iter()
                    .find(|h| h.id == host_id)
                    .map(|h| (h.transport_url(), h.backup_transport_url()))
            });
        if let Some((url, backup_url)) = urls {
            let has_key = private_key_pem
                .as_deref()
                .is_some_and(|p| !p.trim().is_empty());
            let key = private_key_pem
                .filter(|p| !p.trim().is_empty())
                .map(|pem| HostSshKey {
                    private_key_pem: pem,
                    passphrase: passphrase.filter(|p| !p.is_empty()),
                });
            retty_core::ssh::set_host_private_key(&url, key.clone());
            if let Some(bu) = backup_url {
                retty_core::ssh::set_host_private_key(&bu, key);
            }
            if has_key {
                self.backend.send(HostCommand::Reconnect {
                    host_id: host_id.to_string(),
                });
            }
            self.backend.notify_ui();
        }
    }

    pub fn dispatch_json(&self, json: &str) -> Result<String> {
        let cmd: MobileCommand = serde_json::from_str(json)?;
        match cmd {
            MobileCommand::AddHost {
                label,
                url,
                backup_url,
                backend,
                jump_host,
                jump_hops,
                ssh_password,
                ssh_private_key,
                ssh_key_passphrase,
                allow_duplicate,
            } => {
                let parsed_backend = parse_backend(&backend);
                let mut host = HostConfig::new_full(label, url, parsed_backend, jump_host);
                host.backup_url = normalize_optional_backup_url(backup_url, parsed_backend)?;
                if let Some(raw_hops) = jump_hops {
                    let pairs: Vec<(String, String)> = raw_hops
                        .into_iter()
                        .map(|h| (h.host, h.password.unwrap_or_default()))
                        .collect();
                    let normalized = normalize_jump_hops(&pairs)
                        .map_err(|e| anyhow!(e))?;
                    host.jump_hops = normalized;
                    host.jump_host = host.effective_jump_host_string();
                }
                host.ssh_password = ssh_password.filter(|p| !p.is_empty());
                host.allow_duplicate = allow_duplicate;
                let new_key = host.dedupe_key();
                // Prevent automatic duplicate hosts with the exact same protocol, address/port,
                // and jump chain unless the user explicitly confirmed "Add Anyway".
                if !allow_duplicate {
                    let existing_id: Option<String> = self.config.lock().ok().and_then(|cfg| {
                        cfg.hosts
                            .iter()
                            .find(|h| h.dedupe_key() == new_key)
                            .map(|h| h.id.clone())
                    });
                    if let Some(existing_id) = existing_id {
                        if let Some(pem) = ssh_private_key.filter(|p| !p.trim().is_empty()) {
                            let key_obj = HostSshKey {
                                private_key_pem: pem,
                                passphrase: ssh_key_passphrase.filter(|p| !p.is_empty()),
                            };
                            retty_core::ssh::set_host_private_key(
                                &host.transport_url(),
                                Some(key_obj.clone()),
                            );
                            if let Some(bu) = host.backup_transport_url() {
                                retty_core::ssh::set_host_private_key(&bu, Some(key_obj));
                            }
                        }
                        return Ok(existing_id);
                    }
                }
                let host_id = host.id.clone();
                if let Some(pem) = ssh_private_key.filter(|p| !p.trim().is_empty()) {
                    let key_obj = HostSshKey {
                        private_key_pem: pem,
                        passphrase: ssh_key_passphrase.filter(|p| !p.is_empty()),
                    };
                    retty_core::ssh::set_host_private_key(
                        &host.transport_url(),
                        Some(key_obj.clone()),
                    );
                    if let Some(bu) = host.backup_transport_url() {
                        retty_core::ssh::set_host_private_key(&bu, Some(key_obj));
                    }
                }
                if let Ok(mut cfg) = self.config.lock() {
                    cfg.hosts.push(host.clone());
                    self.save_config(&cfg);
                }
                retty_core::ssh::set_host_auth(&host);
                self.backend.add_host_snapshot_now(host.clone());
                self.backend.send(HostCommand::AddHost { config: host });
                return Ok(host_id);
            }
            MobileCommand::UpdateHost {
                host_id,
                label,
                url,
                backup_url,
                backend,
                jump_host,
                jump_hops,
                ssh_password,
                ssh_private_key,
                ssh_key_passphrase,
                allow_duplicate,
            } => {
                let (prev_pw, prev_hops): (Option<String>, Vec<JumpHopConfig>) = self
                    .config
                    .lock()
                    .ok()
                    .and_then(|c| {
                        c.hosts
                            .iter()
                            .find(|h| h.id == host_id)
                            .map(|h| (h.ssh_password.clone(), h.effective_jump_hops()))
                    })
                    .unwrap_or((None, Vec::new()));

                let parsed_backend = parse_backend(&backend);
                let mut updated =
                    HostConfig::new_full(label, url, parsed_backend, jump_host);
                updated.id = host_id.clone();
                updated.backup_url = normalize_optional_backup_url(backup_url, parsed_backend)?;
                if let Some(raw_hops) = jump_hops {
                    let pairs: Vec<(String, String)> = raw_hops
                        .into_iter()
                        .map(|h| (h.host, h.password.unwrap_or_default()))
                        .collect();
                    let mut normalized = normalize_jump_hops(&pairs)
                        .map_err(|e| anyhow!(e))?;
                    // Preserve saved password for any hop whose password field was left blank
                    for hop in &mut normalized {
                        if hop.password.as_deref().is_none_or(|p| p.is_empty()) {
                            if let Some(prev) = prev_hops.iter().find(|p| p.host == hop.host) {
                                hop.password = prev.password.clone();
                            }
                        }
                    }
                    updated.jump_hops = normalized;
                    updated.jump_host = updated.effective_jump_host_string();
                } else {
                    // Legacy caller didn't pass `jump_hops`; preserve saved hop passwords if hosts match
                    for hop in &mut updated.jump_hops {
                        if hop.password.as_deref().is_none_or(|p| p.is_empty()) {
                            if let Some(prev) = prev_hops.iter().find(|p| p.host == hop.host) {
                                hop.password = prev.password.clone();
                            }
                        }
                    }
                }
                updated.ssh_password = ssh_password.filter(|p| !p.is_empty()).or(prev_pw);
                if let Some(pem) = ssh_private_key {
                    let key = if pem.trim().is_empty() {
                        None
                    } else {
                        Some(HostSshKey {
                            private_key_pem: pem,
                            passphrase: ssh_key_passphrase.filter(|p| !p.is_empty()),
                        })
                    };
                    retty_core::ssh::set_host_private_key(&updated.transport_url(), key.clone());
                    if let Some(bu) = updated.backup_transport_url() {
                        retty_core::ssh::set_host_private_key(&bu, key);
                    }
                }
                updated.allow_duplicate = allow_duplicate;
                let updated_key = updated.dedupe_key();
                if let Ok(mut cfg) = self.config.lock() {
                    if !allow_duplicate
                        && cfg
                            .hosts
                            .iter()
                            .any(|h| h.id != host_id && h.dedupe_key() == updated_key)
                    {
                        return Err(anyhow!(
                            "A host with the same protocol and address already exists"
                        ));
                    }
                    if let Some(slot) = cfg.hosts.iter_mut().find(|h| h.id == host_id) {
                        if slot.allow_duplicate {
                            updated.allow_duplicate = true;
                        }
                        *slot = updated.clone();
                    }
                    self.save_config(&cfg);
                }
                retty_core::ssh::set_host_auth(&updated);
                self.backend.send(HostCommand::UpdateHost { config: updated });
            }
            MobileCommand::RemoveHost { host_id } => {
                if let Ok(mut cfg) = self.config.lock() {
                    cfg.hosts.retain(|h| h.id != host_id);
                    self.save_config(&cfg);
                }
                self.transcript_cache.clear_for_host(&host_id);
                if let Ok(mut revs) = self.chat_snapshot_revs.lock() {
                    revs.retain(|(h, _), _| h != &host_id);
                }
                self.backend.remove_host_snapshot_now(&host_id);
                self.backend.send(HostCommand::RemoveHost { host_id });
            }
            MobileCommand::Reconnect { host_id } => {
                self.backend.send(HostCommand::Reconnect { host_id });
            }
            MobileCommand::ReconnectAll => {
                let b = self.backend.clone();
                let ids: Vec<String> = self
                    .backend
                    .snapshots()
                    .into_iter()
                    .map(|s| s.config.id)
                    .collect();
                self.backend.rt.spawn(async move {
                    retty_core::ssh_russh::clear_all_pooled_sessions().await;
                    for host_id in ids {
                        b.send(HostCommand::Reconnect { host_id });
                    }
                });
            }
            MobileCommand::NewSession { host_id, label } => {
                self.backend.send(HostCommand::NewSession {
                    host_id,
                    label,
                    shell: None,
                });
            }
            MobileCommand::NewWindow {
                host_id,
                session_id,
                anchor_block_id,
            } => {
                self.backend.send(HostCommand::NewWindow {
                    host_id,
                    session_id,
                    anchor_block_id,
                    shell: None,
                });
            }
            MobileCommand::NewFloatingPane {
                host_id,
                session_id,
                window_id,
                anchor_block_id,
            } => {
                self.backend.send(HostCommand::NewFloatingPane {
                    host_id,
                    session_id,
                    window_id,
                    anchor_block_id,
                    shell: None,
                });
            }
            MobileCommand::FloatBlock {
                host_id,
                session_id,
                window_id,
                block_id,
            } => {
                self.backend.send(HostCommand::FloatBlock {
                    host_id,
                    session_id,
                    window_id,
                    block_id,
                });
            }
            MobileCommand::UnfloatBlock {
                host_id,
                session_id,
                block_id,
                anchor_tiled_block_id,
            } => {
                self.backend.send(HostCommand::UnfloatBlock {
                    host_id,
                    session_id,
                    block_id,
                    anchor_tiled_block_id,
                });
            }
            MobileCommand::SplitBlock {
                host_id,
                session_id,
                anchor_block_id,
                direction,
            } => {
                self.backend.send(HostCommand::SplitBlock {
                    host_id,
                    session_id,
                    anchor_block_id,
                    direction,
                    shell: None,
                });
            }
            MobileCommand::CloseBlock {
                host_id,
                session_id,
                block_id,
            } => {
                self.backend.send(HostCommand::CloseBlock {
                    host_id,
                    session_id,
                    block_id,
                });
            }
            MobileCommand::CloseWindow {
                host_id,
                session_id,
                window_id,
            } => {
                self.backend.send(HostCommand::CloseWindow {
                    host_id,
                    session_id,
                    window_id,
                });
            }
            MobileCommand::CloseSession {
                host_id,
                session_id,
            } => {
                self.backend.send(HostCommand::CloseSession {
                    host_id,
                    session_id,
                });
            }
            MobileCommand::ZoomBlock {
                host_id,
                session_id,
                block_id,
            } => {
                self.backend.send(HostCommand::ZoomBlock {
                    host_id,
                    session_id,
                    block_id,
                });
            }
            MobileCommand::FocusWindow {
                host_id,
                session_id,
                window_id,
            } => {
                self.backend.send(HostCommand::FocusWindow {
                    host_id,
                    session_id,
                    window_id,
                });
            }
            MobileCommand::FocusBlock {
                host_id,
                session_id,
                block_id,
            } => {
                self.backend.send(HostCommand::FocusBlock {
                    host_id,
                    session_id,
                    block_id,
                });
            }
            MobileCommand::OwnBlock {
                host_id,
                session_id,
                block_id,
            } => {
                self.backend.send(HostCommand::OwnBlock {
                    host_id,
                    session_id,
                    block_id,
                });
            }
            MobileCommand::RenameSession {
                host_id,
                session_id,
                label,
            } => {
                self.backend.send(HostCommand::RenameSession {
                    host_id,
                    session_id,
                    label,
                });
            }
            MobileCommand::RenameWindow {
                host_id,
                session_id,
                window_id,
                label,
            } => {
                self.backend.send(HostCommand::RenameWindow {
                    host_id,
                    session_id,
                    window_id,
                    label,
                });
            }
            MobileCommand::RenameBlock {
                host_id,
                session_id,
                block_id,
                label,
            } => {
                self.backend.send(HostCommand::RenameBlock {
                    host_id,
                    session_id,
                    block_id,
                    label,
                });
            }
            MobileCommand::ResizePane {
                host_id,
                session_id,
                direction,
                before_block_id,
                after_block_id,
                ratio,
            } => {
                self.backend.send(HostCommand::ResizePane {
                    host_id,
                    session_id,
                    direction,
                    before_block_id,
                    after_block_id,
                    ratio,
                });
            }
            MobileCommand::MoveWindow {
                host_id,
                session_id,
                window_id,
                before_window_id,
            } => {
                self.backend.send(HostCommand::MoveWindow {
                    host_id,
                    session_id,
                    window_id,
                    before_window_id,
                });
            }
            MobileCommand::MoveBlock {
                host_id,
                session_id,
                block_id,
                anchor_block_id,
                direction,
                side,
            } => {
                self.backend.send(HostCommand::MoveBlock {
                    host_id,
                    session_id,
                    block_id,
                    anchor_block_id,
                    direction,
                    side,
                });
            }
            MobileCommand::SwapBlocks {
                host_id,
                session_id,
                block_id,
                other_block_id,
            } => {
                self.backend.send(HostCommand::SwapBlocks {
                    host_id,
                    session_id,
                    block_id,
                    other_block_id,
                });
            }
            MobileCommand::ClearBlock {
                host_id,
                session_id,
                block_id,
            } => {
                if let Some(st) = self.backend.terminal_state(&host_id, &block_id) {
                    st.clear_local(true);
                }
                self.backend.send(HostCommand::ClearBlock {
                    host_id,
                    session_id,
                    block_id,
                });
            }
            MobileCommand::MarkSeen { host_id, block_id } => {
                self.backend.mark_seen(&host_id, &block_id);
            }
            MobileCommand::SetAppearance {
                appearance,
                light_theme,
                dark_theme,
                system_dark,
            } => {
                let resolved = Theme::resolve(&appearance, &light_theme, &dark_theme, system_dark);
                if let Ok(mut cfg) = self.config.lock() {
                    cfg.appearance = appearance;
                    cfg.light_theme = light_theme;
                    cfg.dark_theme = dark_theme;
                    self.save_config(&cfg);
                }
                self.backend.set_terminal_theme(resolved.terminal_spec());
                self.backend.notify_ui();
            }
            MobileCommand::SetFontSize { font_size } => {
                let clamped = font_size.clamp(9.0, 28.0);
                if let Ok(mut cfg) = self.config.lock() {
                    cfg.font_size = clamped;
                    self.save_config(&cfg);
                }
                self.backend.notify_ui();
            }
            MobileCommand::SetLanguage { language } => {
                if let Ok(mut cfg) = self.config.lock() {
                    cfg.language = language;
                    self.save_config(&cfg);
                }
                self.backend.notify_ui();
            }
            MobileCommand::GenerateSshKey { comment, passphrase } => {
                let c = comment
                    .as_deref()
                    .map(str::trim)
                    .filter(|s| !s.is_empty())
                    .unwrap_or("retty-mobile");
                let gen = retty_core::ssh_russh::generate_ed25519_key(c, passphrase.as_deref())?;
                return Ok(serde_json::to_string(&gen)?);
            }
            MobileCommand::DeriveSshPublicKey {
                private_key_pem,
                passphrase,
            } => {
                let (public_key, fingerprint) = retty_core::ssh_russh::derive_public_key(
                    &private_key_pem,
                    passphrase.as_deref(),
                )?;
                let val = serde_json::json!({
                    "public_key": public_key,
                    "fingerprint": fingerprint,
                });
                return Ok(val.to_string());
            }
            MobileCommand::CopyKeyToHost {
                host_id,
                url,
                jump_hops,
                ssh_password,
                ssh_private_key,
                ssh_key_passphrase,
            } => {
                let (public_key, fingerprint) = retty_core::ssh_russh::derive_public_key(
                    &ssh_private_key,
                    ssh_key_passphrase.as_deref(),
                )?;

                // Fall back to saved host/hop passwords and any existing key if editing an existing host
                let (saved_pw, saved_hops, saved_transport_url) = host_id
                    .as_deref()
                    .and_then(|hid| {
                        self.config.lock().ok().and_then(|c| {
                            c.hosts.iter().find(|h| h.id == hid).map(|h| {
                                (
                                    h.ssh_password.clone(),
                                    h.effective_jump_hops(),
                                    Some(h.transport_url()),
                                )
                            })
                        })
                    })
                    .unwrap_or((None, Vec::new(), None));

                let effective_target_pw = ssh_password
                    .filter(|p| !p.is_empty())
                    .or(saved_pw);

                let pairs: Vec<(String, String)> = jump_hops
                    .into_iter()
                    .map(|h| (h.host, h.password.unwrap_or_default()))
                    .collect();
                let mut normalized_hops = normalize_jump_hops(&pairs).map_err(|e| anyhow!(e))?;
                for hop in &mut normalized_hops {
                    if hop.password.as_deref().is_none_or(|p| p.is_empty()) {
                        if let Some(prev) = saved_hops.iter().find(|p| p.host == hop.host) {
                            hop.password = prev.password.clone();
                        }
                    }
                }
                let hop_tuples: Vec<(String, Option<String>)> = normalized_hops
                    .into_iter()
                    .map(|h| (h.host, h.password))
                    .collect();

                let existing_key = saved_transport_url
                    .as_deref()
                    .and_then(retty_core::ssh::lookup_host_private_key);
                let existing_pem = existing_key.as_ref().map(|k| k.private_key_pem.as_str());
                let existing_pass = existing_key.as_ref().and_then(|k| k.passphrase.as_deref());

                let trusted_count = self.backend.rt.block_on(
                    retty_core::ssh_russh::copy_key_to_host_and_trust(
                        &url,
                        &hop_tuples,
                        effective_target_pw.as_deref(),
                        existing_pem,
                        existing_pass,
                        &public_key,
                    ),
                )?;

                if let Some(hid) = host_id {
                    self.backend.send(HostCommand::Reconnect { host_id: hid });
                }

                let val = serde_json::json!({
                    "trusted_count": trusted_count,
                    "public_key": public_key,
                    "fingerprint": fingerprint,
                });
                return Ok(val.to_string());
            }
            MobileCommand::SetHostMetricsEnabled { enabled } => {
                self.backend.set_host_metrics_enabled(enabled);
                return Ok(String::new());
            }
            MobileCommand::DetectLinkAt {
                host_id,
                block_id,
                col,
                row,
            } => {
                if let Some((start_col, end_col, target, kind)) =
                    self.detect_link_at(&host_id, &block_id, col, row)
                {
                    let val = serde_json::json!({
                        "kind": kind.as_str(),
                        "target": target,
                        "start_col": start_col,
                        "end_col": end_col,
                    });
                    return Ok(val.to_string());
                }
                return Ok(String::new());
            }
            MobileCommand::FetchRemoteImage {
                host_id,
                block_id,
                raw_path,
            } => {
                let cwd = self
                    .backend
                    .snapshots()
                    .into_iter()
                    .find(|h| h.config.id == host_id)
                    .and_then(|h| h.blocks.get(&block_id).and_then(|b| b.pwd.clone()));
                let rx = self.backend.fetch_image_preview(
                    host_id,
                    ImagePreviewSource::from_raw(raw_path, cwd),
                    None,
                    false,
                );
                let (bytes, resolved_path) = self
                    .backend
                    .rt
                    .block_on(async { rx.recv().await })
                    .map_err(|_| anyhow!("Image preview loader cancelled"))??;
                let filename = resolved_path
                    .rsplit(['/', '\\'])
                    .next()
                    .filter(|s| !s.is_empty())
                    .unwrap_or("image")
                    .to_string();
                let b64 = base64::engine::general_purpose::STANDARD.encode(&bytes);
                let val = serde_json::json!({
                    "base64": b64,
                    "resolved_path": resolved_path,
                    "filename": filename,
                    "byte_len": bytes.len(),
                });
                return Ok(val.to_string());
            }
            MobileCommand::AgentChatListSessions {
                host_id,
                block_id,
                agent_hint,
            } => {
                let (cwd, detected_agent, pane_title, block_clone) = {
                    let snaps = self.backend.snapshots();
                    let block = snaps
                        .iter()
                        .find(|h| h.config.id == host_id)
                        .and_then(|h| block_id.as_deref().and_then(|b| h.blocks.get(b)));
                    let cwd = block.and_then(|b| b.pwd.clone());
                    let detected = detect_pane_agent(block);
                    let title = block.and_then(|b| {
                        b.task_title()
                            .map(String::from)
                            .or_else(|| (!b.title.trim().is_empty()).then(|| b.title.clone()))
                    });
                    (cwd, detected, title, block.cloned())
                };
                let (screen_fps, screen_agent) = block_id
                    .as_deref()
                    .and_then(|bid| self.backend.terminal_state(&host_id, bid))
                    .map(|st| {
                        let txt = st.snapshot_frame().plain_text();
                        (extract_screen_fingerprints(&txt), detect_agent_from_screen(&txt))
                    })
                    .unwrap_or_else(|| (Vec::new(), AgentKind::Unknown));

                let hint = agent_hint
                    .as_deref()
                    .map(AgentKind::parse_hint)
                    .filter(|k| *k != AgentKind::Unknown)
                    .unwrap_or_else(|| {
                        if detected_agent != AgentKind::Unknown {
                            detected_agent
                        } else {
                            screen_agent
                        }
                    });
                let pane_pids =
                    retty_core::agent_chat::extract_pane_agent_pids(block_clone.as_ref(), hint);
                let backend = self.backend.clone();
                let sessions = self.backend.rt.block_on(async move {
                    retty_core::agent_chat::discover_host_sessions_for_pane(
                        &backend,
                        &host_id,
                        cwd.as_deref(),
                        hint,
                        pane_title.as_deref(),
                        &screen_fps,
                        &pane_pids,
                    )
                    .await
                    .map(|r| r.candidates)
                })?;
                return Ok(serde_json::json!({ "sessions": sessions }).to_string());
            }
            MobileCommand::AgentChatListFiles { host_id, block_id } => {
                let cwd = self
                    .backend
                    .snapshots()
                    .into_iter()
                    .find(|h| h.config.id == host_id)
                    .and_then(|h| h.blocks.get(&block_id).and_then(|m| m.pwd.clone()))
                    .and_then(|raw| retty_core::state::host::normalize_pwd_path(&raw))
                    .or_else(|| {
                        self.backend
                            .terminal_state(&host_id, &block_id)
                            .and_then(|st| st.pwd())
                            .and_then(|raw| retty_core::state::host::normalize_pwd_path(&raw))
                    });
                let backend = self.backend.clone();
                let files = self.backend.rt.block_on(async move {
                    retty_core::agent_chat::list_workspace_files(&backend, &host_id, cwd.as_deref())
                        .await
                })?;
                return Ok(serde_json::json!({ "files": files }).to_string());
            }
            MobileCommand::AgentChatSnapshot {
                host_id,
                block_id,
                session_id,
                session_path,
                agent_kind,
                force_reload,
                known_rev,
                load_earlier,
                user_selected,
            } => {
                let pane_key = (host_id.clone(), block_id.clone());
                let (
                    cwd,
                    detected_agent,
                    fallback_title,
                    pane_title,
                    is_working,
                    is_blocked,
                    status_title,
                    status_msg,
                    block_clone,
                ) = {
                    let snaps = self.backend.snapshots();
                    let block = snaps
                        .iter()
                        .find(|h| h.config.id == host_id)
                        .and_then(|h| h.blocks.get(&block_id));
                    let term_pwd = self
                        .backend
                        .terminal_state(&host_id, &block_id)
                        .and_then(|t| t.pwd());
                    let cwd = block
                        .and_then(|b| b.pwd.as_deref())
                        .and_then(retty_core::state::host::normalize_pwd_path)
                        .or_else(|| {
                            term_pwd
                                .as_deref()
                                .and_then(retty_core::state::host::normalize_pwd_path)
                        });
                    let detected = detect_pane_agent(block);
                    let ptitle = block.and_then(|b| {
                        b.task_title()
                            .map(String::from)
                            .or_else(|| (!b.title.trim().is_empty()).then(|| b.title.clone()))
                    });
                    let title = ptitle
                        .clone()
                        .unwrap_or_else(|| detected.display_name().to_string());
                    let top = block.and_then(|b| b.top_status());
                    let top_state = top.map(|s| s.state.as_str());
                    let working = top_state == Some("working");
                    let blocked = top_state == Some("blocked");
                    let st_title = top.and_then(|s| s.title.clone());
                    let st_msg = top.and_then(|s| s.msg.clone());
                    (
                        cwd,
                        detected,
                        title,
                        ptitle,
                        working,
                        blocked,
                        st_title,
                        st_msg,
                        block.cloned(),
                    )
                };

                let (screen_fps, screen_agent, live_tail, live_plain_opt) = self
                    .backend
                    .terminal_state(&host_id, &block_id)
                    .map(|st| {
                        let txt = st.snapshot_frame().plain_text();
                        let tail = if is_working || is_blocked {
                            extract_live_activity_lines(&txt, 5)
                        } else {
                            Vec::new()
                        };
                        let fps = extract_screen_fingerprints(&txt);
                        let agent = detect_agent_from_screen(&txt);
                        (fps, agent, tail, Some(txt))
                    })
                    .unwrap_or_else(|| (Vec::new(), AgentKind::Unknown, Vec::new(), None));

                let hint = agent_kind
                    .as_deref()
                    .map(AgentKind::parse_hint)
                    .filter(|k| *k != AgentKind::Unknown)
                    .unwrap_or_else(|| {
                        if detected_agent != AgentKind::Unknown {
                            detected_agent
                        } else {
                            screen_agent
                        }
                    });

                let pane_pids =
                    retty_core::agent_chat::extract_pane_agent_pids(block_clone.as_ref(), hint);
                let binding_invalidated = self.transcript_cache.evaluate_pane_binding_invalidation(
                    &host_id,
                    &block_id,
                    &pane_pids,
                    cwd.as_deref(),
                    session_path.as_deref(),
                );
                let screen_state = live_plain_opt
                    .as_deref()
                    .map(|p| retty_core::agent_chat::classify_live_agent_screen(p, hint))
                    .unwrap_or(retty_core::agent_chat::LiveScreenSessionState::Ongoing);
                let drop_auto_binding = !user_selected
                    && (screen_state == retty_core::agent_chat::LiveScreenSessionState::FreshEmpty
                        || binding_invalidated
                        || (force_reload && session_path.is_some()));
                let (effective_session_id, effective_session_path) = if drop_auto_binding {
                    (None, None)
                } else {
                    (session_id, session_path)
                };
                let did_discover = effective_session_path
                    .as_deref()
                    .is_none_or(|s| s.trim().is_empty());

                let backend = self.backend.clone();
                let cache = self.transcript_cache.clone();
                let snap = self.backend.rt.block_on(async move {
                    let mut available = Vec::new();
                    let resolved: Option<(String, String, AgentKind, String)> =
                        if let Some(p) = effective_session_path.filter(|s| !s.trim().is_empty()) {
                            let id = effective_session_id.unwrap_or_else(|| p.clone());
                            Some((id, p, hint, fallback_title.clone()))
                        } else {
                            let disc = retty_core::agent_chat::discover_host_sessions_for_pane(
                                &backend,
                                &host_id,
                                cwd.as_deref(),
                                hint,
                                pane_title.as_deref(),
                                &screen_fps,
                                &pane_pids,
                            )
                            .await?;
                            let picked = retty_core::agent_chat::select_best_session_candidate(
                                &disc.candidates,
                                hint,
                                cwd.as_deref(),
                                effective_session_id.as_deref(),
                                disc.exact_session_id.as_deref(),
                                screen_state,
                            );
                            let picked_owned = picked.cloned();
                            if !user_selected {
                                let exact_pid = disc.exact_session_id.is_some()
                                    && picked_owned.as_ref().is_some_and(|c| {
                                        Some(c.id.as_str()) == disc.exact_session_id.as_deref()
                                    });
                                cache.record_pane_auto_binding(
                                    &host_id,
                                    &block_id,
                                    picked_owned.as_ref().map(|c| c.id.as_str()),
                                    picked_owned.as_ref().map(|c| c.path.as_str()),
                                    picked_owned.as_ref().and_then(|c| c.cwd.as_deref()),
                                    &pane_pids,
                                    cwd.as_deref(),
                                    exact_pid,
                                );
                            }
                            available = disc.candidates;
                            picked_owned.map(|best| {
                                let ft = if best.title.trim().is_empty() {
                                    fallback_title.clone()
                                } else {
                                    best.title
                                };
                                (best.id, best.path, best.agent, ft)
                            })
                        };

                    let make_empty_conv = || retty_core::agent_chat::AgentConversationSnapshot {
                        session_id: String::new(),
                        session_path: String::new(),
                        agent: hint,
                        driver: retty_core::agent_chat::AgentChatDriverKind::TranscriptPty,
                        title: fallback_title.clone(),
                        model: None,
                        cwd: cwd.clone(),
                        file_bytes: 0,
                        total_steps: 0,
                        turns: Vec::new(),
                        available_sessions: Vec::new(),
                        live_tail_lines: Vec::new(),
                        tasks: Vec::new(),
                        usage: None,
                        vt_screen_lines: Vec::new(),
                        pending_approval: None,
                        has_earlier_history: false,
                        earlier_bytes: 0,
                    };

                    let mut conv = if let Some((
                        resolved_id,
                        resolved_path,
                        resolved_agent,
                        resolved_title,
                    )) = resolved
                    {
                        fetch_transcript_snapshot_with_options(
                            &backend,
                            &cache,
                            &host_id,
                            &resolved_id,
                            &resolved_path,
                            resolved_agent,
                            &resolved_title,
                            is_working,
                            force_reload,
                            load_earlier,
                        )
                        .await?
                    } else {
                        make_empty_conv()
                    };

                    // Self-healing post-fetch verification for existing auto-bound sessions:
                    // 1) Guard 1: parsed transcript CWD conflicts with live pane CWD.
                    // 2) Guard 2: live VT screen fingerprints disagree with bound turns, or a non-exact
                    //    binding can be upgraded to a deterministic OS-level PID match.
                    if !user_selected && !did_discover && !conv.session_path.is_empty() {
                        let is_exact =
                            cache.is_binding_exact_pid(&host_id, &block_id, &conv.session_path);
                        let cwd_conflict = !is_exact
                            && cwd.as_deref().is_some_and(|pane_cwd| {
                                conv.cwd.as_deref().is_some_and(|sc| {
                                    !retty_core::agent_chat::paths_match_cwd(sc, pane_cwd)
                                })
                            });
                        if cwd_conflict {
                            if let Ok(disc) = retty_core::agent_chat::discover_host_sessions_for_pane(
                                &backend,
                                &host_id,
                                cwd.as_deref(),
                                hint,
                                pane_title.as_deref(),
                                &screen_fps,
                                &pane_pids,
                            )
                            .await
                            {
                                let picked = retty_core::agent_chat::select_best_session_candidate(
                                    &disc.candidates,
                                    hint,
                                    cwd.as_deref(),
                                    None,
                                    disc.exact_session_id.as_deref(),
                                    screen_state,
                                )
                                .cloned();
                                let exact_pid = disc.exact_session_id.is_some()
                                    && picked.as_ref().is_some_and(|c| {
                                        Some(c.id.as_str()) == disc.exact_session_id.as_deref()
                                    });
                                cache.record_pane_auto_binding(
                                    &host_id,
                                    &block_id,
                                    picked.as_ref().map(|c| c.id.as_str()),
                                    picked.as_ref().map(|c| c.path.as_str()),
                                    picked.as_ref().and_then(|c| c.cwd.as_deref()),
                                    &pane_pids,
                                    cwd.as_deref(),
                                    exact_pid,
                                );
                                available = disc.candidates;
                                match picked {
                                    Some(cand) if cand.path != conv.session_path => {
                                        let ft = if cand.title.trim().is_empty() {
                                            fallback_title.clone()
                                        } else {
                                            cand.title.clone()
                                        };
                                        if let Ok(rebound) = fetch_transcript_snapshot_with_options(
                                            &backend,
                                            &cache,
                                            &host_id,
                                            &cand.id,
                                            &cand.path,
                                            cand.agent,
                                            &ft,
                                            is_working,
                                            true,
                                            false,
                                        )
                                        .await
                                        {
                                            conv = rebound;
                                        }
                                    }
                                    None => {
                                        conv = make_empty_conv();
                                    }
                                    _ => {}
                                }
                            }
                        } else {
                            let fp_conflict = screen_state
                                == retty_core::agent_chat::LiveScreenSessionState::Ongoing
                                && screen_fps.len() >= 2
                                && !conv.turns.is_empty()
                                && retty_core::agent_chat::snapshot_matches_screen_fingerprints(
                                    &conv,
                                    &screen_fps,
                                ) == 0;
                            let needs_exact_upgrade = !is_exact
                                && !pane_pids.is_empty()
                                && matches!(
                                    hint,
                                    AgentKind::Agy | AgentKind::Claude | AgentKind::Omp
                                );
                            let should_probe = (fp_conflict
                                && cache.should_verify_binding_now(
                                    &host_id,
                                    &block_id,
                                    std::time::Duration::from_secs(6),
                                ))
                                || (needs_exact_upgrade
                                    && cache.should_verify_binding_now(
                                        &host_id,
                                        &block_id,
                                        std::time::Duration::from_secs(8),
                                    ));
                            if should_probe {
                                cache.mark_binding_verified(&host_id, &block_id);
                                if let Ok(disc) =
                                    retty_core::agent_chat::discover_host_sessions_for_pane(
                                        &backend,
                                        &host_id,
                                        cwd.as_deref(),
                                        hint,
                                        pane_title.as_deref(),
                                        &screen_fps,
                                        &pane_pids,
                                    )
                                    .await
                                {
                                    let decision =
                                        retty_core::agent_chat::pick_verified_rebind_candidate(
                                            &conv.session_id,
                                            &conv.session_path,
                                            &disc,
                                            hint,
                                            cwd.as_deref(),
                                            screen_state,
                                            fp_conflict,
                                        )
                                        .map(|opt| opt.cloned());
                                    match decision {
                                        None => {
                                            if disc.exact_session_id.as_deref()
                                                == Some(conv.session_id.as_str())
                                            {
                                                cache.record_pane_auto_binding(
                                                    &host_id,
                                                    &block_id,
                                                    Some(&conv.session_id),
                                                    Some(&conv.session_path),
                                                    conv.cwd.as_deref(),
                                                    &pane_pids,
                                                    cwd.as_deref(),
                                                    true,
                                                );
                                            }
                                        }
                                        Some(None) => {
                                            cache.record_pane_auto_binding(
                                                &host_id,
                                                &block_id,
                                                None,
                                                None,
                                                None,
                                                &pane_pids,
                                                cwd.as_deref(),
                                                false,
                                            );
                                            available = disc.candidates;
                                            conv = make_empty_conv();
                                        }
                                        Some(Some(cand)) => {
                                            let exact_pid = disc.exact_session_id.as_deref()
                                                == Some(cand.id.as_str());
                                            cache.record_pane_auto_binding(
                                                &host_id,
                                                &block_id,
                                                Some(&cand.id),
                                                Some(&cand.path),
                                                cand.cwd.as_deref(),
                                                &pane_pids,
                                                cwd.as_deref(),
                                                exact_pid,
                                            );
                                            available = disc.candidates;
                                            let ft = if cand.title.trim().is_empty() {
                                                fallback_title.clone()
                                            } else {
                                                cand.title.clone()
                                            };
                                            if let Ok(rebound) =
                                                fetch_transcript_snapshot_with_options(
                                                    &backend,
                                                    &cache,
                                                    &host_id,
                                                    &cand.id,
                                                    &cand.path,
                                                    cand.agent,
                                                    &ft,
                                                    is_working,
                                                    true,
                                                    false,
                                                )
                                                .await
                                            {
                                                conv = rebound;
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    if conv.cwd.is_none() {
                        conv.cwd = cwd;
                    }
                    if !available.is_empty() {
                        conv.available_sessions = available;
                    }
                    conv.live_tail_lines = live_tail;
                    if let Some(ref plain) = live_plain_opt {
                        conv.vt_screen_lines =
                            retty_core::agent_chat::extract_vt_screen_lines(plain, 24);
                        let live_model = retty_core::agent_chat::extract_vt_live_model(plain);
                        let effective_model = live_model.as_deref().or(conv.model.as_deref());
                        let vt_usage =
                            retty_core::agent_chat::extract_vt_usage_and_limits_for_model(
                                plain,
                                conv.agent,
                                effective_model,
                            );
                        conv.usage = retty_core::agent_chat::merge_usage(
                            conv.usage.take(),
                            vt_usage,
                            conv.model.as_deref(),
                            conv.agent,
                        );
                        if let Some(resolved_model) =
                            conv.usage.as_ref().and_then(|u| u.model.clone())
                        {
                            conv.model = Some(resolved_model);
                        }
                    }
                    if is_blocked {
                        conv.pending_approval = retty_core::agent_chat::extract_pending_approval(
                            live_plain_opt.as_deref(),
                            conv.agent,
                            &conv.turns,
                            status_title.as_deref(),
                            status_msg.as_deref(),
                        );
                    }
                    let quota_model = conv
                        .usage
                        .as_ref()
                        .and_then(|u| u.model.clone())
                        .or_else(|| conv.model.clone());
                    cache.merge_and_cache_quota(
                        &host_id,
                        conv.agent,
                        quota_model.as_deref(),
                        &mut conv.usage,
                    );
                    Ok::<_, anyhow::Error>(conv)
                })?;

                let rev = {
                    let mut guard = self
                        .chat_snapshot_revs
                        .lock()
                        .map_err(|_| anyhow!("Chat snapshot revision lock poisoned"))?;
                    if let Some((prev_rev, prev_snap)) = guard.get(&pane_key) {
                        if !force_reload && !load_earlier && prev_snap == &snap {
                            let r = *prev_rev;
                            if known_rev == Some(r) {
                                return Ok(format!("{{\"unchanged\":true,\"rev\":{r}}}"));
                            }
                            r
                        } else {
                            let next_rev = prev_rev.wrapping_add(1).max(1);
                            guard.insert(pane_key, (next_rev, snap.clone()));
                            next_rev
                        }
                    } else {
                        guard.insert(pane_key, (1, snap.clone()));
                        1
                    }
                };

                #[derive(Serialize)]
                struct SnapshotWithRev<'a> {
                    #[serde(flatten)]
                    snapshot: &'a AgentConversationSnapshot,
                    snapshot_rev: u64,
                }
                return Ok(serde_json::to_string(&SnapshotWithRev {
                    snapshot: &snap,
                    snapshot_rev: rev,
                })?);
            }
            MobileCommand::AgentChatProbeUsage {
                host_id,
                session_id,
                block_id,
                agent_kind,
                active_model,
                manual,
            } => {
                let kind = agent_kind
                    .as_deref()
                    .map(AgentKind::parse_hint)
                    .filter(|k| *k != AgentKind::Unknown)
                    .unwrap_or_else(|| {
                        let meta = self
                            .backend
                            .snapshots()
                            .into_iter()
                            .find(|h| h.config.id == host_id)
                            .and_then(|h| h.blocks.get(&block_id).cloned());
                        detect_pane_agent(meta.as_ref())
                    });
                let rx = self.backend.agent_chat_probe_usage_via_slash(
                    self.transcript_cache.clone(),
                    host_id,
                    session_id,
                    block_id,
                    kind,
                    active_model,
                    manual,
                );
                let usage_opt = self
                    .backend
                    .rt
                    .block_on(async move { rx.recv().await })
                    .map_err(|_| anyhow::anyhow!("usage probe cancelled"))??;
                return Ok(serde_json::to_string(&usage_opt)?);
            }
            MobileCommand::AgentChatListModels {
                host_id,
                session_id,
                block_id,
                agent_kind,
                force_refresh,
            } => {
                let kind = agent_kind
                    .as_deref()
                    .map(AgentKind::parse_hint)
                    .filter(|k| *k != AgentKind::Unknown)
                    .unwrap_or_else(|| {
                        let meta = self
                            .backend
                            .snapshots()
                            .into_iter()
                            .find(|h| h.config.id == host_id)
                            .and_then(|h| h.blocks.get(&block_id).cloned());
                        detect_pane_agent(meta.as_ref())
                    });
                let rx = self.backend.agent_chat_list_models(
                    host_id,
                    session_id,
                    block_id,
                    kind,
                    force_refresh,
                );
                let catalog = self
                    .backend
                    .rt
                    .block_on(async move { rx.recv().await })
                    .map_err(|_| anyhow::anyhow!("model catalog request cancelled"))??;
                return Ok(serde_json::to_string(&catalog)?);
            }
            MobileCommand::AgentChatSwitchModel {
                host_id,
                session_id,
                block_id,
                agent_kind,
                model_id,
                model_label,
                effort,
            } => {
                let kind = agent_kind
                    .as_deref()
                    .map(AgentKind::parse_hint)
                    .filter(|k| *k != AgentKind::Unknown)
                    .unwrap_or_else(|| {
                        let meta = self
                            .backend
                            .snapshots()
                            .into_iter()
                            .find(|h| h.config.id == host_id)
                            .and_then(|h| h.blocks.get(&block_id).cloned());
                        detect_pane_agent(meta.as_ref())
                    });
                let rx = self.backend.agent_chat_switch_model(
                    host_id,
                    session_id,
                    block_id,
                    kind,
                    model_id,
                    model_label,
                    effort,
                );
                self.backend
                    .rt
                    .block_on(async move { rx.recv().await })
                    .map_err(|_| anyhow::anyhow!("model switch cancelled"))??;
                return Ok(String::new());
            }
            MobileCommand::AgentChatSendPrompt {
                host_id,
                session_id,
                block_id,
                text,
                submit_key,
            } => {
                let trimmed = text.trim();
                if trimmed.is_empty() {
                    return Ok(String::new());
                }
                let is_slash_cmd = trimmed.starts_with('/') && !trimmed.contains('\n');
                if is_slash_cmd {
                    self.backend.send(HostCommand::WriteBlock {
                        host_id: host_id.clone(),
                        session_id: session_id.clone(),
                        block_id: block_id.clone(),
                        text: trimmed.to_string(),
                    });
                    let b = self.backend.clone();
                    std::thread::spawn(move || {
                        std::thread::sleep(std::time::Duration::from_millis(100));
                        b.send(HostCommand::WriteBlock {
                            host_id,
                            session_id,
                            block_id,
                            text: "\r".to_string(),
                        });
                    });
                } else {
                    let submit_bytes = match submit_key.as_deref() {
                        Some("alt_m") => "\x1bm",
                        _ => "\r",
                    };
                    let bracketed = self
                        .backend
                        .terminal_state(&host_id, &block_id)
                        .map(|s| s.bracketed_paste())
                        .unwrap_or(true);
                    let paste_text = if text.starts_with(' ') {
                        format!(" {trimmed}")
                    } else {
                        trimmed.to_string()
                    };
                    let paste_payload =
                        String::from_utf8_lossy(&encode_bracketed_paste(&paste_text, bracketed))
                            .into_owned();
                    self.backend.send(HostCommand::WriteBlock {
                        host_id: host_id.clone(),
                        session_id: session_id.clone(),
                        block_id: block_id.clone(),
                        text: paste_payload,
                    });
                    // Submit after a brief delay so TUI composers (Claude Code, Codex, agy)
                    // finish ingesting bracketed paste before receiving Enter (`\r`) or Alt+M (`\x1bm`).
                    let b = self.backend.clone();
                    let submit_text = submit_bytes.to_string();
                    std::thread::spawn(move || {
                        std::thread::sleep(std::time::Duration::from_millis(150));
                        b.send(HostCommand::WriteBlock {
                            host_id,
                            session_id,
                            block_id,
                            text: submit_text,
                        });
                    });
                }
                return Ok(String::new());
            }
            MobileCommand::AgentChatInterrupt {
                host_id,
                session_id,
                block_id,
            } => {
                self.backend.send(HostCommand::WriteBlock {
                    host_id,
                    session_id,
                    block_id,
                    text: "\x03".to_string(),
                });
                return Ok(String::new());
            }
            MobileCommand::AgentChatQuickInput {
                host_id,
                session_id,
                block_id,
                sequence,
            } => {
                let raw = match sequence.as_str() {
                    "enter" => "\r",
                    "esc" => "\x1b",
                    "yes" => "y\r",
                    "no" => "n\r",
                    "up" => "\x1b[A",
                    "down" => "\x1b[B",
                    "right" => "\x1b[C",
                    "left" => "\x1b[D",
                    "tab" => "\t",
                    "shift_tab" => "\x1b[Z",
                    "space" => " ",
                    "backspace" => "\x7f",
                    "ctrl_c" => "\x03",
                    "alt_m" => "\x1bm",
                    other => other,
                };
                self.backend.send(HostCommand::WriteBlock {
                    host_id,
                    session_id,
                    block_id,
                    text: raw.to_string(),
                });
                return Ok(String::new());
            }
            MobileCommand::AgentChatFetchThumb {
                host_id,
                block_id,
                raw_path,
                max_dim,
            } => {
                let cwd = self
                    .backend
                    .snapshots()
                    .into_iter()
                    .find(|h| h.config.id == host_id)
                    .and_then(|h| h.blocks.get(&block_id).and_then(|b| b.pwd.clone()));
                let rx = self.backend.fetch_image_preview(
                    host_id,
                    ImagePreviewSource::from_raw(raw_path, cwd),
                    None,
                    false,
                );
                let (bytes, resolved_path) = self
                    .backend
                    .rt
                    .block_on(async { rx.recv().await })
                    .map_err(|_| anyhow!("Thumbnail loader cancelled"))??;
                let (thumb_bytes, width, height) =
                    encode_thumbnail_jpeg(&bytes, max_dim.unwrap_or(280))?;
                let b64 = base64::engine::general_purpose::STANDARD.encode(&thumb_bytes);
                let val = serde_json::json!({
                    "base64": b64,
                    "resolved_path": resolved_path,
                    "width": width,
                    "height": height,
                });
                return Ok(val.to_string());
            }
            MobileCommand::StartServerInstall { host_id } => {
                let task_id = self.backend.start_ssh_server_install(&host_id)?;
                return Ok(task_id.to_string());
            }
            MobileCommand::GetServerInstallStatus { task_id } => {
                let snap = self
                    .backend
                    .server_install_task(task_id)
                    .ok_or_else(|| anyhow!("Install task not found"))?;
                return Ok(serde_json::to_string(&snap)?);
            }
            MobileCommand::CancelServerInstall { task_id } => {
                self.backend.cancel_ssh_server_install(task_id);
                return Ok("ok".to_string());
            }
        }
        Ok(String::new())
    }

    pub fn ensure_terminal(&self, host_id: &str, session_id: &str, block_id: &str) {
        log::info!("ensure_terminal host={host_id} session={session_id} block={block_id}");
        let _ = self.backend.ensure_terminal(host_id, session_id, block_id);
    }

    pub fn drop_terminal(&self, host_id: &str, block_id: &str) {
        self.backend.drop_terminal(host_id, block_id);
    }

    pub fn read_frame_if_dirty(
        &self,
        host_id: &str,
        block_id: &str,
        last_gen: u64,
    ) -> Option<Vec<u8>> {
        let state = self.backend.terminal_state(host_id, block_id)?;
        let cur_gen = state.frame_gen();
        if last_gen != 0 && cur_gen == last_gen {
            return None;
        }
        let frame = state.snapshot_frame();
        let status = state.status();
        Some(pack_frame(&frame, cur_gen, &status))
    }

    pub fn get_kitty_image(
        &self,
        host_id: &str,
        block_id: &str,
        image_id: u32,
        generation: u64,
    ) -> Option<Vec<u8>> {
        let state = self.backend.terminal_state(host_id, block_id)?;
        let frame = state.snapshot_frame();
        if let Some(img) = frame.kitty_images.get(&(image_id, generation)) {
            return Some(pack_kitty_rgba(img.width, img.height, &img.bgra));
        }
        state
            .copy_kitty_bgra(image_id)
            .map(|(w, h, bgra)| pack_kitty_rgba(w, h, &bgra))
    }

    pub fn send_text(&self, host_id: &str, session_id: &str, block_id: &str, text: String) {
        if text.is_empty() {
            return;
        }
        if let Some(state) = self.backend.terminal_state(host_id, block_id) {
            state.scroll_bottom();
        }
        self.backend.send(HostCommand::WriteBlock {
            host_id: host_id.to_string(),
            session_id: session_id.to_string(),
            block_id: block_id.to_string(),
            text,
        });
    }

    /// Encode a named key + modifier bitmask (`1=Shift, 2=Ctrl, 4=Alt, 8=Super`) via `libghostty-vt`
    /// and write the resulting VT/Kitty escape sequence to the remote terminal.
    pub fn send_key(
        &self,
        host_id: &str,
        session_id: &str,
        block_id: &str,
        key_name: &str,
        mods: u16,
        utf8: &str,
    ) -> Result<()> {
        let state = self
            .backend
            .terminal_state(host_id, block_id)
            .ok_or_else(|| anyhow!("terminal not attached"))?;
        state.scroll_bottom();

        let ghostty_key = ghostty_key_from_name(key_name);
        let unshifted = utf8.chars().next().map(|c| c as u32).unwrap_or(0);
        let bytes = state
            .encode_key(ghostty_key, mods, 0, utf8, unshifted)
            .or_else(|| {
                if !utf8.is_empty() {
                    Some(utf8.as_bytes().to_vec())
                } else {
                    None
                }
            });
        if let Some(b) = bytes {
            if let Ok(text) = String::from_utf8(b) {
                self.backend.send(HostCommand::WriteBlock {
                    host_id: host_id.to_string(),
                    session_id: session_id.to_string(),
                    block_id: block_id.to_string(),
                    text,
                });
            }
        }
        Ok(())
    }

    pub fn send_paste(&self, host_id: &str, session_id: &str, block_id: &str, text: &str) {
        let bracketed = self
            .backend
            .terminal_state(host_id, block_id)
            .map(|s| {
                s.scroll_bottom();
                s.bracketed_paste()
            })
            .unwrap_or(false);
        let encoded = encode_bracketed_paste(text, bracketed);
        if let Ok(payload) = String::from_utf8(encoded) {
            self.backend.send(HostCommand::WriteBlock {
                host_id: host_id.to_string(),
                session_id: session_id.to_string(),
                block_id: block_id.to_string(),
                text: payload,
            });
        }
    }

    pub fn attach_file_bytes(
        &self,
        host_id: &str,
        session_id: &str,
        block_id: &str,
        name: String,
        bytes: Vec<u8>,
    ) {
        if bytes.is_empty() || host_id.is_empty() || session_id.is_empty() || block_id.is_empty() {
            return;
        }
        self.backend.send(HostCommand::AttachFiles {
            host_id: host_id.to_string(),
            session_id: session_id.to_string(),
            block_id: block_id.to_string(),
            items: vec![FileAttachment::Bytes { name, bytes }],
        });
    }

    pub fn attach_file_bytes_sync(
        &self,
        host_id: &str,
        session_id: &str,
        block_id: &str,
        name: String,
        bytes: Vec<u8>,
    ) -> Result<(), String> {
        if bytes.is_empty() || host_id.is_empty() || session_id.is_empty() || block_id.is_empty() {
            return Ok(());
        }
        self.backend.attach_files_blocking(
            host_id.to_string(),
            session_id.to_string(),
            block_id.to_string(),
            vec![FileAttachment::Bytes { name, bytes }],
        )
    }

    pub fn resize_terminal(
        &self,
        host_id: &str,
        session_id: &str,
        block_id: &str,
        cols: u16,
        rows: u16,
        cell_w: u32,
        cell_h: u32,
        take_over: bool,
    ) {
        let cols = cols.max(20);
        let rows = rows.max(5);
        if take_over {
            self.backend.send(HostCommand::TakeOverBlock {
                host_id: host_id.to_string(),
                session_id: session_id.to_string(),
                block_id: block_id.to_string(),
                cols,
                rows,
                cell_w,
                cell_h,
            });
        } else {
            self.backend.send(HostCommand::ResizeBlock {
                host_id: host_id.to_string(),
                session_id: session_id.to_string(),
                block_id: block_id.to_string(),
                cols,
                rows,
                cell_w,
                cell_h,
            });
        }
    }

    pub fn scroll_terminal(
        &self,
        host_id: &str,
        session_id: &str,
        block_id: &str,
        col: u16,
        row: u16,
        delta_lines: i32,
    ) {
        if delta_lines == 0 {
            return;
        }
        if let Some(state) = self.backend.terminal_state(host_id, block_id) {
            if state.mouse_tracking() {
                // Match desktop Retty (`terminal_view.rs::handle_scroll`): encode genuine mouse
                // wheel events (button 4 = wheel up, button 5 = wheel down) directly via
                // libghostty-vt at the touched cell coordinate so TUIs (tChat, Claude Code,
                // OpenCode, Codex, tmux, vim, htop) receive native SGR/X10/pixel wheel sequences
                // instead of Rex server-synthesized arrow keys.
                let frame = state.snapshot_frame();
                let cw = frame.cell_width_px.max(8);
                let ch = frame.cell_height_px.max(12);
                let sw = frame.cols.max(1) as u32 * cw;
                let sh = frame.rows.max(1) as u32 * ch;
                let clamped_col = col.min(frame.cols.saturating_sub(1));
                let clamped_row = row.min(frame.rows.saturating_sub(1));
                let x_px = (clamped_col as f32 + 0.5) * cw as f32;
                let y_px = (clamped_row as f32 + 0.5) * ch as f32;
                let btn = if delta_lines < 0 { 4 } else { 5 };
                let count = delta_lines.unsigned_abs().min(8);
                for _ in 0..count {
                    if let Some(bytes) =
                        state.encode_mouse(0, btn, 0, false, x_px, y_px, sw, sh, cw, ch)
                    {
                        if !bytes.is_empty() {
                            self.backend.send(HostCommand::WriteBlock {
                                host_id: host_id.to_string(),
                                session_id: session_id.to_string(),
                                block_id: block_id.to_string(),
                                text: String::from_utf8_lossy(&bytes).into_owned(),
                            });
                        }
                    }
                }
            } else if state.is_alt_screen() {
                let step = if delta_lines < 0 { -1 } else { 1 };
                let count = delta_lines.unsigned_abs().min(8);
                for _ in 0..count {
                    self.backend.send(HostCommand::WheelBlock {
                        host_id: host_id.to_string(),
                        session_id: session_id.to_string(),
                        block_id: block_id.to_string(),
                        x: col,
                        y: row,
                        delta_y: step,
                    });
                }
            } else {
                state.scroll_delta(delta_lines);
            }
        }
    }

    pub fn scroll_bottom(&self, host_id: &str, block_id: &str) {
        if let Some(state) = self.backend.terminal_state(host_id, block_id) {
            state.scroll_bottom();
        }
    }

    pub fn selection_begin(&self, host_id: &str, block_id: &str, col: u16, row: u16, granularity: u8) {
        if let Some(state) = self.backend.terminal_state(host_id, block_id) {
            state.selection_begin(col, row, granularity);
        }
    }

    pub fn selection_update(&self, host_id: &str, block_id: &str, col: u16, row: u16) {
        if let Some(state) = self.backend.terminal_state(host_id, block_id) {
            state.selection_update(col, row);
        }
    }

    pub fn selection_clear(&self, host_id: &str, block_id: &str) {
        if let Some(state) = self.backend.terminal_state(host_id, block_id) {
            state.selection_clear();
        }
    }

    pub fn selection_text(&self, host_id: &str, block_id: &str) -> Option<String> {
        self.backend
            .terminal_state(host_id, block_id)
            .and_then(|s| s.selection_text())
    }

    pub fn search_set(&self, host_id: &str, block_id: &str, query: &str) {
        if let Some(state) = self.backend.terminal_state(host_id, block_id) {
            state.search_set(query);
        }
    }

    pub fn search_step(&self, host_id: &str, block_id: &str, next: bool) {
        if let Some(state) = self.backend.terminal_state(host_id, block_id) {
            state.search_step(next);
        }
    }

    pub fn detect_link_at(
        &self,
        host_id: &str,
        block_id: &str,
        col: u16,
        row: u16,
    ) -> Option<(u16, u16, String, DetectedLinkKind)> {
        let state = self.backend.terminal_state(host_id, block_id)?;
        if let Some((sc, ec, uri)) = state.hyperlink_at(col, row) {
            let (kind, target) = classify_uri(&uri);
            return Some((sc, ec, target, kind));
        }
        let frame = state.snapshot_frame();
        detect_link_in_frame_row(&frame, row, col)
    }

    pub fn hyperlink_at(&self, host_id: &str, block_id: &str, col: u16, row: u16) -> Option<String> {
        self.detect_link_at(host_id, block_id, col, row)
            .and_then(|(_, _, target, kind)| match kind {
                DetectedLinkKind::Url | DetectedLinkKind::ImageUrl => Some(target),
                DetectedLinkKind::ImagePath => None,
            })
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum DetectedLinkKind {
    Url,
    ImageUrl,
    ImagePath,
}

impl DetectedLinkKind {
    fn as_str(self) -> &'static str {
        match self {
            DetectedLinkKind::Url => "url",
            DetectedLinkKind::ImageUrl => "image_url",
            DetectedLinkKind::ImagePath => "image_path",
        }
    }
}

fn classify_uri(uri: &str) -> (DetectedLinkKind, String) {
    if let Some(url) = extract_http_url(uri) {
        if is_image_extension(&url) {
            return (DetectedLinkKind::ImageUrl, url);
        }
        return (DetectedLinkKind::Url, url);
    }
    if uri.starts_with("file://") && is_image_extension(uri) {
        let path = decode_file_url_to_path(uri).unwrap_or_else(|| uri.to_string());
        (DetectedLinkKind::ImagePath, path)
    } else {
        (DetectedLinkKind::Url, uri.to_string())
    }
}

/// Detect a plain-text URL or local/remote image path covering `target_col` on `row` of `frame`,
/// accurately mapping character byte offsets back to cell columns even when wide CJK/emoji cells precede it.
fn detect_link_in_frame_row(
    frame: &RenderedFrame,
    row: u16,
    target_col: u16,
) -> Option<(u16, u16, String, DetectedLinkKind)> {
    let mut text = String::with_capacity(frame.cols as usize);
    let mut byte_to_col: Vec<u16> = Vec::with_capacity(frame.cols as usize);
    let mut col = 0u16;
    while col < frame.cols {
        let Some(c) = frame.cell(col, row) else { break };
        if (c.flags & RETTY_FLAG_SPACER_TAIL) != 0 {
            col += 1;
            continue;
        }
        let s = frame.cell_str(c);
        if s.is_empty() {
            text.push(' ');
            byte_to_col.push(col);
        } else {
            text.push_str(s);
            for _ in 0..s.len() {
                byte_to_col.push(col);
            }
        }
        col += if (c.flags & RETTY_FLAG_WIDE) != 0 { 2 } else { 1 };
    }
    if let Some((sc, ec, url)) = detect_url_at_col_with_map(&text, &byte_to_col, target_col) {
        let (kind, target) = classify_uri(&url);
        return Some((sc, ec, target, kind));
    }
    if let Some((sc, ec, path)) = detect_image_path_at_col_with_map(&text, &byte_to_col, target_col)
    {
        return Some((sc, ec, path, DetectedLinkKind::ImagePath));
    }
    None
}

fn detect_image_path_at_col_with_map(
    text: &str,
    byte_to_col: &[u16],
    target_col: u16,
) -> Option<(u16, u16, String)> {
    // 1. Check quoted spans ("..." or '...') first so paths containing spaces work seamlessly.
    let bytes = text.as_bytes();
    let mut i = 0usize;
    while i < bytes.len() {
        let q = bytes[i];
        if q == b'"' || q == b'\'' {
            if let Some(rel_end) = text[i + 1..].find(q as char) {
                let inner_start = i + 1;
                let inner_end = inner_start + rel_end;
                if inner_end > inner_start {
                    let cand = text[inner_start..inner_end].trim();
                    if is_image_extension(cand) && !cand.contains("://") {
                        let sc = *byte_to_col.get(inner_start)?;
                        let ec = *byte_to_col.get(inner_end.saturating_sub(1))?;
                        if target_col >= sc && target_col <= ec {
                            return Some((sc, ec, cand.to_string()));
                        }
                    }
                }
                i = inner_end + 1;
                continue;
            }
        }
        i += 1;
    }

    // 2. Scan whitespace-delimited tokens and strip surrounding wrappers / trailing punctuation.
    let mut pos = 0usize;
    while pos < bytes.len() {
        while pos < bytes.len() && text[pos..].chars().next().unwrap().is_whitespace() {
            pos += text[pos..].chars().next().unwrap().len_utf8();
        }
        let tok_start = pos;
        while pos < bytes.len() && !text[pos..].chars().next().unwrap().is_whitespace() {
            pos += text[pos..].chars().next().unwrap().len_utf8();
        }
        let tok_end = pos;
        if tok_end <= tok_start {
            continue;
        }
        let mut s = tok_start;
        let mut e = tok_end;
        while s < e {
            let ch = text[s..e].chars().next().unwrap();
            if matches!(ch, '(' | '[' | '{' | '<' | '"' | '\'' | '`') {
                s += ch.len_utf8();
            } else {
                break;
            }
        }
        while e > s {
            let ch = text[s..e].chars().next_back().unwrap();
            if matches!(
                ch,
                ')' | ']' | '}' | '>' | '"' | '\'' | '`' | '.' | ',' | ';' | ':' | '!' | '?'
            ) {
                e -= ch.len_utf8();
            } else {
                break;
            }
        }
        if e <= s {
            continue;
        }
        let mut cand = &text[s..e];
        // Handle `path=/tmp/foo.png` or `file:/tmp/foo.png` prefix cleanly
        if let Some(eq_idx) = cand.find('=') {
            let rhs = &cand[eq_idx + 1..];
            if is_image_extension(rhs) && !rhs.contains("://") {
                s += eq_idx + 1;
                cand = rhs;
            }
        }
        if is_image_extension(cand) && !cand.contains("://") {
            let sc = *byte_to_col.get(s)?;
            let ec = *byte_to_col.get(e.saturating_sub(1))?;
            if target_col >= sc && target_col <= ec {
                return Some((sc, ec, cand.to_string()));
            }
        }
    }
    None
}

fn detect_url_at_col_with_map(
    text: &str,
    byte_to_col: &[u16],
    target_col: u16,
) -> Option<(u16, u16, String)> {
    const SCHEMES: &[&str] = &["https://", "http://", "file://", "mailto:"];
    let bytes = text.as_bytes();
    let mut search_from = 0usize;
    while search_from < text.len() {
        let mut best: Option<(usize, &str)> = None;
        for &scheme in SCHEMES {
            if let Some(rel) = text[search_from..].find(scheme) {
                let pos = search_from + rel;
                if best.is_none_or(|(b, _)| pos < b) {
                    best = Some((pos, scheme));
                }
            }
        }
        let Some((start, scheme)) = best else { break };
        // Scan until whitespace or hard delimiter
        let mut end = start + scheme.len();
        while end < bytes.len() {
            let ch = text[end..].chars().next().unwrap();
            if ch.is_whitespace()
                || matches!(ch, '<' | '>' | '"' | '\'' | '`' | '\u{0000}'..='\u{001f}')
            {
                break;
            }
            end += ch.len_utf8();
        }
        // Trim trailing sentence punctuation while preserving balanced parentheses/brackets
        while end > start + scheme.len() {
            let last = text[start..end].chars().next_back().unwrap();
            let trim = match last {
                '.' | ',' | ';' | ':' | '!' | '?' => true,
                ')' => {
                    let s = &text[start..end];
                    s.matches(')').count() > s.matches('(').count()
                }
                ']' => {
                    let s = &text[start..end];
                    s.matches(']').count() > s.matches('[').count()
                }
                '}' => {
                    let s = &text[start..end];
                    s.matches('}').count() > s.matches('{').count()
                }
                _ => false,
            };
            if trim {
                end -= last.len_utf8();
            } else {
                break;
            }
        }
        if end > start + scheme.len() {
            let candidate = &text[start..end];
            let valid_scheme = if scheme == "http://" || scheme == "https://" {
                is_http_url(candidate)
            } else {
                true
            };
            if valid_scheme {
                let sc = *byte_to_col.get(start)?;
                let ec = *byte_to_col.get(end.saturating_sub(1))?;
                if target_col >= sc && target_col <= ec {
                    return Some((sc, ec, candidate.to_string()));
                }
            }
        }
        search_from = end.max(start + 1);
    }
    None
}
