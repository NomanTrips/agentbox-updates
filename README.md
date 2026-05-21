# AgentBox Updates

Public update artifacts for AgentBox prototypes.

This repo intentionally does **not** contain AgentBox source code. It is only a public place to host built application-layer release tarballs via GitHub Releases.

## Update model

For now, keep the update loop as simple as possible:

1. Build an AgentBox ARM64 release tarball from the private AgentBox repo.
2. Publish that tarball to a GitHub Release in this public repo.
3. Upload a matching `.sha256` sidecar file.
4. AgentBoxes poll the repo's latest GitHub Release, download the ARM64 tarball, verify SHA-256, install, restart services, and roll back if health checks fail.

No channel manifests yet. No public source. Just immutable release assets.

## Release asset convention

Each GitHub Release should have these assets:

- `agentbox-<version>-linux-arm64.tar.gz`
- `agentbox-<version>-linux-arm64.tar.gz.sha256`

Example tag/release:

- tag: `v0.1.0`
- asset: `agentbox-v0.1.0-linux-arm64.tar.gz`
- checksum: `agentbox-v0.1.0-linux-arm64.tar.gz.sha256`

## First-time GitHub setup

Create a new **public** GitHub repo named something like `agentbox-updates`, then push this folder:

```bash
cd /home/brian/Desktop/agentbox-updates
git init
git add .
git commit -m "Initial AgentBox updates repo"
git branch -M main
git remote add origin git@github.com:<your-gh-user>/agentbox-updates.git
git push -u origin main
```

Install/authenticate GitHub CLI if needed:

```bash
gh auth login
```

## Publish a release

From this repo:

```bash
./scripts/publish-release.sh v0.1.0 --repo <your-gh-user>/agentbox-updates
```

By default the script expects the private AgentBox repo at:

```text
/home/brian/Desktop/agentbox
```

Override if needed:

```bash
AGENTBOX_REPO=/path/to/agentbox ./scripts/publish-release.sh v0.1.0 --repo <your-gh-user>/agentbox-updates
```

The script will:

- build the ARM64 app-layer tarball using the private repo's release builder
- compute SHA-256
- create a GitHub Release for the tag
- upload the tarball and `.sha256` sidecar

## What still needs to change in AgentBox

The existing `agentbox-updater` currently reads a JSON manifest URL. To use this no-manifest repo, AgentBox needs a small updater mode that reads GitHub Releases directly.

Suggested install-time config:

```bash
AGENTBOX_UPDATE_MODE=github-release
AGENTBOX_UPDATE_GITHUB_REPO=<your-gh-user>/agentbox-updates
AGENTBOX_UPDATE_ASSET_PATTERN=linux-arm64.tar.gz
```

See [`docs/github-release-update-contract.md`](docs/github-release-update-contract.md) for the exact contract the updater should implement.
