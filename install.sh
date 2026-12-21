#!/usr/bin/env bash
# Installs or updates Badgebar from the latest GitHub release, into ~/.local/bin:
#
#   curl -fsSL https://raw.githubusercontent.com/krispetkov/badgebar/main/install.sh | bash
#
# Downloading with curl (not a browser) means macOS doesn't quarantine the file.
set -euo pipefail

repo="krispetkov/badgebar"
asset="badgebar-macos-arm64.zip"
base_url="${BADGEBAR_BASE_URL:-https://github.com/$repo/releases/latest/download}"
bin_dir="$HOME/.local/bin"

fail() { echo "$*" >&2; exit 1; }

[[ "$(uname -s)" == "Darwin" ]] || fail "Badgebar runs on macOS only."
[[ "$(uname -m)" == "arm64" ]] ||
    fail "The prebuilt Badgebar is for Apple silicon. On an Intel Mac, build it from source: https://github.com/$repo#from-source"
(( $(sw_vers -productVersion | cut -d . -f 1) >= 26 )) || fail "Badgebar needs macOS 26 or later."

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

echo "Downloading Badgebar…"
curl -fsSL "$base_url/$asset" -o "$tmp/$asset"
curl -fsSL "$base_url/$asset.sha256" -o "$tmp/$asset.sha256"
(cd "$tmp" && shasum -a 256 -c "$asset.sha256" >/dev/null 2>&1) || fail "The download is damaged (its checksum doesn't match). Try again."
unzip -q "$tmp/$asset" -d "$tmp/unpacked"

mkdir -p "$bin_dir"
# Delete before copying: copying over an existing program makes macOS kill it.
rm -f "$bin_dir/badgebar"
cp "$tmp/unpacked/badgebar" "$bin_dir/badgebar"
chmod 755 "$bin_dir/badgebar"
echo "Installed Badgebar $("$bin_dir/badgebar" --version) to $bin_dir/badgebar."

# An update: restart the running service so it uses the new version.
if "$bin_dir/badgebar" status | grep -q "^Running: *yes"; then
    "$bin_dir/badgebar" restart
    exit 0
fi

if [[ ":$PATH:" != *":$bin_dir:"* ]]; then
    echo
    echo "$bin_dir isn't on your PATH. Add it, then open a new terminal:"
    echo "  echo 'export PATH=\"\$HOME/.local/bin:\$PATH\"' >> ~/.zshrc"
fi
echo
echo "Get started:"
echo "  badgebar start"
echo "  badgebar add slack"
