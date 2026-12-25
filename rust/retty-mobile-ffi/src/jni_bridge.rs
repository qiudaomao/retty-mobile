//! Android JNI entry points for `com.retty.mobile.nativebridge.RettyNativeBridge`.

#![cfg(target_os = "android")]

use crate::engine::MobileEngine;
use jni::objects::{GlobalRef, JByteArray, JClass, JObject, JString, JValue};
use jni::sys::{jboolean, jint, jlong, jstring, JNI_TRUE};
use jni::{JNIEnv, JavaVM};
use std::sync::OnceLock;

static JVM_CALLBACK: OnceLock<(JavaVM, GlobalRef)> = OnceLock::new();

fn jstr(env: &mut JNIEnv, s: JString) -> String {
    env.get_string(&s)
        .map(|js| js.into())
        .unwrap_or_default()
}

fn opt_jstr(env: &mut JNIEnv, s: JString) -> Option<String> {
    if s.is_null() {
        return None;
    }
    env.get_string(&s).ok().map(String::from)
}

fn spawn_android_observers(engine: std::sync::Arc<MobileEngine>) {
    let ui_rx = engine.backend.ui_notify_rx.clone();
    engine.backend.rt.spawn(async move {
        while ui_rx.recv().await.is_ok() {
            // Drain coalesced notifications
            while ui_rx.try_recv().is_ok() {}
            if let Some((vm, cls_ref)) = JVM_CALLBACK.get() {
                if let Ok(mut env) = vm.attach_current_thread() {
                    let cls: &JClass = cls_ref.as_obj().into();
                    let _ = env.call_static_method(cls, "onWorkspaceChanged", "()V", &[]);
                    let _ = env.exception_clear();
                }
            }
        }
    });

    let dirty_rx = engine.backend.term_dirty_rx.clone();
    engine.backend.rt.spawn(async move {
        while let Ok((host_id, block_id)) = dirty_rx.recv().await {
            if let Some((vm, cls_ref)) = JVM_CALLBACK.get() {
                if let Ok(mut env) = vm.attach_current_thread() {
                    let cls: &JClass = cls_ref.as_obj().into();
                    if let (Ok(jh), Ok(jb)) = (env.new_string(&host_id), env.new_string(&block_id))
                    {
                        let _ = env.call_static_method(
                            cls,
                            "onTerminalDirty",
                            "(Ljava/lang/String;Ljava/lang/String;)V",
                            &[JValue::Object(&jh), JValue::Object(&jb)],
                        );
                        let _ = env.exception_clear();
                    }
                }
            }
        }
    });
}

#[no_mangle]
pub extern "system" fn Java_com_retty_mobile_nativebridge_RettyNativeBridge_nativeSetDeviceLabel(
    mut env: JNIEnv,
    _this: JObject,
    label: JString,
) {
    let s = jstr(&mut env, label);
    if !s.is_empty() {
        retty_core::rex::control::set_local_machine_label(s);
    }
}

#[no_mangle]
pub extern "system" fn Java_com_retty_mobile_nativebridge_RettyNativeBridge_nativeInit(
    mut env: JNIEnv,
    _this: JObject,
    data_dir: JString,
    system_dark: jboolean,
) {
    android_logger::init_once(
        android_logger::Config::default()
            .with_max_level(log::LevelFilter::Info)
            .with_tag("RettyCore"),
    );
    std::panic::set_hook(Box::new(|info| {
        log::error!("RUST PANIC: {info}");
    }));

    let dir = jstr(&mut env, data_dir);
    let dark = system_dark == JNI_TRUE;

    let already_init = MobileEngine::get().is_some();
    if let (Ok(vm), Ok(bridge_cls)) = (
        env.get_java_vm(),
        env.find_class("com/retty/mobile/nativebridge/RettyNativeBridge"),
    ) {
        if let Ok(global_cls) = env.new_global_ref(bridge_cls) {
            let _ = JVM_CALLBACK.set((vm, global_cls));
        }
    }

    let engine = MobileEngine::init(&dir, dark);
    if !already_init {
        spawn_android_observers(engine);
    }
}

#[no_mangle]
pub extern "system" fn Java_com_retty_mobile_nativebridge_RettyNativeBridge_nativeGetWorkspaceJson(
    env: JNIEnv,
    _class: JClass,
) -> jstring {
    let json = MobileEngine::get()
        .map(|e| e.workspace_json())
        .unwrap_or_else(|| "{}".to_string());
    env.new_string(json)
        .map(|s| s.into_raw())
        .unwrap_or(std::ptr::null_mut())
}

