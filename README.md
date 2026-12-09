# sign-release

CI action that builds `current.json` for a DeployEx-monitored application release, and signs it with Ed25519 when a private key is given.

## Why

[DeployEx](https://github.com/deployex/deployex) can verify a monitored application's release against a per-app Ed25519 key - `release_public_key` in `deployex.yaml` - checking the detached signature of `current.json` before trusting the checksum inside it. See "Signing monitored-app releases" in [`guides/docs/yaml/README.md`](https://github.com/deployex/deployex/blob/main/guides/docs/yaml/README.md#signing-monitored-app-releases).

That document describes the recipe by hand: `sha256sum`, `jq`, `openssl pkeyutl -sign -rawin`. `sign-release` is that recipe as a single action, so a monitored application's own release pipeline gets it in one step instead of copying shell by hand, and gets it the same way whether or not it signs yet - the `signing-key` input is the on/off switch, matching `release_public_key`'s own role on the DeployEx side.

## Usage

```yaml
- uses: deployex/sign-release@v1
  with:
    version: "1.2.3"
    tarball-path: _build/prod/my_app-1.2.3.tar.gz
    signing-key: ${{ secrets.RELEASE_SIGNING_KEY }} # optional - omit for an unsigned current.json
    pre-commands: '["bin/my_app eval \"MyApp.Release.migrate()\""]' # optional - defaults to []
```

Writes `current.json` (and, with `signing-key` set, `current.json.sig`) to `output-directory` (`.` by default). Publishing those files - to S3, GCS, Azure, or a local path, wherever DeployEx's `Deployer.Release.Adapter` for this application reads from - is the calling workflow's job; this action only builds them.

Without `signing-key`, `current.json` is still written, just unsigned - exactly what DeployEx already accepts today, unless `release_public_key` is set for this application, in which case an unsigned `current.json` is a hard failure on the DeployEx side.

### Inputs

| Input | Required | Default | Description |
|---|---|---|---|
| `version` | yes | - | Written into `current.json` as `version`. |
| `tarball-path` | yes | - | Path to the release tarball. Its sha256 is written into `current.json` as `checksum`. |
| `signing-key` | no | `""` | PEM-encoded Ed25519 private key, typically `${{ secrets.RELEASE_SIGNING_KEY }}`. Signs `current.json` when given. |
| `pre-commands` | no | `"[]"` | JSON array, written into `current.json` as `pre_commands`. |
| `hot-upgrade-config-change` | no | `""` | `"true"` or `"false"`, written into `current.json` as `hot_upgrade_config_change`. Left out of `current.json` entirely when empty. |
| `output-directory` | no | `"."` | Directory `current.json` (and `current.json.sig`, when signed) are written to. |

### Outputs

| Output | Description |
|---|---|
| `checksum` | The sha256 hex digest of `tarball-path`. |
| `signed` | `"true"` if `current.json.sig` was produced, `"false"` otherwise. |
| `current-json-path` | Path to the written `current.json`. |

### Generating a keypair

```bash
openssl genpkey -algorithm Ed25519 -out release-signing-key.pem
gh secret set RELEASE_SIGNING_KEY --repo <org>/<repo> < release-signing-key.pem

# the public key half, to paste into release_public_key in deployex.yaml
openssl pkey -in release-signing-key.pem -pubout -outform DER -out release-signing-key.der
tail -c 32 release-signing-key.der | base64
```

[`deployex/myphoenixapp`](https://github.com/deployex/myphoenixapp) is a worked example end to end: its `.github/workflows/release.yml` calls this action on a tag push, with its own `RELEASE_SIGNING_KEY` secret already set.

## Tested against

`.github/workflows/ci.yml` runs this action against itself on every push: the signed path (including a cryptographic verification of the produced signature against the throwaway test key, and that `pre_commands`/`hot_upgrade_config_change` land correctly), the unsigned path (asserting `current.json.sig` is absent), and three failure modes - a missing `tarball-path`, invalid `pre-commands` JSON, and an invalid `hot-upgrade-config-change` value. `shellcheck` runs against the script on every push.

## Releasing

```
make release VERSION=1.0.0
```

Tags the current commit `v1.0.0`, moves the floating `v1` tag to point at it too, and pushes both - the same convention `actions/checkout` and most of the GitHub Actions ecosystem use, so a consumer pinned to `@v1` picks up new `v1.x.y` releases automatically.

The same thing is also available as a manual GitHub Actions workflow (`.github/workflows/release.yml`): open the **Actions** tab, select **Release**, click **Run workflow**, pick `main` as the branch, and enter the version.

## License

MIT, see [LICENSE.md](LICENSE.md).
