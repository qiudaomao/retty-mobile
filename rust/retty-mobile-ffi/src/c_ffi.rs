//! C ABI FFI entry points for iOS / iPadOS (`RettyCore.xcframework`).

#![cfg(not(target_os = "android"))]

use crate::engine::MobileEngine;
use std::ffi::{CStr, CString};
use std::os::raw::c_char;
use std::ptr;
use std::sync::OnceLock;

pub type WorkspaceChangedCb = extern "C" fn();
pub type TerminalDirtyCb = extern "C" fn(host_id: *const c_char, block_id: *const c_char);

#[repr(C)]
pub struct RettyBytes {
    pub ptr: *mut u8,
    pub len: usize,
    pub cap: usize,
}

impl RettyBytes {
    fn empty() -> Self {
        Self {
            ptr: ptr::null_mut(),
            len: 0,
            cap: 0,
        }
    }

    fn from_vec(mut v: Vec<u8>) -> Self {
        let ptr = v.as_mut_ptr();
        let len = v.len();
        let cap = v.capacity();
        std::mem::forget(v);
        Self { ptr, len, cap }
    }
}

struct Callbacks {
    on_workspace_changed: Option<WorkspaceChangedCb>,
    on_terminal_dirty: Option<TerminalDirtyCb>,
}

// Function pointers are Send + Sync
unsafe impl Send for Callbacks {}
unsafe impl Sync for Callbacks {}

static CALLBACKS: OnceLock<std::sync::Mutex<Callbacks>> = OnceLock::new();

fn callbacks_lock() -> &'static std::sync::Mutex<Callbacks> {
    CALLBACKS.get_or_init(|| {
        std::sync::Mutex::new(Callbacks {
            on_workspace_changed: None,
            on_terminal_dirty: None,
        })
    })
}

unsafe fn cstr_to_string(p: *const c_char) -> String {
    if p.is_null() {
        return String::new();
    }
    CStr::from_ptr(p).to_string_lossy().into_owned()
}

unsafe fn opt_cstr_to_string(p: *const c_char) -> Option<String> {
    if p.is_null() {
        return None;
    }
    Some(CStr::from_ptr(p).to_string_lossy().into_owned())
}

fn string_to_c(s: String) -> *mut c_char {
    CString::new(s)
        .map(|cs| cs.into_raw())
        .unwrap_or(ptr::null_mut())
}

fn spawn_c_observers(engine: std::sync::Arc<MobileEngine>) {
    let ui_rx = engine.backend.ui_notify_rx.clone();
    engine.backend.rt.spawn(async move {
        while ui_rx.recv().await.is_ok() {
            while ui_rx.try_recv().is_ok() {}
            let cb = callbacks_lock()
                .lock()
                .ok()
                .and_then(|g| g.on_workspace_changed);
            if let Some(f) = cb {
                f();
            }
        }
    });

    let dirty_rx = engine.backend.term_dirty_rx.clone();
    engine.backend.rt.spawn(async move {
        while let Ok((host_id, block_id)) = dirty_rx.recv().await {
            let cb = callbacks_lock()
                .lock()
                .ok()
                .and_then(|g| g.on_terminal_dirty);
            if let Some(f) = cb {
                if let (Ok(ch), Ok(cb_id)) = (CString::new(host_id), CString::new(block_id)) {
                    f(ch.as_ptr(), cb_id.as_ptr());
                }
            }
        }
    });
}

#[no_mangle]
pub unsafe extern "C" fn retty_set_callbacks(
    on_workspace_changed: Option<WorkspaceChangedCb>,
    on_terminal_dirty: Option<TerminalDirtyCb>,
) {
    if let Ok(mut g) = callbacks_lock().lock() {
        g.on_workspace_changed = on_workspace_changed;
        g.on_terminal_dirty = on_terminal_dirty;
    }
}

#[no_mangle]
pub unsafe extern "C" fn retty_set_device_label(label: *const c_char) {
    let s = cstr_to_string(label);
    if !s.is_empty() {
        retty_core::rex::control::set_local_machine_label(s);
    }
}

