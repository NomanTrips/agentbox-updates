# AgentBox Updates

Public release artifacts for AgentBox.

This repository hosts downloadable update bundles through GitHub Releases. It does not contain application source code.

## Releases

Each release is published as a GitHub Release with a version tag, for example:

```text
v0.1.0
```

Release assets follow this naming convention:

```text
agentbox-<version>-linux-arm64.tar.gz
agentbox-<version>-linux-arm64.tar.gz.sha256
```

The `.sha256` file contains the expected SHA-256 checksum for the corresponding archive.

## Installing

On a fresh 64-bit Raspberry Pi OS install:

```bash
curl -fsSL https://raw.githubusercontent.com/NomanTrips/agentbox-updates/main/install.sh | sudo -E bash
```

The installer downloads the latest Linux ARM64 release asset, verifies its checksum, installs the AgentBox application layer, starts the systemd service, and configures future updates from this repository.

## Updating

AgentBox devices can check the latest GitHub Release, download the matching Linux ARM64 archive, verify its checksum, and apply the update locally.

Updates are designed to be immutable: once a version is published, its release assets should not be changed. Publish a new version for any follow-up changes.

## Publishing a release

Maintainers can publish a release with:

```bash
./scripts/publish-release.sh v0.1.0 --repo <owner>/agentbox-updates
```

Prerequisites:

- GitHub CLI installed and authenticated with `gh auth login`
- access to the AgentBox release build tooling
- permission to create releases in this repository

The publish script builds the release archive, generates the checksum file, creates the GitHub Release, and uploads both assets.

## Compatibility

Current release assets are built for:

```text
linux/arm64
```

Additional platforms can be added later by publishing assets with clear platform-specific names and matching checksum files.
