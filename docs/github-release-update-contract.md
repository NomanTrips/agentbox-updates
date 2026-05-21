# GitHub Release update contract

This is the no-manifest MVP contract for AgentBox updates.

## Inputs

AgentBox config:

```bash
AGENTBOX_UPDATE_MODE=github-release
AGENTBOX_UPDATE_GITHUB_REPO=<owner>/agentbox-updates
AGENTBOX_UPDATE_ASSET_PATTERN=linux-arm64.tar.gz
```

Optional later:

```bash
AGENTBOX_UPDATE_INCLUDE_PRERELEASES=false
```

## Polling

The updater fetches:

```text
https://api.github.com/repos/<owner>/agentbox-updates/releases/latest
```

From that response it reads:

- `tag_name` as the version
- `assets[]` to find exactly one tarball asset whose name ends with `linux-arm64.tar.gz`
- the matching checksum asset with the same name plus `.sha256`

## Asset verification

The updater downloads both assets from `browser_download_url`.

It parses the first 64 hex characters from the `.sha256` file and compares them with the SHA-256 of the downloaded tarball.

If the checksum does not match, the update fails closed.

## Install behavior

After verification, the existing app-layer behavior still applies:

- extract to `/opt/agentbox/releases/<version>`
- write `.agentbox-version`
- flip `/opt/agentbox/current`
- install command shims
- restart `agentbox-wizard.service`
- require `agentbox-wizard.service` to become active
- rollback on restart/health-check failure

## Why this is intentionally simpler than manifests

Pros:

- one public repo
- one GitHub Release per AgentBox version
- no channel files to edit
- GitHub provides HTTPS hosting and a stable latest-release API

Tradeoff:

- no `dev`/`stable` channels yet
- no staged rollout
- no manifest signing yet

That is fine for the first friend-prototype loop. Add channels/manifests later when release management actually needs them.