#[no_mangle]
pub extern "system" fn Java_com_retty_mobile_nativebridge_RettyNativeBridge_nativeDispatch(
    mut env: JNIEnv,
    _class: JClass,
    cmd_json: JString,
) -> jstring {
    let raw = jstr(&mut env, cmd_json);
    let result = match MobileEngine::get() {
        Some(e) => match e.dispatch_json(&raw) {
            Ok(val) => serde_json::json!({ "ok": true, "value": val }).to_string(),
            Err(err) => serde_json::json!({ "ok": false, "error": format!("{err:#}") }).to_string(),
        },
        None => serde_json::json!({ "ok": false, "error": "engine not initialized" }).to_string(),
    };
    env.new_string(result)
        .map(|s| s.into_raw())
        .unwrap_or(std::ptr::null_mut())
}

#[no_mangle]
pub extern "system" fn Java_com_retty_mobile_nativebridge_RettyNativeBridge_nativeSetHostPrivateKey(
    mut env: JNIEnv,
    _class: JClass,
    host_id: JString,
    private_key_pem: JString,
    passphrase: JString,
) {
    let hid = jstr(&mut env, host_id);
    let pem = opt_jstr(&mut env, private_key_pem);
    let pass = opt_jstr(&mut env, passphrase);
    if let Some(e) = MobileEngine::get() {
        e.set_host_private_key(&hid, pem, pass);
    }
}

#[no_mangle]
pub extern "system" fn Java_com_retty_mobile_nativebridge_RettyNativeBridge_nativeEnsureTerminal(
    mut env: JNIEnv,
    _class: JClass,
    host_id: JString,
    session_id: JString,
    block_id: JString,
) {
    let h = jstr(&mut env, host_id);
    let s = jstr(&mut env, session_id);
    let b = jstr(&mut env, block_id);
    if let Some(e) = MobileEngine::get() {
        e.ensure_terminal(&h, &s, &b);
    }
}

#[no_mangle]
pub extern "system" fn Java_com_retty_mobile_nativebridge_RettyNativeBridge_nativeDropTerminal(
    mut env: JNIEnv,
    _class: JClass,
    host_id: JString,
    block_id: JString,
) {
    let h = jstr(&mut env, host_id);
    let b = jstr(&mut env, block_id);
    if let Some(e) = MobileEngine::get() {
        e.drop_terminal(&h, &b);
    }
}

#[no_mangle]
pub extern "system" fn Java_com_retty_mobile_nativebridge_RettyNativeBridge_nativeReadTerminalFrame<'a>(
    mut env: JNIEnv<'a>,
    _class: JClass<'a>,
    host_id: JString<'a>,
    block_id: JString<'a>,
    last_gen: jlong,
) -> JByteArray<'a> {
    let h = jstr(&mut env, host_id);
    let b = jstr(&mut env, block_id);
    let Some(engine) = MobileEngine::get() else {
        return JByteArray::default();
    };
    let Some(bytes) = engine.read_frame_if_dirty(&h, &b, last_gen.max(0) as u64) else {
        return JByteArray::default();
    };
    env.byte_array_from_slice(&bytes)
        .unwrap_or_default()
}

#[no_mangle]
pub extern "system" fn Java_com_retty_mobile_nativebridge_RettyNativeBridge_nativeGetKittyImage<'a>(
    mut env: JNIEnv<'a>,
    _class: JClass<'a>,
    host_id: JString<'a>,
    block_id: JString<'a>,
    image_id: jint,
    generation: jlong,
) -> JByteArray<'a> {
    let h = jstr(&mut env, host_id);
    let b = jstr(&mut env, block_id);
    let Some(engine) = MobileEngine::get() else {
        return JByteArray::default();
    };
    let Some(bytes) = engine.get_kitty_image(&h, &b, image_id as u32, generation as u64) else {
        return JByteArray::default();
    };
    env.byte_array_from_slice(&bytes).unwrap_or_default()
}

#[no_mangle]
pub extern "system" fn Java_com_retty_mobile_nativebridge_RettyNativeBridge_nativeSendText(
    mut env: JNIEnv,
    _class: JClass,
    host_id: JString,
    session_id: JString,
    block_id: JString,
    text: JString,
) {
    let h = jstr(&mut env, host_id);
    let s = jstr(&mut env, session_id);
    let b = jstr(&mut env, block_id);
    let t = jstr(&mut env, text);
    if let Some(e) = MobileEngine::get() {
        e.send_text(&h, &s, &b, t);
    }
}

