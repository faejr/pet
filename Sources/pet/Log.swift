import Foundation

/// Tiny logger that mirrors every line to the terminal and appends it to a file
/// at `~/Library/Logs/pet/pet.log`. File writes run on a serial queue so lines
/// from different threads don't interleave or race.
enum Log {
    private static let fileURL: URL = {
        let dir = FileManager.default.homeDirectoryForCurrentUser
            .appending(path: "Library/Logs/pet", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appending(path: "pet.log")
    }()

    private static let queue = DispatchQueue(label: "pet.log")

    /// Log a line under a category, e.g. `Log.write("paused", category: "Spotify")`.
    static func write(_ message: String, category: String = "pet") {
        let line = "\(timestamp()) [\(category)] \(message)"
        print(line)
        queue.async { append(line + "\n") }
    }

    private static func append(_ text: String) {
        guard let data = text.data(using: .utf8) else { return }
        if let handle = try? FileHandle(forWritingTo: fileURL) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: data)
        } else {
            // No file yet — create it with this first line.
            try? data.write(to: fileURL)
        }
    }

    /// A local timestamp like `2026-06-25 13:24:01.482`. A fresh formatter each
    /// call keeps this free of shared mutable state.
    private static func timestamp() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
        return formatter.string(from: Date())
    }
}