#[no_mangle]
pub unsafe extern "C" fn retty_init(data_dir: *const c_char, system_dark: bool) {
    std::panic::set_hook(Box::new(|info| {
        eprintln!("[RettyCore] RUST PANIC: {info}");
    }));
    let dir = cstr_to_string(data_dir);
    let already_init = MobileEngine::get().is_some();
    let engine = MobileEngine::init(&dir, system_dark);
    if !already_init {
        spawn_c_observers(engine);
    }
}

#[no_mangle]
pub unsafe extern "C" fn retty_free_string(ptr: *mut c_char) {
    if !ptr.is_null() {
        let _ = CString::from_raw(ptr);
    }
}

#[no_mangle]
pub unsafe extern "C" fn retty_free_bytes(bytes: RettyBytes) {
    if !bytes.ptr.is_null() && bytes.cap > 0 {
        let _ = Vec::from_raw_parts(bytes.ptr, bytes.len, bytes.cap);
    }
}

#[no_mangle]
pub unsafe extern "C" fn retty_get_workspace_json() -> *mut c_char {
    let json = MobileEngine::get()
        .map(|e| e.workspace_json())
        .unwrap_or_else(|| "{}".to_string());
    string_to_c(json)
}

#[no_mangle]
pub unsafe extern "C" fn retty_dispatch(cmd_json: *const c_char) -> *mut c_char {
    let raw = cstr_to_string(cmd_json);
    let result = match MobileEngine::get() {
        Some(e) => match e.dispatch_json(&raw) {
            Ok(val) => serde_json::json!({ "ok": true, "value": val }).to_string(),
            Err(err) => serde_json::json!({ "ok": false, "error": format!("{err:#}") }).to_string(),
        },
        None => serde_json::json!({ "ok": false, "error": "engine not initialized" }).to_string(),
    };
    string_to_c(result)
}

#[no_mangle]
pub unsafe extern "C" fn retty_set_host_private_key(
    host_id: *const c_char,
    private_key_pem: *const c_char,
    passphrase: *const c_char,
) {
    let hid = cstr_to_string(host_id);
    let pem = opt_cstr_to_string(private_key_pem);
    let pass = opt_cstr_to_string(passphrase);
    if let Some(e) = MobileEngine::get() {
        e.set_host_private_key(&hid, pem, pass);
    }
}

#[no_mangle]
pub unsafe extern "C" fn retty_ensure_terminal(
    host_id: *const c_char,
    session_id: *const c_char,
    block_id: *const c_char,
) {
    let h = cstr_to_string(host_id);
    let s = cstr_to_string(session_id);
    let b = cstr_to_string(block_id);
    if let Some(e) = MobileEngine::get() {
        e.ensure_terminal(&h, &s, &b);
    }
}

#[no_mangle]
pub unsafe extern "C" fn retty_drop_terminal(host_id: *const c_char, block_id: *const c_char) {
    let h = cstr_to_string(host_id);
    let b = cstr_to_string(block_id);
    if let Some(e) = MobileEngine::get() {
        e.drop_terminal(&h, &b);
    }
}

#[no_mangle]
pub unsafe extern "C" fn retty_read_terminal_frame(
    host_id: *const c_char,
    block_id: *const c_char,
    last_gen: u64,
) -> RettyBytes {
    let h = cstr_to_string(host_id);
    let b = cstr_to_string(block_id);
    let Some(engine) = MobileEngine::get() else {
        return RettyBytes::empty();
    };
    match engine.read_frame_if_dirty(&h, &b, last_gen) {
        Some(bytes) => RettyBytes::from_vec(bytes),
        None => RettyBytes::empty(),
    }
}

#[no_mangle]
pub unsafe extern "C" fn retty_get_kitty_image(
    host_id: *const c_char,
    block_id: *const c_char,
    image_id: u32,
    generation: u64,
) -> RettyBytes {
    let h = cstr_to_string(host_id);
    let b = cstr_to_string(block_id);
    let Some(engine) = MobileEngine::get() else {
        return RettyBytes::empty();
    };
    match engine.get_kitty_image(&h, &b, image_id, generation) {
        Some(bytes) => RettyBytes::from_vec(bytes),
        None => RettyBytes::empty(),
    }
}

