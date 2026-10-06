import Foundation

/// Append-only on-device trace (Application Support/diagnostics.log), pulled with `xcrun devicectl … appDataContainer`.
/// Records alarm state changes, syncs, intents and wake-flow steps so device-only bugs can be reconstructed.
enum Diagnostics {
    static let url = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("diagnostics.log")
    private static let queue = DispatchQueue(label: "au.kranz.wtfu.diagnostics")
    private static let maxBytes = 512 * 1024

    private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
        return f
    }()

    static func log(_ message: String) {
        let line = "\(formatter.string(from: .now))  \(message)\n"
        queue.async {
            try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            if let handle = try? FileHandle(forWritingTo: url) {
                handle.seekToEndOfFile()
                handle.write(Data(line.utf8))
                let size = handle.offsetInFile
                try? handle.close()
                if size > maxBytes, let data = try? Data(contentsOf: url) {
                    try? data.suffix(maxBytes / 2).write(to: url)
                }
            } else {
                try? Data(line.utf8).write(to: url)
            }
        }
    }
}

extension UUID {
    var short: String { String(uuidString.prefix(4)) }
}
