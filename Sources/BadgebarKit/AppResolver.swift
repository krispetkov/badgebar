import AppKit

/// An installed app.
public struct AppInfo: Equatable, Sendable {
    public let bundleID: String
    /// The name shown in Finder, in the user's language.
    public let name: String
    public let url: URL
    /// Every name the app goes by (localized, English, file name), lowercased.
    public let searchNames: [String]

    public init(bundleID: String, name: String, url: URL, searchNames: [String] = []) {
        self.bundleID = bundleID
        self.name = name
        self.url = url
        let all = [name] + searchNames
        var seen = Set<String>()
        self.searchNames = all.map(AppResolver.normalize).filter { !$0.isEmpty && seen.insert($0).inserted }
    }
}

/// Turns what the user typed (a name, a path or a bundle ID) into an app.
/// Needs no special permission: it reads the Dock's settings and the Applications folders.
public enum AppResolver {
    public enum Resolution: Equatable {
        case found(AppInfo)
        case ambiguous([AppInfo])
        case notFound
    }

    public static func resolve(_ query: String) -> Resolution {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .notFound }

        // A path, e.g. dragged from Finder into the terminal.
        if trimmed.contains("/") || (trimmed.lowercased().hasSuffix(".app") && FileManager.default.fileExists(atPath: trimmed)) {
            let url = URL(fileURLWithPath: (trimmed as NSString).expandingTildeInPath)
            return info(at: url).map(Resolution.found) ?? .notFound
        }

        // A bundle ID.
        if trimmed.contains("."),
           let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: trimmed),
           let app = info(at: url) {
            return .found(app)
        }

        // A name. If it's exactly the name of an app in the Dock, take that one: only Dock apps
        // have badges, and it settles two installed copies of the same app.
        let dock = dockApps()
        if case .found(let app) = match(trimmed, in: dock, exactOnly: true) { return .found(app) }
        return match(trimmed, in: unique(dock + installedApps()))
    }

    /// Picks the best matches for `query` among `candidates`:
    /// an exact name or bundle ID first, then names starting with it, then names containing it.
    public static func match(_ query: String, in candidates: [AppInfo], exactOnly: Bool = false) -> Resolution {
        let needle = normalize(query)
        guard !needle.isEmpty else { return .notFound }

        var tiers: [(AppInfo) -> Bool] = [
            { $0.bundleID.lowercased() == needle || $0.searchNames.contains(needle) },
        ]
        if !exactOnly {
            tiers += [
                { $0.searchNames.contains { $0.hasPrefix(needle) } },
                { $0.searchNames.contains { $0.contains(needle) } },
            ]
        }
        for tier in tiers {
            let hits = unique(candidates.filter(tier))
            if hits.count == 1 { return .found(hits[0]) }
            if hits.count > 1 { return .ambiguous(hits) }
        }
        return .notFound
    }

    /// Apps in the Dock: pinned apps, recent apps and everything running with a Dock icon.
    public static func dockApps() -> [AppInfo] {
        var urls: [URL] = []
        let dockPrefs = UserDefaults(suiteName: "com.apple.dock")
        for key in ["persistent-apps", "recent-apps"] {
            for tile in dockPrefs?.array(forKey: key) as? [[String: Any]] ?? [] {
                let fileData = (tile["tile-data"] as? [String: Any])?["file-data"] as? [String: Any]
                if let string = fileData?["_CFURLString"] as? String {
                    urls.append(URL(string: string) ?? URL(fileURLWithPath: string))
                }
            }
        }
        urls += NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }
            .compactMap(\.bundleURL)
        return unique(urls.compactMap(info(at:)))
    }

    /// Apps in the usual Applications folders, one level of subfolders deep.
    public static func installedApps() -> [AppInfo] {
        let fm = FileManager.default
        let roots = [
            "/Applications", "/Applications/Utilities",
            "/System/Applications", "/System/Applications/Utilities",
            fm.homeDirectoryForCurrentUser.appending(path: "Applications").path,
        ]
        var urls: [URL] = []
        for root in roots {
            let rootURL = URL(fileURLWithPath: root, isDirectory: true)
            for entry in (try? fm.contentsOfDirectory(at: rootURL, includingPropertiesForKeys: [.isDirectoryKey])) ?? [] {
                if entry.pathExtension == "app" {
                    urls.append(entry)
                } else if (try? entry.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
                    let nested = (try? fm.contentsOfDirectory(at: entry, includingPropertiesForKeys: nil)) ?? []
                    urls += nested.filter { $0.pathExtension == "app" }
                }
            }
        }
        return unique(urls.compactMap(info(at:)))
    }

    public static func info(at url: URL) -> AppInfo? {
        let url = url.standardizedFileURL
        guard url.pathExtension == "app",
              let bundle = Bundle(url: url),
              let bundleID = bundle.bundleIdentifier else {
            return nil
        }
        let fileName = url.deletingPathExtension().lastPathComponent
        let displayName = stripApp(FileManager.default.displayName(atPath: url.path))
        let otherNames = ["CFBundleDisplayName", "CFBundleName"].compactMap {
            bundle.object(forInfoDictionaryKey: $0) as? String
        }
        return AppInfo(
            bundleID: bundleID,
            name: displayName.isEmpty ? fileName : displayName,
            url: url,
            searchNames: otherNames + [fileName])
    }

    public static func normalize(_ name: String) -> String {
        stripApp(name.trimmingCharacters(in: .whitespacesAndNewlines)).lowercased()
    }

    private static func stripApp(_ name: String) -> String {
        name.lowercased().hasSuffix(".app") ? String(name.dropLast(4)) : name
    }

    /// Removes duplicates by bundle ID, keeping the first.
    private static func unique(_ apps: [AppInfo]) -> [AppInfo] {
        var seen = Set<String>()
        return apps.filter { seen.insert($0.bundleID).inserted }
    }
}
