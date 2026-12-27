import CryptoKit
import Foundation
@preconcurrency import WebKit

// The caller copies each UTF-8 JSON event during the callback. Keep context alive
// until ready, absent, unavailable or failed. All callbacks arrive on the main queue.
public typealias AuthorityLegacyShowboxCallback = @convention(c) (
    UnsafeMutableRawPointer?, UnsafePointer<UInt8>?, Int
) -> Void

private final class LegacyCallback: @unchecked Sendable {
    private let context: UnsafeMutableRawPointer?
    private let callback: AuthorityLegacyShowboxCallback
    @MainActor private var closed = false

    init(context: UnsafeMutableRawPointer?, callback: @escaping AuthorityLegacyShowboxCallback) {
        self.context = context
        self.callback = callback
    }

    @MainActor
    func send(_ event: [String: Any], side: LegacySide?) {
        guard !closed else { return }
        var envelope = event
        envelope["schema"] = 1
        envelope["side"] = side?.rawValue as Any? ?? NSNull()
        let bytes: Data
        if let encoded = try? JSONSerialization.data(withJSONObject: envelope) {
            bytes = encoded
            let kind = event["kind"] as? String
            closed = kind != "begin" && kind != "campaign" && kind != "media"
        } else {
            closed = true
            bytes = Data(#"{"schema":1,"kind":"failed","code":"response_encoding"}"#.utf8)
        }
        bytes.withUnsafeBytes { callback(context, $0.bindMemory(to: UInt8.self).baseAddress, bytes.count) }
    }
}

private enum LegacySide: String {
    case links, rechts

    init?(_ raw: Int32) {
        switch raw {
        case 0: self = .links
        case 1: self = .rechts
        default: return nil
        }
    }

    var url: URL { URL(string: "http://localhost:49169/agent-authority-showbox/" + rawValue)! }
    var preferenceKey: String { "showbox." + rawValue + ".enabled" }
}

private enum LegacyReadError: String, Error {
    case invalid_side, already_reading, webkit_timeout, legacy_read, source_changed, unsupported_store
    case invalid_state, invalid_campaign, invalid_media
}

// Do not look up the old preferences or open default WebKit storage from a
// staged bundle, a standalone executable, or a copy outside Applications.
func authorityLegacyShowboxOwnsStore(bundleID: String?, bundleURL: URL, userHome: URL) -> Bool {
    guard bundleID == "de.agentauthority.observer" else { return false }
    let candidates = [
        userHome.appendingPathComponent("Applications/Agent Authority.app"),
        URL(fileURLWithPath: "/Applications/Agent Authority.app")
    ]
    return candidates.contains { $0.standardizedFileURL.path == bundleURL.standardizedFileURL.path }
}

@MainActor
private var readsInProgress = Set<LegacySide>()

@_cdecl("authority_legacy_showbox_read")
public func authorityLegacyShowboxRead(
    _ sideCode: Int32,
    _ context: UnsafeMutableRawPointer?,
    _ complete: @escaping AuthorityLegacyShowboxCallback
) {
    let output = LegacyCallback(context: context, callback: complete)
    Task { @MainActor in
        let side = LegacySide(sideCode)
        guard let side else {
            output.send(["kind": "failed", "code": LegacyReadError.invalid_side.rawValue], side: nil)
            return
        }
        let bundle = Bundle.main
        guard authorityLegacyShowboxOwnsStore(
            bundleID: bundle.bundleIdentifier, bundleURL: bundle.bundleURL,
            userHome: FileManager.default.homeDirectoryForCurrentUser
        ) else {
            output.send(["kind": "unavailable"], side: side)
            return
        }
        guard readsInProgress.insert(side).inserted else {
            output.send(["kind": "failed", "code": LegacyReadError.already_reading.rawValue], side: side)
            return
        }
        defer { readsInProgress.remove(side) }
        let enabled = UserDefaults.standard.object(forKey: side.preferenceKey) as? Bool ?? true
        do {
            try await LegacyPage(side: side).read(enabled: enabled, output: output)
        } catch {
            let code = (error as? LegacyReadError ?? .legacy_read).rawValue
            output.send(["kind": "failed", "code": code], side: side)
        }
    }
}

private typealias JSON = [String: Any]

private struct LegacyInventory: Decodable {
    let found: Bool
    let hasActive: Bool
    let hasPrevious: Bool
    let importCount: Int
    let selection: String?
}

private enum LegacyRole: String { case active, previous, imported }

private struct LegacyPointer: Decodable {
    let app, seite, kampagne, version, paket, sha256: String
    let veroeffentlichung: Int?
}

private struct LegacyProject: Decodable {
    struct Medium: Decodable {
        let sha256: String
        let bytes: Int
    }
    struct Layer: Decodable {
        let typ: String
        let medium, text, skalierung: String?
        let start_ms, dauer_ms, einblendung_ms, ausblendung_ms: Int?

