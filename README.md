# current-json

CI action that builds `current.json` for a DeployEx-monitored application release, and signs it with Ed25519, for one application and one environment, when a private key is given.

## Why

[DeployEx](https://github.com/deployex/deployex) can verify a monitored application's release against a per-app Ed25519 key - `release_public_key` in `deployex.yaml` - checking the detached signature of `current.json` before trusting the checksum inside it. See "Signing monitored-app releases" in [`guides/docs/yaml/README.md`](https://github.com/deployex/deployex/blob/main/guides/docs/yaml/README.md#signing-monitored-app-releases).

That document describes the recipe by hand: `sha256sum`, `jq`, `openssl pkeyutl -sign -rawin`. `current-json` is that recipe as a single action, so a monitored application's own release pipeline gets it in one step instead of copying shell by hand, and gets it the same way whether or not it signs yet - the `signing-key` input is the on/off switch, matching `release_public_key`'s own role on the DeployEx side. Signing stays optional throughout: an application that never sets `signing-key` still gets a valid, usable `current.json`.

## Usage

```yaml
- uses: deployex/current-json@v1
  with:
    app-name: my_app # the name of the application in deployex.yaml
    environment: prod # the account_name of deployex.yaml
    version: "1.2.3"
    tarball-path: _build/prod/my_app-1.2.3.tar.gz
    signing-key: ${{ secrets.RELEASE_SIGNING_KEY }} # optional - omit for an unsigned current.json
    pre-commands: '["eval \"MyApp.Release.migrate()\""]' # optional - defaults to []
```

What it writes, for a signed release:

```json
{
  "app": "my_app",
  "env": "prod",
  "version": "1.2.3",
  "checksum": "9f2c4e0a...",
  "signed_at": 1796000000,
  "pre_commands": ["eval \"MyApp.Release.migrate()\""]
}
```

DeployEx runs an `eval ...` pre-command as `bin/<app_name> <pre-command>`, prepending the release's
own path itself - a `bin/my_app` prefix in `pre-commands` here would run twice. Any other pre-command
runs as its own plain shell line instead, with no prefix - useful for a script the release ships, for
example `"bin/migrate"`. See "Pre-commands (Elixir only)" in [`deployex`'s
README](https://github.com/deployex/deployex#pre-commands-elixir-only).

A signature says who wrote the file, not where it belongs or when. DeployEx refuses a signed `current.json` unless `app` and `env` are the application and the environment it reads it for, `checksum` is the sha256 of the tarball it downloads, and `signed_at` is not older than the release it deployed last. So a file signed for staging cannot be copied to production, and an old one cannot be put back.

That last point has two consequences for a pipeline:

- **Going back to a version means running this action again for it**, which signs it with the time of that run. The `current.json` and the signature of a previous release, put back as they were, are refused as a replay.
- **Release jobs run one at a time.** Two that finish out of order leave the older signature as the last one written, and a host that already deployed the newer one refuses it. A `concurrency` group on the job is enough.

Writes `current.json` (and, with `signing-key` set, `current.json.sig`) to `output-directory` (`.` by default). Publishing those files - to S3, GCS, Azure, or a local path, wherever DeployEx's `Deployer.Release.Adapter` for this application reads from - is the calling workflow's job; this action only builds them.

Without `signing-key`, `current.json` is still written, just unsigned - exactly what DeployEx already accepts today, unless `release_public_key` is set for this application, in which case an unsigned `current.json` is a hard failure on the DeployEx side.

### Inputs

| Input | Required | Default | Description |
|---|---|---|---|
| `app-name` | to sign | `""` | The name of the application in `deployex.yaml`. Written into `current.json` as `app`. |
| `environment` | to sign | `""` | The `account_name` of `deployex.yaml`, the `<env>` of `versions/<app>/<env>/`. Written into `current.json` as `env`. |
| `version` | yes | - | Written into `current.json` as `version`. |
| `tarball-path` | yes | - | Path to the release tarball. Its sha256 is written into `current.json` as `checksum`. |
| `signing-key` | no | `""` | PEM-encoded Ed25519 private key, typically `${{ secrets.RELEASE_SIGNING_KEY }}`. Signs `current.json` when given, which needs `app-name` and `environment`. |
| `pre-commands` | no | `"[]"` | JSON array, written into `current.json` as `pre_commands`. |
| `hot-upgrade-config-change` | no | `""` | `"true"` or `"false"`, written into `current.json` as `hot_upgrade_config_change`. Left out of `current.json` entirely when empty - on the DeployEx side, left out and `false` are the same thing: `config_change/3` is not forced on hot upgrade either way. A Phoenix application with digested assets needs `"true"`, on every release - see "Phoenix applications" in [DeployEx's hot-upgrades guide](https://github.com/deployex/deployex/blob/main/guides/docs/hot-upgrades/README.md#phoenix-applications). |
| `output-directory` | no | `"."` | Directory `current.json` (and `current.json.sig`, when signed) are written to. |

### Outputs

| Output | Description |
|---|---|
| `checksum` | The sha256 hex digest of `tarball-path`. |
| `signed-at` | When `current.json` was written, in seconds since 1970, also written into it as `signed_at`. |
| `signed` | `"true"` if `current.json.sig` was produced, `"false"` otherwise. |
| `current-json-path` | Path to the written `current.json`. |

### Generating a keypair

```bash
openssl genpkey -algorithm Ed25519 -out release-signing-key.pem
gh secret set RELEASE_SIGNING_KEY --repo <org>/<repo> < release-signing-key.pem

# the public key half, to paste into release_public_key in deployex.yaml
openssl pkey -in release-signing-key.pem -pubout
```

`release_public_key` takes that PEM as it is, or the 32 bytes of the key in base64 (`openssl pkey -in release-signing-key.pem -pubout -outform DER | tail -c 32 | base64`), and a list of keys for the time of a rotation.
Use one key for each environment: `env` already stops a file signed for staging from being deployed in production, and a key of its own means a staging key that leaks signs nothing for production.

[`deployex/myphoenixapp`](https://github.com/deployex/myphoenixapp) is a worked example end to end: its `.github/workflows/release.yml` calls this action on a tag push, with its own `RELEASE_SIGNING_KEY` secret already set.

## Tested against

`.github/workflows/ci.yml` runs this action against itself on every push: the signed path (a cryptographic verification of the produced signature against the throwaway test key, and that `app`, `env`, `signed_at`, `pre_commands` and `hot_upgrade_config_change` land correctly), the unsigned path (asserting `current.json.sig` is absent, and `app` and `env` with it), and five failure modes - signing with no `app-name`, signing with no `environment`, a missing `tarball-path`, invalid `pre-commands` JSON, and a `hot-upgrade-config-change` that is not `true` or `false`. `shellcheck` runs against the script.

## Releasing

```
make release VERSION=1.0.0
```

Tags the current commit `v1.0.0`, moves the floating `v1` tag to point at it too, and pushes both - the same convention `actions/checkout` and most of the GitHub Actions ecosystem use, so a consumer pinned to `@v1` picks up new `v1.x.y` releases automatically.

The same thing is also available as a manual GitHub Actions workflow (`.github/workflows/release.yml`): open the **Actions** tab, select **Release**, click **Run workflow**, pick `main` as the branch, and enter the version.

## License

MIT, see [LICENSE.md](LICENSE.md).