#[no_mangle]
pub extern "system" fn Java_com_retty_mobile_nativebridge_RettyNativeBridge_nativeSendKey(
    mut env: JNIEnv,
    _class: JClass,
    host_id: JString,
    session_id: JString,
    block_id: JString,
    key_name: JString,
    mods: jint,
    utf8: JString,
) {
    let h = jstr(&mut env, host_id);
    let s = jstr(&mut env, session_id);
    let b = jstr(&mut env, block_id);
    let k = jstr(&mut env, key_name);
    let u = jstr(&mut env, utf8);
    if let Some(e) = MobileEngine::get() {
        let _ = e.send_key(&h, &s, &b, &k, mods as u16, &u);
    }
}

#[no_mangle]
pub extern "system" fn Java_com_retty_mobile_nativebridge_RettyNativeBridge_nativeSendPaste(
    mut env: JNIEnv,
    _class: JClass,
    host_id: JString,
    session_id: JString,
    block_id: JString,
    text: JString,
) {
    let h = jstr(&mut env, host_id);
    let s = jstr(&mut env, session_id);
    let b = jstr(&mut env, block_id);
    let t = jstr(&mut env, text);
    if let Some(e) = MobileEngine::get() {
        e.send_paste(&h, &s, &b, &t);
    }
}

#[no_mangle]
pub extern "system" fn Java_com_retty_mobile_nativebridge_RettyNativeBridge_nativeAttachFile(
    mut env: JNIEnv,
    _class: JClass,
    host_id: JString,
    session_id: JString,
    block_id: JString,
    name: JString,
    data: JByteArray,
) {
    let h = jstr(&mut env, host_id);
    let s = jstr(&mut env, session_id);
    let b = jstr(&mut env, block_id);
    let n = jstr(&mut env, name);
    let Ok(bytes) = env.convert_byte_array(data) else {
        return;
    };
    if let Some(e) = MobileEngine::get() {
        e.attach_file_bytes(&h, &s, &b, n, bytes);
    }
}

#[no_mangle]
pub extern "system" fn Java_com_retty_mobile_nativebridge_RettyNativeBridge_nativeAttachFileSync(
    mut env: JNIEnv,
    _class: JClass,
    host_id: JString,
    session_id: JString,
    block_id: JString,
    name: JString,
    data: JByteArray,
) -> jstring {
    let h = jstr(&mut env, host_id);
    let s = jstr(&mut env, session_id);
    let b = jstr(&mut env, block_id);
    let n = jstr(&mut env, name);
    let bytes = match env.convert_byte_array(data) {
        Ok(v) => v,
        Err(e) => {
            return env
                .new_string(format!("Failed to read attachment bytes: {e}"))
                .map(|s| s.into_raw())
                .unwrap_or(std::ptr::null_mut());
        }
    };
    let msg = match MobileEngine::get() {
        Some(e) => match e.attach_file_bytes_sync(&h, &s, &b, n, bytes) {
            Ok(()) => String::new(),
            Err(err) => err,
        },
        None => "Retty engine not initialized".to_string(),
    };
    env.new_string(msg)
        .map(|s| s.into_raw())
        .unwrap_or(std::ptr::null_mut())
}

#[no_mangle]
pub extern "system" fn Java_com_retty_mobile_nativebridge_RettyNativeBridge_nativeResizeTerminal(
    mut env: JNIEnv,
    _class: JClass,
    host_id: JString,
    session_id: JString,
    block_id: JString,
    cols: jint,
    rows: jint,
    cell_w: jint,
    cell_h: jint,
    take_over: jboolean,
) {
    let h = jstr(&mut env, host_id);
    let s = jstr(&mut env, session_id);
    let b = jstr(&mut env, block_id);
    if let Some(e) = MobileEngine::get() {
        e.resize_terminal(
            &h,
            &s,
            &b,
            cols.clamp(20, 500) as u16,
            rows.clamp(5, 300) as u16,
            cell_w.max(4) as u32,
            cell_h.max(8) as u32,
            take_over == JNI_TRUE,
        );
    }
}

#[no_mangle]
pub extern "system" fn Java_com_retty_mobile_nativebridge_RettyNativeBridge_nativeScrollTerminal(
    mut env: JNIEnv,
    _class: JClass,
    host_id: JString,
    session_id: JString,
    block_id: JString,
    col: jint,
    row: jint,
    delta_lines: jint,
) {
    let h = jstr(&mut env, host_id);
    let s = jstr(&mut env, session_id);
    let b = jstr(&mut env, block_id);
    if let Some(e) = MobileEngine::get() {
        e.scroll_terminal(&h, &s, &b, col.max(0) as u16, row.max(0) as u16, delta_lines);
    }
}