        private enum CodingKeys: String, CodingKey {
            case typ, medium, text, skalierung, start_ms, dauer_ms, einblendung_ms, ausblendung_ms
        }

        init(from decoder: any Decoder) throws {
            let fields = try decoder.container(keyedBy: CodingKeys.self)
            func optional<Value: Decodable>(_ type: Value.Type, _ key: CodingKeys) throws -> Value? {
                fields.contains(key) ? try fields.decode(type, forKey: key) : nil
            }
            typ = try fields.decode(String.self, forKey: .typ)
            if typ == "text" {
                guard !fields.contains(.medium) else { throw LegacyReadError.invalid_campaign }
                medium = nil
                text = try fields.decode(String.self, forKey: .text)
            } else {
                medium = try fields.decode(String.self, forKey: .medium)
                text = nil
            }
            skalierung = try optional(String.self, .skalierung)
            start_ms = try optional(Int.self, .start_ms)
            dauer_ms = try optional(Int.self, .dauer_ms)
            einblendung_ms = try optional(Int.self, .einblendung_ms)
            ausblendung_ms = try optional(Int.self, .ausblendung_ms)
        }
    }
    let app, seite, kampagne, version: String
    let format, dauer_ms: Int
    let wiederholen: Bool?
    let medien: [String: Medium]
    let ebenen: [Layer?]
}

private let chunkBytes = 256 * 1024
private let maximumFileBytes = 20 * 1024 * 1024
private let maximumCampaignBytes = 40 * 1024 * 1024

private func matches(_ text: String, _ pattern: String) -> Bool {
    text == text.trimmingCharacters(in: .whitespacesAndNewlines) &&
        !text.contains("..") && text.range(of: pattern, options: .regularExpression) != nil
}

private func validID(_ text: String) -> Bool {
    matches(text, #"^[A-Za-z0-9][A-Za-z0-9_-]{0,63}$"#)
}

private func decode<T: Decodable>(_ type: T.Type, _ json: Any?) throws -> T {
    guard let record = json as? JSON else { throw LegacyReadError.invalid_state }
    let serialized = try JSONSerialization.data(withJSONObject: record)
    guard serialized.count <= 96 * 1024 else { throw LegacyReadError.invalid_state }
    return try JSONDecoder().decode(type, from: serialized)
}

private func validateCampaign(_ record: JSON, role: LegacyRole, side: LegacySide) throws
    -> (LegacyPointer, LegacyProject) {
    let pointer = try decode(LegacyPointer.self, record["pointer"])
    let project = try decode(LegacyProject.self, record["project"])
    let validPublication = pointer.veroeffentlichung.map { (1...9_007_199_254_740_991).contains($0) } ??
        (role == .imported)
    guard pointer.app == "agent-authority", pointer.seite == side.rawValue,
          validID(pointer.kampagne), matches(pointer.version, #"^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$"#),
          validPublication,
          pointer.paket == "pakete/\(pointer.kampagne)/\(pointer.version)/",
          matches(pointer.sha256, #"^[a-f0-9]{64}$"#),
          pointer.app == project.app, pointer.seite == project.seite,
          pointer.kampagne == project.kampagne, pointer.version == project.version,
          (role != .imported || record["importKey"] as? String == pointer.kampagne),
          (project.wiederholen != nil || (record["project"] as? JSON)?["wiederholen"] == nil),
          project.format == 1, (1...600_000).contains(project.dauer_ms),
          project.ebenen.count == 3, project.ebenen.contains(where: { $0 != nil })
    else { throw LegacyReadError.invalid_campaign }

    var used = Set<String>()
    for layer in project.ebenen.compactMap({ $0 }) {
        let start = layer.start_ms ?? 0
        guard (0..<project.dauer_ms).contains(start) else { throw LegacyReadError.invalid_campaign }
        let length = layer.dauer_ms ?? (project.dauer_ms - start)
        let fadeIn = layer.einblendung_ms ?? 0
        let fadeOut = layer.ausblendung_ms ?? 0
        guard (1...(project.dauer_ms - start)).contains(length), (0...length).contains(fadeIn),
              (0...(length - fadeIn)).contains(fadeOut),
              layer.skalierung == nil || layer.skalierung == "contain"
        else { throw LegacyReadError.invalid_campaign }
        switch layer.typ {
        case "text":
            guard layer.medium == nil, let text = layer.text,
                  !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  text.unicodeScalars.count <= 500
            else { throw LegacyReadError.invalid_campaign }
        case "bild", "video":
            guard let path = layer.medium, project.medien[path] != nil,
                  path.hasSuffix(layer.typ == "bild" ? ".png" : ".mp4")
            else { throw LegacyReadError.invalid_campaign }
            used.insert(path)
        default:
            throw LegacyReadError.invalid_campaign
        }
    }
    guard used == Set(project.medien.keys),
          record["paths"] as? [String] == used.sorted()
    else { throw LegacyReadError.invalid_campaign }
    var total = 0
    for (path, medium) in project.medien {
        guard matches(path, #"^medien/[A-Za-z0-9][A-Za-z0-9._-]{0,62}\.(png|mp4)$"#),
              matches(medium.sha256, #"^[a-f0-9]{64}$"#), (1...maximumFileBytes).contains(medium.bytes)
        else { throw LegacyReadError.invalid_media }
        total += medium.bytes
    }
    guard total <= maximumCampaignBytes else { throw LegacyReadError.invalid_media }
    return (pointer, project)
}

private func validMediaSignature(_ data: Data, path: String) -> Bool {
    let header = Array(data.prefix(24))
    if path.hasSuffix(".mp4") {
        return header.count >= 8 && Array(header[4..<8]) == [102, 116, 121, 112]
    }
    guard header.count == 24,
          Array(header.prefix(16)) == [137, 80, 78, 71, 13, 10, 26, 10, 0, 0, 0, 13, 73, 72, 68, 82]
    else { return false }
    func dimension(_ start: Int) -> Int {
        header[start..<(start + 4)].reduce(0) { ($0 << 8) | Int($1) }
    }
    return (1...4096).contains(dimension(16)) && (1...4096).contains(dimension(20))
}

private func validateMedia(_ bytes: Data, path: String, declared: LegacyProject.Medium) throws {
    let digest = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
    guard bytes.count == declared.bytes, digest == declared.sha256, validMediaSignature(bytes, path: path)
    else { throw LegacyReadError.invalid_media }
}

@MainActor
private final class LegacyPage: NSObject, WKNavigationDelegate {
    private let side: LegacySide
    private var navigation: CheckedContinuation<Void, Error>?
    private var initialNavigationPending = true
    private lazy var view: WKWebView = {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default()
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = false
        let web = WKWebView(frame: .zero, configuration: configuration)
        web.navigationDelegate = self
        return web
    }()

    init(side: LegacySide) { self.side = side }

    func read(enabled: Bool, output: LegacyCallback) async throws {
        defer { view.stopLoading(); view.navigationDelegate = nil }
        try await load()
        let inventory = try decode(LegacyInventory.self, await call(
            "return await legacyShowbox.inventory(side)", ["side": side.rawValue]
        ))
        guard inventory.found else {
            output.send(["kind": "absent", "enabled": enabled], side: side)
            return
        }
        if let selection = inventory.selection, !validID(selection) { throw LegacyReadError.invalid_state }
        output.send(["kind": "begin", "enabled": enabled,
                     "selection": inventory.selection as Any? ?? NSNull()], side: side)
        if inventory.hasActive { try await campaign(.active, index: 0, output: output) }
        if inventory.hasPrevious { try await campaign(.previous, index: 0, output: output) }
        guard inventory.importCount >= 0 else { throw LegacyReadError.invalid_state }
        for index in 0..<inventory.importCount {
            try await campaign(.imported, index: index, output: output)
        }
        output.send(["kind": "ready"], side: side)
    }

    private func campaign(_ role: LegacyRole, index: Int, output: LegacyCallback) async throws {
        let keys: JSON = ["role": role.rawValue, "index": index]
        guard let current = try await call("return legacyShowbox.campaign(role, index)", keys) as? JSON
        else { throw LegacyReadError.invalid_campaign }
        let (pointer, project) = try validateCampaign(current, role: role, side: side)
        // The original manifest byte stream is absent in this cache. Transfer its
        // existing checksum as provenance; validate the parsed schema separately.
        output.send(["kind": "campaign", "role": role.rawValue, "id": pointer.kampagne,
                     "pointer": current["pointer"]!, "project": current["project"]!], side: side)
        for path in project.medien.keys.sorted() {
            let medium = project.medien[path]!
            var bytes = Data()
            bytes.reserveCapacity(medium.bytes)
            while bytes.count < medium.bytes {
                let length = min(chunkBytes, medium.bytes - bytes.count)
                var args = keys
                args["path"] = path
                args["offset"] = bytes.count
                args["length"] = length
                args["expected"] = medium.bytes
                guard let code = try await call(
                    "return await legacyShowbox.media(role, index, path, offset, length, expected)", args
                ) as? String, code.utf8.count <= ((length + 2) / 3) * 4,
                    let part = Data(base64Encoded: code), part.count == length
                else { throw LegacyReadError.invalid_media }
                bytes.append(part)
            }
            try validateMedia(bytes, path: path, declared: medium)
            for offset in stride(from: 0, to: bytes.count, by: chunkBytes) {
                let end = min(offset + chunkBytes, bytes.count)
                output.send(["kind": "media", "role": role.rawValue, "id": pointer.kampagne,
                             "path": path, "offset": offset, "bytes": bytes[offset..<end].base64EncodedString()],
                            side: side)
            }
        }
    }

    private func load() async throws {
        try await withCheckedThrowingContinuation { waiting in
            navigation = waiting
            // No embedded scripts, URLs or subresources. The bridge script is
            // evaluated below only after the fixed virtual page completes.
            view.loadHTMLString("""
                <!doctype html><meta charset="utf-8">
                <meta http-equiv="Content-Security-Policy" content="default-src 'none'; script-src 'none'; connect-src 'none'; frame-src 'none'; base-uri 'none'; form-action 'none'">
                """, baseURL: side.url)
            DispatchQueue.main.asyncAfter(deadline: .now() + 8) { [weak self] in
                self?.finish(.failure(LegacyReadError.webkit_timeout))
            }
        }
        guard view.url == side.url else { throw LegacyReadError.source_changed }
        let loaded = try await call(Self.script)
        guard loaded as? Bool == true else { throw LegacyReadError.unsupported_store }
    }

    private func call(_ script: String, _ args: JSON = [:]) async throws -> Any? {
        guard view.url == side.url else { throw LegacyReadError.source_changed }
        return try await withCheckedThrowingContinuation { (reply: CheckedContinuation<Any?, Error>) in
            var finished = false
            let timer = DispatchWorkItem {
                guard !finished else { return }
                finished = true
                reply.resume(throwing: LegacyReadError.webkit_timeout)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 8, execute: timer)
            view.callAsyncJavaScript(script, arguments: args, in: nil, in: .page) { result in
                guard !finished else { return }
                finished = true
                timer.cancel()
                reply.resume(with: result.map(Optional.some))
            }
        }
    }

    private func finish(_ result: Result<Void, Error>) {
        let waiting = navigation
        navigation = nil
        waiting?.resume(with: result)
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        let url = navigationAction.request.url
        let allowed = initialNavigationPending && navigationAction.targetFrame?.isMainFrame == true &&
            navigationAction.navigationType == .other && (url == side.url || url?.absoluteString == "about:blank")
        if allowed { initialNavigationPending = false }
        decisionHandler(allowed ? .allow : .cancel)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { finish(.success(())) }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: any Error) {
        finish(.failure(error))
    }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: any Error) {
        finish(.failure(error))
    }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        finish(.failure(LegacyReadError.legacy_read))
    }

    private static let script = #"""
    const database = "Showbox-v1";
    let state, imports;
    function openExisting() {
        return indexedDB.databases().then(databases => {
            const existing = databases.find(candidate => candidate.name === database);
            if (!existing) return null;
            if (existing.version !== 1) throw new Error("Unsupported legacy store version");
            return new Promise((resolve, reject) => {
                let blocked = false;
                const request = indexedDB.open(database);
                request.onupgradeneeded = () => {
                    // A concurrent deletion after databases() must not create it again.
                    request.transaction.abort();
                };
                request.onsuccess = () => {
                    if (blocked) request.result.close();
                    else resolve(request.result);
                };
                request.onerror = () => reject(new Error("Legacy store is unavailable"));
                request.onblocked = () => {
                    blocked = true;
                    reject(new Error("Legacy store is blocked"));
                };
            });
        });
    }
    function readChannel(db, side) {
        return new Promise((resolve, reject) => {
            const tx = db.transaction("channels", "readonly");
            const read = tx.objectStore("channels").get("agent-authority/" + side);
            tx.oncomplete = () => resolve(read.result);
            tx.onabort = () => reject(new Error("Legacy channel is unavailable"));
        });
    }
    function entry(role, index) {
        if (role === "active" || role === "previous") return state[role];
        if (role === "imported" && Number.isSafeInteger(index) && index >= 0 && index < imports.length) {
            return state.imported[imports[index]];
        }
        throw new Error("Unknown legacy campaign");
    }
    globalThis.legacyShowbox = Object.freeze({
        async inventory(side) {
            if (!["links", "rechts"].includes(side) || location.origin !== "http://localhost:49169" ||
                location.pathname !== "/agent-authority-showbox/" + side) throw new Error("Unexpected legacy document");
            const db = await openExisting();
            if (db) {
                try {
                    if (db.version !== 1) throw new Error("Legacy store changed version");
                    state = await readChannel(db, side);
                } finally { db.close(); }
            }
            if (state !== undefined && (state === null || typeof state !== "object" || Array.isArray(state)))
                throw new Error("Invalid legacy channel record");
            if (state?.imported != null && (typeof state.imported !== "object" || Array.isArray(state.imported)))
                throw new Error("Invalid legacy imports");
            imports = Object.keys(state?.imported ?? {});
            const hasActive = state?.active != null;
            const hasPrevious = state?.previous != null;
            return { found: hasActive || hasPrevious || imports.length > 0, hasActive, hasPrevious,
                     importCount: imports.length, selection: state?.selection ?? null };
        },
        campaign(role, index) {
            const value = entry(role, index);
            return { pointer: value.pointer, project: value.project,
                     paths: Object.keys(value.files).sort(), importKey: imports[index] ?? null };
        },
        async media(role, index, path, offset, length, expected) {
            const files = entry(role, index).files;
            if (!Object.hasOwn(files, path) || !Number.isSafeInteger(offset) || !Number.isSafeInteger(length) ||
                offset < 0 || length < 1 || length > 262144 || offset + length > expected) throw new Error("Invalid media range");
            const value = files[path];
            if (value instanceof Blob ? value.size !== expected :
                !(value instanceof ArrayBuffer) || value.byteLength !== expected) throw new Error("Invalid cached media");
            const slice = value.slice(offset, offset + length);
            const bytes = new Uint8Array(slice instanceof Blob ? await slice.arrayBuffer() : slice);
            let text = "";
            for (const byte of bytes) text += String.fromCharCode(byte);
            return btoa(text);
        },
    });
    return typeof indexedDB.databases === "function";
    """#
}
