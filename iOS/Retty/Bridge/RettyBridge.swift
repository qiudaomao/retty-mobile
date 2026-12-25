import Combine
import Foundation
import RettyCore

struct TerminalDirtyEvent {
    let hostId: String
    let blockId: String
}

/// Singleton bridge wrapping `RettyCore` (`retty-core` + `libghostty-vt` + `russh`) C FFI.
final class RettyBridge {
    static let shared = RettyBridge()

    let workspaceChanged = PassthroughSubject<Void, Never>()
    let terminalDirty = PassthroughSubject<TerminalDirtyEvent, Never>()

    private var initialized = false

    private init() {}

    func setDeviceLabel(_ label: String) {
        let trimmed = label.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        trimmed.withCString { cLabel in
            retty_set_device_label(cLabel)
        }
    }

    func ownBlock(hostId: String, sessionId: String, blockId: String) {
        _ = dispatch([
            "type": "own_block",
            "host_id": hostId,
            "session_id": sessionId,
            "block_id": blockId,
        ])
    }

    func initialize(dataDir: String, systemDark: Bool) {
        guard !initialized else { return }
        initialized = true
        retty_set_callbacks(
            {
                RettyBridge.shared.workspaceChanged.send(())
            },
            { hostPtr, blockPtr in
                let hostId = hostPtr.map { String(cString: $0) } ?? ""
                let blockId = blockPtr.map { String(cString: $0) } ?? ""
                RettyBridge.shared.terminalDirty.send(
                    TerminalDirtyEvent(hostId: hostId, blockId: blockId)
                )
            }
        )
        dataDir.withCString { cDir in
            retty_init(cDir, systemDark)
        }
    }

    func getWorkspaceJson() -> String {
        guard let ptr = retty_get_workspace_json() else { return "{}" }
        defer { retty_free_string(ptr) }
        return String(cString: ptr)
    }

