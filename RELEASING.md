# Releasing

```sh
scripts/release.sh 0.2.0
```

The script checks that you're on an up-to-date `main` with no uncommitted changes. It then sets the version, runs the tests, commits, tags `v0.2.0` and pushes.

The tag starts the [release workflow](.github/workflows/release.yml), which:

1. runs the tests and builds Badgebar for Apple silicon,
2. publishes a GitHub release with `badgebar-macos-arm64.zip`, its checksum, and release notes generated from the commits.

[install.sh](install.sh) always installs the latest release, so users update by running it again.

Use [semantic versions](https://semver.org): `0.1.1` for fixes, `0.2.0` for new features.