#[no_mangle]
pub extern "system" fn Java_com_retty_mobile_nativebridge_RettyNativeBridge_nativeScrollBottom(
    mut env: JNIEnv,
    _class: JClass,
    host_id: JString,
    block_id: JString,
) {
    let h = jstr(&mut env, host_id);
    let b = jstr(&mut env, block_id);
    if let Some(e) = MobileEngine::get() {
        e.scroll_bottom(&h, &b);
    }
}

#[no_mangle]
pub extern "system" fn Java_com_retty_mobile_nativebridge_RettyNativeBridge_nativeSelectionBegin(
    mut env: JNIEnv,
    _class: JClass,
    host_id: JString,
    block_id: JString,
    col: jint,
    row: jint,
    granularity: jint,
) {
    let h = jstr(&mut env, host_id);
    let b = jstr(&mut env, block_id);
    if let Some(e) = MobileEngine::get() {
        e.selection_begin(&h, &b, col.max(0) as u16, row.max(0) as u16, granularity.clamp(0, 2) as u8);
    }
}

#[no_mangle]
pub extern "system" fn Java_com_retty_mobile_nativebridge_RettyNativeBridge_nativeSelectionUpdate(
    mut env: JNIEnv,
    _class: JClass,
    host_id: JString,
    block_id: JString,
    col: jint,
    row: jint,
) {
    let h = jstr(&mut env, host_id);
    let b = jstr(&mut env, block_id);
    if let Some(e) = MobileEngine::get() {
        e.selection_update(&h, &b, col.max(0) as u16, row.max(0) as u16);
    }
}

#[no_mangle]
pub extern "system" fn Java_com_retty_mobile_nativebridge_RettyNativeBridge_nativeSelectionClear(
    mut env: JNIEnv,
    _class: JClass,
    host_id: JString,
    block_id: JString,
) {
    let h = jstr(&mut env, host_id);
    let b = jstr(&mut env, block_id);
    if let Some(e) = MobileEngine::get() {
        e.selection_clear(&h, &b);
    }
}

#[no_mangle]
pub extern "system" fn Java_com_retty_mobile_nativebridge_RettyNativeBridge_nativeSelectionText(
    mut env: JNIEnv,
    _class: JClass,
    host_id: JString,
    block_id: JString,
) -> jstring {
    let h = jstr(&mut env, host_id);
    let b = jstr(&mut env, block_id);
    let Some(text) = MobileEngine::get().and_then(|e| e.selection_text(&h, &b)) else {
        return std::ptr::null_mut();
    };
    env.new_string(text)
        .map(|s| s.into_raw())
        .unwrap_or(std::ptr::null_mut())
}

#[no_mangle]
pub extern "system" fn Java_com_retty_mobile_nativebridge_RettyNativeBridge_nativeSearchSet(
    mut env: JNIEnv,
    _class: JClass,
    host_id: JString,
    block_id: JString,
    query: JString,
) {
    let h = jstr(&mut env, host_id);
    let b = jstr(&mut env, block_id);
    let q = jstr(&mut env, query);
    if let Some(e) = MobileEngine::get() {
        e.search_set(&h, &b, &q);
    }
}

#[no_mangle]
pub extern "system" fn Java_com_retty_mobile_nativebridge_RettyNativeBridge_nativeSearchStep(
    mut env: JNIEnv,
    _class: JClass,
    host_id: JString,
    block_id: JString,
    next: jboolean,
) {
    let h = jstr(&mut env, host_id);
    let b = jstr(&mut env, block_id);
    if let Some(e) = MobileEngine::get() {
        e.search_step(&h, &b, next == JNI_TRUE);
    }
}

#[no_mangle]
pub extern "system" fn Java_com_retty_mobile_nativebridge_RettyNativeBridge_nativeHyperlinkAt(
    mut env: JNIEnv,
    _class: JClass,
    host_id: JString,
    block_id: JString,
    col: jint,
    row: jint,
) -> jstring {
    let h = jstr(&mut env, host_id);
    let b = jstr(&mut env, block_id);
    let Some(url) = MobileEngine::get()
        .and_then(|e| e.hyperlink_at(&h, &b, col.max(0) as u16, row.max(0) as u16))
    else {
        return std::ptr::null_mut();
    };
    env.new_string(url)
        .map(|s| s.into_raw())
        .unwrap_or(std::ptr::null_mut())
}