#[no_mangle]
pub unsafe extern "C" fn retty_send_text(
    host_id: *const c_char,
    session_id: *const c_char,
    block_id: *const c_char,
    text: *const c_char,
) {
    let h = cstr_to_string(host_id);
    let s = cstr_to_string(session_id);
    let b = cstr_to_string(block_id);
    let t = cstr_to_string(text);
    if let Some(e) = MobileEngine::get() {
        e.send_text(&h, &s, &b, t);
    }
}

#[no_mangle]
pub unsafe extern "C" fn retty_send_key(
    host_id: *const c_char,
    session_id: *const c_char,
    block_id: *const c_char,
    key_name: *const c_char,
    mods: u16,
    utf8: *const c_char,
) {
    let h = cstr_to_string(host_id);
    let s = cstr_to_string(session_id);
    let b = cstr_to_string(block_id);
    let k = cstr_to_string(key_name);
    let u = cstr_to_string(utf8);
    if let Some(e) = MobileEngine::get() {
        let _ = e.send_key(&h, &s, &b, &k, mods, &u);
    }
}

#[no_mangle]
pub unsafe extern "C" fn retty_send_paste(
    host_id: *const c_char,
    session_id: *const c_char,
    block_id: *const c_char,
    text: *const c_char,
) {
    let h = cstr_to_string(host_id);
    let s = cstr_to_string(session_id);
    let b = cstr_to_string(block_id);
    let t = cstr_to_string(text);
    if let Some(e) = MobileEngine::get() {
        e.send_paste(&h, &s, &b, &t);
    }
}

#[no_mangle]
pub unsafe extern "C" fn retty_attach_file(
    host_id: *const c_char,
    session_id: *const c_char,
    block_id: *const c_char,
    name: *const c_char,
    bytes_ptr: *const u8,
    bytes_len: usize,
) {
    if bytes_ptr.is_null() || bytes_len == 0 {
        return;
    }
    let h = cstr_to_string(host_id);
    let s = cstr_to_string(session_id);
    let b = cstr_to_string(block_id);
    let n = cstr_to_string(name);
    let bytes = std::slice::from_raw_parts(bytes_ptr, bytes_len).to_vec();
    if let Some(e) = MobileEngine::get() {
        e.attach_file_bytes(&h, &s, &b, n, bytes);
    }
}

/// Upload an attachment and block until remote upload + terminal paste finish.
/// Returns NULL on success, or a heap-allocated UTF-8 error message (free with `retty_free_string`).
#[no_mangle]
pub unsafe extern "C" fn retty_attach_file_sync(
    host_id: *const c_char,
    session_id: *const c_char,
    block_id: *const c_char,
    name: *const c_char,
    bytes_ptr: *const u8,
    bytes_len: usize,
) -> *mut c_char {
    if bytes_ptr.is_null() || bytes_len == 0 {
        return std::ptr::null_mut();
    }
    let h = cstr_to_string(host_id);
    let s = cstr_to_string(session_id);
    let b = cstr_to_string(block_id);
    let n = cstr_to_string(name);
    let bytes = std::slice::from_raw_parts(bytes_ptr, bytes_len).to_vec();
    match MobileEngine::get() {
        Some(e) => match e.attach_file_bytes_sync(&h, &s, &b, n, bytes) {
            Ok(()) => std::ptr::null_mut(),
            Err(err) => string_to_c(err),
        },
        None => string_to_c("Retty engine not initialized".to_string()),
    }
}

