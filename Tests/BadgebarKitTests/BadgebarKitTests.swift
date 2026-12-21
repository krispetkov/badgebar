import Foundation
import Testing
@testable import BadgebarKit

private func app(_ name: String, _ bundleID: String, aliases: [String] = []) -> AppInfo {
    AppInfo(bundleID: bundleID, name: name, url: URL(fileURLWithPath: "/Applications/\(name).app"), searchNames: aliases)
}

private let catalog = [
    app("Slack", "com.tinyspeck.slackmacgap"),
    app("Microsoft Outlook", "com.microsoft.Outlook", aliases: ["Outlook"]),
    app("Microsoft Teams", "com.microsoft.teams2"),
    app("Beskeder", "com.apple.MobileSMS", aliases: ["Messages"]),
    app("Mail", "com.apple.mail"),
    app("Mailspring", "com.mailspring.mailspring"),
]

@Suite struct MatchingTests {
    @Test func exactNameIgnoresCaseAndDotApp() {
        #expect(AppResolver.match("SLACK.app", in: catalog) == .found(catalog[0]))
    }

    @Test func exactBeatsPrefix() {
        // "mail" is both Mail's exact name and a prefix of Mailspring.
        #expect(AppResolver.match("mail", in: catalog) == .found(catalog[4]))
    }

    @Test func alternativeNames() {
        // Localized name and English name both work (Doll #35), and so does Outlook's short name (Doll #52).
        #expect(AppResolver.match("messages", in: catalog) == .found(catalog[3]))
        #expect(AppResolver.match("beskeder", in: catalog) == .found(catalog[3]))
        #expect(AppResolver.match("outlook", in: catalog) == .found(catalog[1]))
    }

    @Test func bundleID() {
        #expect(AppResolver.match("com.microsoft.teams2", in: catalog) == .found(catalog[2]))
    }

    @Test func uniquePrefix() {
        #expect(AppResolver.match("sla", in: catalog) == .found(catalog[0]))
    }

    @Test func ambiguousPrefix() {
        #expect(AppResolver.match("microsoft", in: catalog) == .ambiguous([catalog[1], catalog[2]]))
    }

    @Test func contains() {
        #expect(AppResolver.match("teams", in: catalog) == .found(catalog[2]))
    }

    @Test func bundleIDMustMatchExactly() {
        // Part of a bundle ID isn't a match: "microsoft" mustn't pick VS Code (com.microsoft.VSCode).
        let vscode = app("Visual Studio Code", "com.microsoft.VSCode")
        #expect(AppResolver.match("microsoft", in: [vscode]) == .notFound)
    }

    @Test func exactOnlySkipsPartialMatches() {
        #expect(AppResolver.match("sla", in: catalog, exactOnly: true) == .notFound)
        #expect(AppResolver.match("slack", in: catalog, exactOnly: true) == .found(catalog[0]))
    }

    @Test func notFound() {
        #expect(AppResolver.match("discord", in: catalog) == .notFound)
        #expect(AppResolver.match("  ", in: catalog) == .notFound)
    }
}

@Suite struct ConfigTests {
    @Test func roundTrip() throws {
        let url = FileManager.default.temporaryDirectory
            .appending(path: "badgebar-tests-\(UUID().uuidString)/config.json")
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

        let config = Config(apps: [MonitoredApp(bundleID: "com.apple.mail", name: "Mail", alwaysShow: true)])
        try config.save(to: url)
        #expect(try Config.load(from: url) == config)
    }

    @Test func missingFileIsEmpty() throws {
        let url = URL(fileURLWithPath: "/nonexistent/badgebar/config.json")
        #expect(try Config.load(from: url) == Config())
    }

    @Test func missingFieldsGetDefaults() throws {
        let json = #"{"apps": [{"bundleID": "com.apple.mail"}]}"#
        let config = try JSONDecoder().decode(Config.self, from: Data(json.utf8))
        #expect(config.apps == [MonitoredApp(bundleID: "com.apple.mail", name: "com.apple.mail", alwaysShow: false)])
    }

    @Test func findAddedApp() {
        let config = Config(apps: [
            MonitoredApp(bundleID: "com.tinyspeck.slackmacgap", name: "Slack"),
            MonitoredApp(bundleID: "com.microsoft.Outlook", name: "Microsoft Outlook"),
            MonitoredApp(bundleID: "com.microsoft.teams2", name: "Microsoft Teams"),
        ])
        #expect(config.index(matching: "slack") == 0)
        #expect(config.index(matching: "COM.MICROSOFT.OUTLOOK") == 1)
        #expect(config.index(matching: "microsoft teams") == 2)
        #expect(config.index(matching: "microsoft") == nil) // ambiguous
        #expect(config.index(matching: "discord") == nil)
    }
}

@Suite struct BadgeTests {
    @Test func normalize() {
        #expect(BadgeReader.normalizeBadge(" 12 ") == "12")
        #expect(BadgeReader.normalizeBadge("•") == "•")
        #expect(BadgeReader.normalizeBadge("") == nil)
        #expect(BadgeReader.normalizeBadge(nil) == nil)
    }

    @Test func parseLSAppInfo() {
        // Trimmed from real `lsappinfo info -long com.tinyspeck.slackmacgap` output.
        let output = """
            "LSDisplayName"="Slack"
            "pid"=55655
            "StatusLabel"={ "label"="12" }
            "UIPresentationMode"="Normal"
            """
        #expect(BadgeReader.parseBadge(output) == "12")
    }

    @Test func parseNoBadge() {
        #expect(BadgeReader.parseBadge(#""LSDisplayName"="Slack"\n"pid"=55655"#) == nil)
        #expect(BadgeReader.parseBadge(#""StatusLabel"={ "label"="" }"#) == nil)
        #expect(BadgeReader.parseBadge(#""StatusLabel"={ }"#) == nil)
        #expect(BadgeReader.parseBadge("") == nil)
    }

    @Test func parseEscapes() {
        #expect(BadgeReader.parseBadge(#""StatusLabel"={ "label"="\u2022" }"#) == "•")
        #expect(BadgeReader.parseBadge(#""StatusLabel"={ "label"="•" }"#) == "•")
        #expect(BadgeReader.parseBadge(#""StatusLabel"={ "label"="a\"b" }"#) == "a\"b")
    }
}

@Suite struct ServiceTests {
    @Test func definition() {
        let plist = Service.definition(executable: "/Users/me/.local/bin/badgebar", startAtLogin: false)
        #expect(plist["Label"] as? String == "io.github.badgebar")
        #expect(plist["ProgramArguments"] as? [String] == ["/Users/me/.local/bin/badgebar", "agent"])
        #expect(plist["RunAtLoad"] as? Bool == false)
        // Must not use SuccessfulExit: it implies RunAtLoad, which would ignore `autostart off`.
        #expect(plist["KeepAlive"] as? [String: Bool] == ["Crashed": true])
        #expect(PropertyListSerialization.propertyList(plist, isValidFor: .xml))
    }
}
