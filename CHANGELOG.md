# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## Unreleased

### Changed

- **Breaking:** signing needs the new `app-name` and `environment` inputs, and the action fails without them when `signing-key` is given. DeployEx refuses a signed `current.json` whose `app` and `env` are not the application and the environment it reads it for, so a file signed for staging cannot be copied to production, nor from one application to another. A release signed by 1.0.0 has neither and is refused by a DeployEx that verifies releases. An unsigned `current.json` needs neither.

### Added

- `app-name` and `environment` inputs, written into `current.json` as `app` and `env`.
- `signed_at` in `current.json`, the time it was written in seconds since 1970, and the `signed-at` output. DeployEx refuses a signed `current.json` older than the release it deployed last, so an old file and its signature cannot be put back.

## 1.0.0

### Added

- Composite action that writes `current.json` for a DeployEx-monitored application release (`version`, `checksum`, `pre_commands`, optionally `hot_upgrade_config_change`), computing the checksum from a tarball path.
- `signing-key` input: when given, signs `current.json` with Ed25519 (`openssl pkeyutl -sign -rawin`), producing `current.json.sig` alongside it. Left empty (or whitespace-only), `current.json` is written unsigned, with a `::warning::` annotation so a secret that silently resolved to empty doesn't pass as a real signed release.
- `checksum`, `signed`, and `current-json-path` outputs.
- Self-test suite (`.github/workflows/ci.yml`) running the action against itself on every push: the signed and unsigned paths (including a cryptographic verification of the produced signature), and three failure modes (missing tarball, invalid `pre-commands` JSON, invalid `hot-upgrade-config-change` value).
- `shellcheck` runs against the script on every push.
