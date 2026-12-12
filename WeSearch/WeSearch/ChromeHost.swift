import Foundation

/// Chrome native messaging: each message is a 4-byte little-endian length, then that many bytes of JSON.
enum ChromeHost {
    static let name = "com.wesearch.prototype"
    /// Fixed by the "key" in extension/manifest.json.
    static let extensionID = "mabcaaalmokjngfonfmmgndlnjpljmph"

    static func run() {
        let input = FileHandle.standardInput
        let output = FileHandle.standardOutput
        while let header = read(input, count: 4) {
            let length = header.withUnsafeBytes { Int(UInt32(littleEndian: $0.loadUnaligned(as: UInt32.self))) }
            guard length > 0, length < 1 << 20, let body = read(input, count: length) else { return } // Chrome caps messages at 1 MB
            let message = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any]
            guard let reply = try? JSONSerialization.data(withJSONObject: SharedEngines.reply(to: message)) else { return }
            var size = UInt32(reply.count).littleEndian
            output.write(Data(bytes: &size, count: 4) + reply)
        }
    }

    /// nil at end of input (Chrome closed the pipe).
    private static func read(_ handle: FileHandle, count: Int) -> Data? {
        var data = Data()
        while data.count < count {
            let chunk = handle.readData(ofLength: count - data.count)
            if chunk.isEmpty { return nil }
            data += chunk
        }
        return data
    }

    /// Writes Chrome's host manifest pointing at this binary; runs at every app launch so a moved app keeps working.
    static func register() {
        guard let executable = Bundle.main.executablePath else { return }
        let manifest: [String: Any] = [
            "name": name,
            "description": "WeSearch engine list",
            "path": executable,
            "type": "stdio",
            "allowed_origins": ["chrome-extension://\(extensionID)/"],
        ]
        // Sandboxed, homeDirectoryForCurrentUser is the app's container; Chrome reads the real home.
        guard let home = getpwuid(getuid())?.pointee.pw_dir else { return }
        let dir = URL(fileURLWithPath: String(cString: home))
            .appendingPathComponent("Library/Application Support/Google/Chrome/NativeMessagingHosts")
        guard let data = try? JSONSerialization.data(withJSONObject: manifest, options: [.prettyPrinted, .sortedKeys]) else { return }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? data.write(to: dir.appendingPathComponent("\(name).json"), options: .atomic)
    }
}