#[no_mangle]
pub unsafe extern "C" fn retty_resize_terminal(
    host_id: *const c_char,
    session_id: *const c_char,
    block_id: *const c_char,
    cols: u16,
    rows: u16,
    cell_w: u32,
    cell_h: u32,
    take_over: bool,
) {
    let h = cstr_to_string(host_id);
    let s = cstr_to_string(session_id);
    let b = cstr_to_string(block_id);
    if let Some(e) = MobileEngine::get() {
        e.resize_terminal(
            &h,
            &s,
            &b,
            cols.clamp(20, 500),
            rows.clamp(5, 300),
            cell_w.max(4),
            cell_h.max(8),
            take_over,
        );
    }
}

#[no_mangle]
pub unsafe extern "C" fn retty_scroll_terminal(
    host_id: *const c_char,
    session_id: *const c_char,
    block_id: *const c_char,
    col: u16,
    row: u16,
    delta_lines: i32,
) {
    let h = cstr_to_string(host_id);
    let s = cstr_to_string(session_id);
    let b = cstr_to_string(block_id);
    if let Some(e) = MobileEngine::get() {
        e.scroll_terminal(&h, &s, &b, col, row, delta_lines);
    }
}

#[no_mangle]
pub unsafe extern "C" fn retty_scroll_bottom(host_id: *const c_char, block_id: *const c_char) {
    let h = cstr_to_string(host_id);
    let b = cstr_to_string(block_id);
    if let Some(e) = MobileEngine::get() {
        e.scroll_bottom(&h, &b);
    }
}

#[no_mangle]
pub unsafe extern "C" fn retty_selection_begin(
    host_id: *const c_char,
    block_id: *const c_char,
    col: u16,
    row: u16,
    granularity: u8,
) {
    let h = cstr_to_string(host_id);
    let b = cstr_to_string(block_id);
    if let Some(e) = MobileEngine::get() {
        e.selection_begin(&h, &b, col, row, granularity.min(2));
    }
}

#[no_mangle]
pub unsafe extern "C" fn retty_selection_update(
    host_id: *const c_char,
    block_id: *const c_char,
    col: u16,
    row: u16,
) {
    let h = cstr_to_string(host_id);
    let b = cstr_to_string(block_id);
    if let Some(e) = MobileEngine::get() {
        e.selection_update(&h, &b, col, row);
    }
}

#[no_mangle]
pub unsafe extern "C" fn retty_selection_clear(host_id: *const c_char, block_id: *const c_char) {
    let h = cstr_to_string(host_id);
    let b = cstr_to_string(block_id);
    if let Some(e) = MobileEngine::get() {
        e.selection_clear(&h, &b);
    }
}

#[no_mangle]
pub unsafe extern "C" fn retty_selection_text(
    host_id: *const c_char,
    block_id: *const c_char,
) -> *mut c_char {
    let h = cstr_to_string(host_id);
    let b = cstr_to_string(block_id);
    let Some(text) = MobileEngine::get().and_then(|e| e.selection_text(&h, &b)) else {
        return ptr::null_mut();
    };
    string_to_c(text)
}

#[no_mangle]
pub unsafe extern "C" fn retty_search_set(
    host_id: *const c_char,
    block_id: *const c_char,
    query: *const c_char,
) {
    let h = cstr_to_string(host_id);
    let b = cstr_to_string(block_id);
    let q = cstr_to_string(query);
    if let Some(e) = MobileEngine::get() {
        e.search_set(&h, &b, &q);
    }
}

#[no_mangle]
pub unsafe extern "C" fn retty_search_step(
    host_id: *const c_char,
    block_id: *const c_char,
    next: bool,
) {
    let h = cstr_to_string(host_id);
    let b = cstr_to_string(block_id);
    if let Some(e) = MobileEngine::get() {
        e.search_step(&h, &b, next);
    }
}

#[no_mangle]
pub unsafe extern "C" fn retty_hyperlink_at(
    host_id: *const c_char,
    block_id: *const c_char,
    col: u16,
    row: u16,
) -> *mut c_char {
    let h = cstr_to_string(host_id);
    let b = cstr_to_string(block_id);
    let Some(url) = MobileEngine::get().and_then(|e| e.hyperlink_at(&h, &b, col, row)) else {
        return ptr::null_mut();
    };
    string_to_c(url)
}
