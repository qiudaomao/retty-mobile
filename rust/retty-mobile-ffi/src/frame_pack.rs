//! Zero-per-cell-overhead binary serializer for `RenderedFrame` + Kitty Graphics images.
//! Both Android (`ByteBuffer`) and iOS (`UnsafeRawBufferPointer`) decode this flat layout in <0.1ms.

use retty_core::rex::data::StreamStatus;
use retty_core::vt::RenderedFrame;

pub const FRAME_MAGIC: u32 = 0x5254_5631; // "RTV1"

pub fn stream_status_code(status: &StreamStatus) -> u8 {
    match status {
        StreamStatus::Connecting => 0,
        StreamStatus::Live => 1,
        StreamStatus::Reconnecting(_) => 2,
        StreamStatus::Ended | StreamStatus::Failed(_) => 3,
    }
}

/// Pack a `RenderedFrame` into a contiguous little-endian binary buffer.
pub fn pack_frame(frame: &RenderedFrame, frame_gen: u64, status: &StreamStatus) -> Vec<u8> {
    let cell_bytes = frame.cells.len() * 16;
    let match_bytes = frame.search_matches.len() * 10;
    let image_bytes = frame.images.len() * 60;
    let total_cap = 76 + cell_bytes + frame.utf8.len() + match_bytes + image_bytes;
    let mut out = Vec::with_capacity(total_cap);

    // Header (76 bytes)
    out.extend_from_slice(&FRAME_MAGIC.to_le_bytes());
    out.extend_from_slice(&frame_gen.to_le_bytes());
    out.extend_from_slice(&frame.cols.to_le_bytes());
    out.extend_from_slice(&frame.rows.to_le_bytes());
    out.extend_from_slice(&frame.cursor_x.to_le_bytes());
    out.extend_from_slice(&frame.cursor_y.to_le_bytes());

    let mut flags_byte: u8 = 0;
    if frame.viewport_active {
        flags_byte |= 1 << 0;
    }
    if frame.is_alt_screen {
        flags_byte |= 1 << 1;
    }
    if frame.mouse_tracking {
        flags_byte |= 1 << 2;
    }
    if frame.selection.is_some() {
        flags_byte |= 1 << 3;
    }
    out.push(stream_status_code(status));
    out.push(if frame.cursor_visible { 1 } else { 0 });
    out.push(frame.cursor_style);
    out.push(flags_byte);

    out.extend_from_slice(&frame.scrollback_rows.to_le_bytes());
    out.extend_from_slice(&frame.viewport_offset.to_le_bytes());
    out.extend_from_slice(&frame.default_fg.to_le_bytes());
    out.extend_from_slice(&frame.default_bg.to_le_bytes());
    out.extend_from_slice(&frame.cursor_rgb.to_le_bytes());

    let ((sc, sr), (ec, er)) = frame.selection.unwrap_or(((0, 0), (0, 0)));
    out.extend_from_slice(&sc.to_le_bytes());
    out.extend_from_slice(&sr.to_le_bytes());
    out.extend_from_slice(&ec.to_le_bytes());
    out.extend_from_slice(&er.to_le_bytes());

    out.extend_from_slice(&frame.search_total.to_le_bytes());
    let sel_idx: i32 = frame.search_selected.map(|v| v as i32).unwrap_or(-1);
    out.extend_from_slice(&sel_idx.to_le_bytes());

    out.extend_from_slice(&(frame.cells.len() as u32).to_le_bytes());
    out.extend_from_slice(&(frame.utf8.len() as u32).to_le_bytes());
    out.extend_from_slice(&(frame.search_matches.len() as u32).to_le_bytes());
    out.extend_from_slice(&(frame.images.len() as u32).to_le_bytes());

    // Cells (16 bytes each)
    for c in &frame.cells {
        out.extend_from_slice(&c.utf8_offset.to_le_bytes());
        out.extend_from_slice(&c.utf8_len.to_le_bytes());
        out.extend_from_slice(&c.flags.to_le_bytes());
        out.extend_from_slice(&c.fg_rgb.to_le_bytes());
        out.extend_from_slice(&c.bg_rgb.to_le_bytes());
    }

    // UTF-8 pool
    out.extend_from_slice(&frame.utf8);

    // Search matches (10 bytes each)
    for m in &frame.search_matches {
        out.extend_from_slice(&m.start_col.to_le_bytes());
        out.extend_from_slice(&m.start_row.to_le_bytes());
        out.extend_from_slice(&m.end_col.to_le_bytes());
        out.extend_from_slice(&m.end_row.to_le_bytes());
        out.extend_from_slice(&(m.is_selected as u16).to_le_bytes());
    }

    // Kitty image placements (60 bytes each)
    for img in &frame.images {
        out.extend_from_slice(&img.image_id.to_le_bytes());
        out.extend_from_slice(&img.generation.to_le_bytes());
        out.extend_from_slice(&(img.layer as u32).to_le_bytes());
        out.extend_from_slice(&img.z.to_le_bytes());
        out.extend_from_slice(&img.viewport_col.to_le_bytes());
        out.extend_from_slice(&img.viewport_row.to_le_bytes());
        out.extend_from_slice(&img.cell_offset_x.to_le_bytes());
        out.extend_from_slice(&img.cell_offset_y.to_le_bytes());
        out.extend_from_slice(&img.pixel_width.to_le_bytes());
        out.extend_from_slice(&img.pixel_height.to_le_bytes());
        out.extend_from_slice(&img.src_x.to_le_bytes());
        out.extend_from_slice(&img.src_y.to_le_bytes());
        out.extend_from_slice(&img.src_w.to_le_bytes());
        out.extend_from_slice(&img.src_h.to_le_bytes());
    }

    out
}

/// Pack a Kitty Graphics image as `[width: u32, height: u32, rgba_pixels...]`.
/// Converts BGRA8 -> RGBA8 so Android `Bitmap.copyPixelsFromBuffer` works directly.
pub fn pack_kitty_rgba(width: u32, height: u32, bgra: &[u8]) -> Vec<u8> {
    let mut out = Vec::with_capacity(8 + bgra.len());
    out.extend_from_slice(&width.to_le_bytes());
    out.extend_from_slice(&height.to_le_bytes());
    for px in bgra.chunks_exact(4) {
        out.push(px[2]); // R
        out.push(px[1]); // G
        out.push(px[0]); // B
        out.push(px[3]); // A
    }
    out
}
