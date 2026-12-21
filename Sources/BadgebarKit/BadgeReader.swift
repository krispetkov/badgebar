import AppKit

/// Reads the badges macOS shows on Dock icons.
///
/// macOS keeps each running app's badge in Launch Services, and the built-in
/// `lsappinfo` tool reports it, with no permission needed. Apps that aren't running
/// have no badge there, so they're skipped. A call takes a few milliseconds.
public enum BadgeReader {
    public struct ReadError: Error, Equatable, CustomStringConvertible {
        public let description: String
    }

    /// Badge text by bundle ID, for those of `bundleIDs` that are running and have a badge.
    public static func badges(for bundleIDs: [String]) throws(ReadError) -> [String: String] {
        var badges: [String: String] = [:]
        for bundleID in bundleIDs where isRunning(bundleID) {
            let output = try lsappinfo(["info", "-long", bundleID])
            if let badge = parseBadge(output) {
                badges[bundleID] = badge
            }
        }
        return badges
    }

    /// Finds the badge in `lsappinfo info -long` output, a line like
    /// `"StatusLabel"={ "label"="12" }`.
    public static func parseBadge(_ output: String) -> String? {
        for line in output.split(separator: "\n") where line.hasPrefix("\"StatusLabel\"=") {
            guard let start = line.range(of: "\"label\"=\"")?.upperBound else { return nil }
            return normalizeBadge(unquote(line[start...]))
        }
        return nil
    }

    /// Trims a badge and treats an empty one as no badge. Non-numeric badges ("•", "!") are kept as is.
    public static func normalizeBadge(_ label: String?) -> String? {
        guard let trimmed = label?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return nil
        }
        return trimmed
    }

    /// Reads a quoted value up to its closing quote, undoing `\"`, `\\` and `\uXXXX` escapes.
    static func unquote(_ text: Substring) -> String {
        var result = ""
        var characters = text.makeIterator()
        while let character = characters.next() {
            switch character {
            case "\"":
                return result
            case "\\":
                guard let escaped = characters.next() else { return result }
                if escaped == "u" {
                    let hex = String((0..<4).compactMap { _ in characters.next() })
                    if let code = UInt32(hex, radix: 16), let scalar = Unicode.Scalar(code) {
                        result.unicodeScalars.append(scalar)
                    }
                } else {
                    result.append(escaped)
                }
            default:
                result.append(character)
            }
        }
        return result
    }

    private static func isRunning(_ bundleID: String) -> Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty
    }

    private static func lsappinfo(_ arguments: [String]) throws(ReadError) -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/lsappinfo")
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            throw ReadError(description: "Can't run lsappinfo: \(error.localizedDescription)")
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw ReadError(description: "lsappinfo failed with exit code \(process.terminationStatus).")
        }
        return String(decoding: data, as: UTF8.self)
    }
}
