# Badgebar

Shows unread badges from your Dock apps in the macOS menu bar.

When you work in full screen or keep the Dock hidden, you don't see the red badges on Slack, Mail or Teams. Badgebar puts each app's icon and unread count in the menu bar, on every display. By default the icon disappears again once you've caught up.

Badgebar is a small command-line tool with a background service. It has no windows or settings screens: you set it up with a few commands.

Inspired by [Doll](https://github.com/xiaogdgenuine/Doll) by xiaogdgenuine. Badgebar is a separate project, written from scratch.

## Install

Badgebar needs macOS 26 (Tahoe) or later.

On a Mac with Apple silicon, install the latest release into `~/.local/bin`:

```sh
curl -fsSL https://raw.githubusercontent.com/krispetkov/badgebar/main/install.sh | bash
```

Run the same command again to update.

You can also download `badgebar-macos-arm64.zip` from the [Releases](../../releases) page yourself. Badgebar isn't signed by Apple, so macOS blocks a file downloaded with a browser. Unblock it with `xattr -d com.apple.quarantine badgebar`.

### From source

On any Mac, including Intel. Needs the Xcode Command Line Tools (`xcode-select --install`).

```sh
git clone https://github.com/krispetkov/badgebar.git
cd badgebar
swift build -c release
mkdir -p ~/.local/bin
rm -f ~/.local/bin/badgebar   # copying over an existing badgebar makes macOS kill it
cp .build/release/badgebar ~/.local/bin/
```

When updating, run `badgebar restart` afterwards.

## Get started

```sh
badgebar start        # start in the background, and at every login
badgebar add slack    # show Slack's badge in the menu bar
badgebar add          # or pick from the apps in your Dock
```

Click an app's icon in the menu bar to open the app.

## Commands

| Command | What it does |
| --- | --- |
| `badgebar add [app] [--always-show]` | Show an app's badge. `app` is a name, a path or a bundle ID. Leave it out to pick from your Dock. |
| `badgebar remove <app>` | Stop showing an app's badge. |
| `badgebar edit <app> --always-show` | Keep the icon in the menu bar all the time. `--no-always-show` shows it only when there's a badge. |
| `badgebar list [--json]` | The added apps and their current badges. |
| `badgebar start`, `stop`, `restart` | Start or stop the background service. `stop` is also `exit` and `quit`. |
| `badgebar status` | Whether Badgebar is running, and where its files are. |
| `badgebar login on`, `off` | Start at login or not. It's on after the first `start`. |
| `badgebar uninstall` | Remove the background service and Badgebar's files. |
| `badgebar help [command]` | Help for every command. |

By default an app's icon shows only while the app has a badge. Badges that aren't numbers, like Slack's "•", are shown as they are.

Use `badgebar list --json` to show badges somewhere else, for example in tmux, SketchyBar or on a Stream Deck.

## Privacy

Badgebar needs no permissions. It reads only the badges of the apps you add, and it never connects to the internet.

## How it works

macOS keeps the badge of each running app in Launch Services, the part of macOS that tracks apps, and its built-in `lsappinfo` tool reports it. Once a second, Badgebar asks `lsappinfo` for the badges of the apps you added that are running, which takes a few milliseconds each.

Only running apps have a badge there. A closed app pinned to the Dock can still show a badge in the Dock (Reminders does this), but Badgebar won't see it until the app runs. Doll behaves the same way.

Badgebar doesn't use the Accessibility permission, unlike [Doll](https://github.com/xiaogdgenuine/Doll). Since macOS 27.3, that permission can be limited to chosen apps, and the Dock refuses apps that only have access to the Dock. Reading it would need access to every app.

Badgebar's files:

- Settings: `~/.config/badgebar/config.json`
- Log: `~/Library/Logs/badgebar.log`
- Background service: `~/Library/LaunchAgents/io.github.badgebar.plist`

## Uninstall

```sh
badgebar uninstall
rm ~/.local/bin/badgebar
```

## Contributing

Issues and pull requests are welcome. Run the tests with `swift test`. To publish a version, see [RELEASING.md](RELEASING.md).

## License

[MIT](LICENSE)
