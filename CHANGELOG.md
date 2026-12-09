# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## Unreleased

## 1.0.0

### Added

- Composite action that writes `current.json` for a DeployEx-monitored application release: `version`, `checksum` (computed from a tarball path), `pre_commands`, optionally `hot_upgrade_config_change`.
- `app-name` and `environment` inputs, written into `current.json` as `app` and `env`, and `signed_at`, the time it was written in seconds since 1970. DeployEx refuses a signed `current.json` whose `app`/`env` are not the application and environment it reads it for, or whose `signed_at` is older than the release it deployed last - so a file signed for one application or environment cannot be used for another, and an old signed file cannot be put back.
- `signing-key` input: when given (with `app-name` and `environment`, required together), signs `current.json` with Ed25519 (`openssl pkeyutl -sign -rawin`), producing `current.json.sig` alongside it. Left empty (or whitespace-only), `current.json` is written unsigned, with a `::warning::` annotation so a secret that silently resolved to empty doesn't pass as a real signed release.
- `checksum`, `signed-at`, `signed`, and `current-json-path` outputs.
- Self-test suite (`.github/workflows/ci.yml`) running the action against itself on every push: the signed and unsigned paths (including a cryptographic verification of the produced signature, and that every field lands correctly), and five failure modes (signing with no `app-name`, signing with no `environment`, missing tarball, invalid `pre-commands` JSON, invalid `hot-upgrade-config-change` value).
- `shellcheck` runs against the script on every push.