    @discardableResult
    func dispatch(_ payload: [String: Any]) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: payload),
              let json = String(data: data, encoding: .utf8)
        else {
            return "{\"ok\":false,\"error\":\"json encode failed\"}"
        }
        return json.withCString { cJson in
            guard let ptr = retty_dispatch(cJson) else { return "{}" }
            defer { retty_free_string(ptr) }
            return String(cString: ptr)
        }
    }

    func setHostPrivateKey(hostId: String, pem: String?, passphrase: String?) {
        hostId.withCString { cHost in
            if let pem {
                pem.withCString { cPem in
                    if let passphrase, !passphrase.isEmpty {
                        passphrase.withCString { cPass in
                            retty_set_host_private_key(cHost, cPem, cPass)
                        }
                    } else {
                        retty_set_host_private_key(cHost, cPem, nil)
                    }
                }
            } else {
                retty_set_host_private_key(cHost, nil, nil)
            }
        }
    }

    func ensureTerminal(hostId: String, sessionId: String, blockId: String) {
        hostId.withCString { cH in
            sessionId.withCString { cS in
                blockId.withCString { cB in
                    retty_ensure_terminal(cH, cS, cB)
                }
            }
        }
    }

    func dropTerminal(hostId: String, blockId: String) {
        hostId.withCString { cH in
            blockId.withCString { cB in
                retty_drop_terminal(cH, cB)
            }
        }
    }

    func readTerminalFrame(hostId: String, blockId: String, lastGen: UInt64) -> Data? {
        let bytes = hostId.withCString { cH in
            blockId.withCString { cB in
                retty_read_terminal_frame(cH, cB, lastGen)
            }
        }
        guard let ptr = bytes.ptr, bytes.len > 0 else { return nil }
        defer { retty_free_bytes(bytes) }
        return Data(bytes: ptr, count: bytes.len)
    }

    func getKittyImage(hostId: String, blockId: String, imageId: UInt32, generation: UInt64) -> Data? {
        let bytes = hostId.withCString { cH in
            blockId.withCString { cB in
                retty_get_kitty_image(cH, cB, imageId, generation)
            }
        }
        guard let ptr = bytes.ptr, bytes.len > 0 else { return nil }
        defer { retty_free_bytes(bytes) }
        return Data(bytes: ptr, count: bytes.len)
    }

    func sendText(hostId: String, sessionId: String, blockId: String, text: String) {
        hostId.withCString { cH in
            sessionId.withCString { cS in
                blockId.withCString { cB in
                    text.withCString { cT in
                        retty_send_text(cH, cS, cB, cT)
                    }
                }
            }
        }
    }

    func sendKey(hostId: String, sessionId: String, blockId: String, keyName: String, mods: UInt16, utf8: String = "") {
        hostId.withCString { cH in
            sessionId.withCString { cS in
                blockId.withCString { cB in
                    keyName.withCString { cK in
                        utf8.withCString { cU in
                            retty_send_key(cH, cS, cB, cK, mods, cU)
                        }
                    }
                }
            }
        }
    }

    func sendPaste(hostId: String, sessionId: String, blockId: String, text: String) {
        hostId.withCString { cH in
            sessionId.withCString { cS in
                blockId.withCString { cB in
                    text.withCString { cT in
                        retty_send_paste(cH, cS, cB, cT)
                    }
                }
            }
        }
    }

    func attachFile(hostId: String, sessionId: String, blockId: String, name: String, data: Data) {
        guard !data.isEmpty else { return }
        hostId.withCString { cH in
            sessionId.withCString { cS in
                blockId.withCString { cB in
                    name.withCString { cN in
                        data.withUnsafeBytes { rawBuf in
                            guard let base = rawBuf.bindMemory(to: UInt8.self).baseAddress else { return }
                            retty_attach_file(cH, cS, cB, cN, base, data.count)
                        }
                    }
                }
            }
        }
    }

    /// Upload an attachment and suspend until remote upload + terminal paste have completed.
    func attachFileAndWait(
        hostId: String,
        sessionId: String,
        blockId: String,
        name: String,
        data: Data
    ) async throws {
        guard !data.isEmpty else { return }
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            DispatchQueue.global(qos: .userInitiated).async {
                let errText: String? = hostId.withCString { cH in
                    sessionId.withCString { cS in
                        blockId.withCString { cB in
                            name.withCString { cN in
                                data.withUnsafeBytes { rawBuf in
                                    guard let base = rawBuf.bindMemory(to: UInt8.self).baseAddress else {
                                        return nil
                                    }
                                    guard let rawErr = retty_attach_file_sync(cH, cS, cB, cN, base, data.count) else {
                                        return nil
                                    }
                                    defer { retty_free_string(rawErr) }
                                    return String(cString: rawErr)
                                }
                            }
                        }
                    }
                }
                if let errText, !errText.isEmpty {
                    cont.resume(throwing: NSError(
                        domain: "RettyAttach",
                        code: 1,
                        userInfo: [NSLocalizedDescriptionKey: errText]
                    ))
                } else {
                    cont.resume(returning: ())
                }
            }
        }
    }

    func resizeTerminal(
        hostId: String,
        sessionId: String,
        blockId: String,
        cols: UInt16,
        rows: UInt16,
        cellW: UInt32,
        cellH: UInt32,
        takeOver: Bool
    ) {
        hostId.withCString { cH in
            sessionId.withCString { cS in
                blockId.withCString { cB in
                    retty_resize_terminal(cH, cS, cB, cols, rows, cellW, cellH, takeOver)
                }
            }
        }
    }

    func scrollTerminal(
        hostId: String,
        sessionId: String,
        blockId: String,
        col: UInt16,
        row: UInt16,
        deltaLines: Int32
    ) {
        hostId.withCString { cH in
            sessionId.withCString { cS in
                blockId.withCString { cB in
                    retty_scroll_terminal(cH, cS, cB, col, row, deltaLines)
                }
            }
        }
    }

    func scrollBottom(hostId: String, blockId: String) {
        hostId.withCString { cH in
            blockId.withCString { cB in
                retty_scroll_bottom(cH, cB)
            }
        }
    }

    func selectionBegin(hostId: String, blockId: String, col: UInt16, row: UInt16, granularity: UInt8) {
        hostId.withCString { cH in
            blockId.withCString { cB in
                retty_selection_begin(cH, cB, col, row, granularity)
            }
        }
    }

    func selectionUpdate(hostId: String, blockId: String, col: UInt16, row: UInt16) {
        hostId.withCString { cH in
            blockId.withCString { cB in
                retty_selection_update(cH, cB, col, row)
            }
        }
    }

    func selectionClear(hostId: String, blockId: String) {
        hostId.withCString { cH in
            blockId.withCString { cB in
                retty_selection_clear(cH, cB)
            }
        }
    }

    func selectionText(hostId: String, blockId: String) -> String? {
        let ptr = hostId.withCString { cH in
            blockId.withCString { cB in
                retty_selection_text(cH, cB)
            }
        }
        guard let ptr else { return nil }
        defer { retty_free_string(ptr) }
        return String(cString: ptr)
    }

    func searchSet(hostId: String, blockId: String, query: String) {
        hostId.withCString { cH in
            blockId.withCString { cB in
                query.withCString { cQ in
                    retty_search_set(cH, cB, cQ)
                }
            }
        }
    }

    func searchStep(hostId: String, blockId: String, next: Bool) {
        hostId.withCString { cH in
            blockId.withCString { cB in
                retty_search_step(cH, cB, next)
            }
        }
    }

    func hyperlinkAt(hostId: String, blockId: String, col: UInt16, row: UInt16) -> String? {
        let ptr = hostId.withCString { cH in
            blockId.withCString { cB in
                retty_hyperlink_at(cH, cB, col, row)
            }
        }
        guard let ptr else { return nil }
        defer { retty_free_string(ptr) }
        return String(cString: ptr)
    }

    func setHostMetricsEnabled(_ enabled: Bool) {
        _ = dispatch([
            "type": "set_host_metrics_enabled",
            "enabled": enabled,
        ])
    }

    func detectLinkAt(hostId: String, blockId: String, col: UInt16, row: UInt16) -> DetectedTerminalLink? {
        let resp = dispatch([
            "type": "detect_link_at",
            "host_id": hostId,
            "block_id": blockId,
            "col": Int(col),
            "row": Int(row),
        ])
        guard let outerData = resp.data(using: .utf8),
              let outer = try? JSONSerialization.jsonObject(with: outerData) as? [String: Any],
              (outer["ok"] as? Bool) == true,
              let valueStr = outer["value"] as? String,
              !valueStr.isEmpty,
              let innerData = valueStr.data(using: .utf8),
              let inner = try? JSONSerialization.jsonObject(with: innerData) as? [String: Any],
              let kindRaw = inner["kind"] as? String,
              let kind = DetectedLinkKind(rawValue: kindRaw),
              let target = inner["target"] as? String,
              !target.isEmpty
        else { return nil }
        let startCol = UInt16(inner["start_col"] as? Int ?? Int(col))
        let endCol = UInt16(inner["end_col"] as? Int ?? Int(col))
        return DetectedTerminalLink(kind: kind, target: target, startCol: startCol, endCol: endCol)
    }

    func fetchRemoteImage(hostId: String, blockId: String, rawPath: String) -> Result<RemoteImageResult, Error> {
        let resp = dispatch([
            "type": "fetch_remote_image",
            "host_id": hostId,
            "block_id": blockId,
            "raw_path": rawPath,
        ])
        guard let outerData = resp.data(using: .utf8),
              let outer = try? JSONSerialization.jsonObject(with: outerData) as? [String: Any]
        else {
            return .failure(NSError(domain: "RettyImagePreview", code: -1, userInfo: [
                NSLocalizedDescriptionKey: "Invalid response from core engine",
            ]))
        }
        guard (outer["ok"] as? Bool) == true,
              let valueStr = outer["value"] as? String,
              let innerData = valueStr.data(using: .utf8),
              let inner = try? JSONSerialization.jsonObject(with: innerData) as? [String: Any],
              let b64 = inner["base64"] as? String,
              let imgData = Data(base64Encoded: b64)
        else {
            let errMsg = (outer["error"] as? String) ?? "Failed to load remote image"
            return .failure(NSError(domain: "RettyImagePreview", code: -2, userInfo: [
                NSLocalizedDescriptionKey: errMsg,
            ]))
        }
        let resolvedPath = (inner["resolved_path"] as? String) ?? rawPath
        let filename = (inner["filename"] as? String) ?? ((resolvedPath as NSString).lastPathComponent)
        return .success(RemoteImageResult(data: imgData, resolvedPath: resolvedPath, filename: filename))
    }
}

enum DetectedLinkKind: String {
    case url = "url"
    case imageUrl = "image_url"
    case imagePath = "image_path"
}

struct DetectedTerminalLink {
    let kind: DetectedLinkKind
    let target: String
    let startCol: UInt16
    let endCol: UInt16
}

struct RemoteImageResult {
    let data: Data
    let resolvedPath: String
    let filename: String
}
