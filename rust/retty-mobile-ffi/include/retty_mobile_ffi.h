#ifndef RETTY_MOBILE_FFI_H
#define RETTY_MOBILE_FFI_H

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef void (*RettyWorkspaceChangedCb)(void);
typedef void (*RettyTerminalDirtyCb)(const char *host_id, const char *block_id);

typedef struct RettyBytes {
    uint8_t *ptr;
    size_t len;
    size_t cap;
} RettyBytes;

void retty_set_callbacks(
    RettyWorkspaceChangedCb on_workspace_changed,
    RettyTerminalDirtyCb on_terminal_dirty
);

void retty_set_device_label(const char *label);
void retty_init(const char *data_dir, bool system_dark);
void retty_free_string(char *ptr);
void retty_free_bytes(RettyBytes bytes);

char *retty_get_workspace_json(void);
char *retty_dispatch(const char *cmd_json);
void retty_set_host_private_key(
    const char *host_id,
    const char *private_key_pem,
    const char *passphrase
);

void retty_ensure_terminal(const char *host_id, const char *session_id, const char *block_id);
void retty_drop_terminal(const char *host_id, const char *block_id);
RettyBytes retty_read_terminal_frame(const char *host_id, const char *block_id, uint64_t last_gen);
RettyBytes retty_get_kitty_image(
    const char *host_id,
    const char *block_id,
    uint32_t image_id,
    uint64_t generation
);

void retty_send_text(
    const char *host_id,
    const char *session_id,
    const char *block_id,
    const char *text
);
void retty_send_key(
    const char *host_id,
    const char *session_id,
    const char *block_id,
    const char *key_name,
    uint16_t mods,
    const char *utf8
);
void retty_send_paste(
    const char *host_id,
    const char *session_id,
    const char *block_id,
    const char *text
);
void retty_attach_file(
    const char *host_id,
    const char *session_id,
    const char *block_id,
    const char *name,
    const uint8_t *bytes_ptr,
    size_t bytes_len
);
char *retty_attach_file_sync(
    const char *host_id,
    const char *session_id,
    const char *block_id,
    const char *name,
    const uint8_t *bytes_ptr,
    size_t bytes_len
);
void retty_resize_terminal(
    const char *host_id,
    const char *session_id,
    const char *block_id,
    uint16_t cols,
    uint16_t rows,
    uint32_t cell_w,
    uint32_t cell_h,
    bool take_over
);
void retty_scroll_terminal(
    const char *host_id,
    const char *session_id,
    const char *block_id,
    uint16_t col,
    uint16_t row,
    int32_t delta_lines
);
void retty_scroll_bottom(const char *host_id, const char *block_id);

void retty_selection_begin(
    const char *host_id,
    const char *block_id,
    uint16_t col,
    uint16_t row,
    uint8_t granularity
);
void retty_selection_update(const char *host_id, const char *block_id, uint16_t col, uint16_t row);
void retty_selection_clear(const char *host_id, const char *block_id);
char *retty_selection_text(const char *host_id, const char *block_id);

void retty_search_set(const char *host_id, const char *block_id, const char *query);
void retty_search_step(const char *host_id, const char *block_id, bool next);
char *retty_hyperlink_at(const char *host_id, const char *block_id, uint16_t col, uint16_t row);

#ifdef __cplusplus
}
#endif

#endif /* RETTY_MOBILE_FFI_H */
