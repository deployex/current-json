# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## Unreleased

## 1.0.0

### Added

- Composite action that writes `current.json` for a DeployEx-monitored application release (`version`, `checksum`, `pre_commands`, optionally `hot_upgrade_config_change`), computing the checksum from a tarball path.
- `signing-key` input: when given, signs `current.json` with Ed25519 (`openssl pkeyutl -sign -rawin`), producing `current.json.sig` alongside it. Left empty (or whitespace-only), `current.json` is written unsigned, with a `::warning::` annotation so a secret that silently resolved to empty doesn't pass as a real signed release.
- `checksum`, `signed`, and `current-json-path` outputs.
- Self-test suite (`.github/workflows/ci.yml`) running the action against itself on every push: the signed and unsigned paths (including a cryptographic verification of the produced signature), and three failure modes (missing tarball, invalid `pre-commands` JSON, invalid `hot-upgrade-config-change` value).
- `shellcheck` runs against the script on every push.
