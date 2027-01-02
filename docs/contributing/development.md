---
title: Development
---

# Development

Rust 1.88 or later; no OpenSSL. The Passbolt API and OpenPGP come from
[`switch-case-passbolt-sdk`](https://crates.io/crates/switch-case-passbolt-sdk), imported as
`passbolt_sdk`.

```bash
cargo build
cargo test
cargo fmt --all --check
cargo clippy --all-targets -- -D warnings
bash scripts/license-headers.sh          # --fix adds the header to new files
cargo deny check                         # advisories, licenses, sources
```

The CI runs the same, plus `cargo check --locked` with Rust 1.88.

[`tools-reference.md`](../tools-reference.md) and the manifest of the Claude Desktop extension,
`packaging/mcpb/manifest.json`, are written from the tools; a test fails when one is out of date:
`UPDATE_DOCS=1 cargo test --lib reference` writes them again.

## Tests

| Where | What | Needs |
|---|---|---|
| `src/**` | the rules, the scope, the limits, the audit, what the tools return | nothing |
| `tests/cli.rs` | `--version`, `--help`, a missing configuration | nothing |
| `tests/fake.rs` | `passbolt-mcp` itself, against a fake Passbolt: login, administrators refused, `verify`, a server that cannot prove its key, the tools over stdio | nothing |
| `tests/e2e.rs`, `tests/mcp.rs` | everything, against a real Passbolt server: every tool, the rules (access, scope, limits, audit), `[confirm]` on both protocols, HTTP, `check`; resources and prompts | a server (`--ignored`) |

The fake Passbolt is the one of the SDK tests (`tests/common`, copied from `passbolt-sdk` at the
version this crate uses, with its test keys in `tests/fixtures`), behind a local HTTP server: the
binary logs in with GPGAuth and decrypts secrets as against a real server.

### Against a real server

As an MCP user (role user, without MFA), with a second user to share with: copy
`.env.e2e.example` to `.env.e2e` and fill it in, then

```bash
scripts/e2e.sh                # every test that needs a server
scripts/e2e.sh --test mcp     # only the MCP client
E2E_THREADS=1 scripts/e2e.sh  # one test at a time
```

The script writes a configuration in a temporary directory, pins the server key, and runs the
ignored tests. The tests that write work in folders of their own (`mcp-e2e-…`) and delete them
at the end; they need no data of the server but the user to share with. `check_password_pwned`
asks Have I Been Pwned.

## Try it with MCP Inspector

[MCP Inspector](https://github.com/modelcontextprotocol/inspector) lists the tools, resources and
prompts the rules offer, and calls them by hand:

```bash
npx @modelcontextprotocol/inspector passbolt-mcp --config passbolt-mcp.toml
```

Over HTTP, start `passbolt-mcp serve --http 127.0.0.1:8808` and connect the inspector to
`http://127.0.0.1:8808/mcp` (transport Streamable HTTP) through its proxy, the default: a direct
connection comes from the browser page, with an `Origin`, and `passbolt-mcp` refuses it.

## Logs

On stderr, filtered by `PASSBOLT_MCP_LOG` (`warn` by default, `debug` to see more): in stdio,
stdout carries the MCP messages and nothing else.

## Release

1. Set the version in `Cargo.toml`, run `UPDATE_DOCS=1 cargo test --lib reference`, and move the
   changes of `CHANGELOG.md` under the version.
2. Push the commit to `main`, wait for the `CI` workflow to pass on it, then tag it `v<version>`
   and push the tag. The `Release` workflow first runs `scripts/release-check.sh`, and stops
   unless the tag is `v<version of Cargo.toml>`, on a commit of `main`, with a `CI` run that
   passed there for that very commit (a run still going is waited for). It then publishes:
   - the archives of the binaries and their SHA-256;
   - the Claude Desktop extension, `passbolt-mcp-v<version>.mcpb`;
   - the Homebrew formula, into `scadra/homebrew-tap` when the secret `HOMEBREW_TAP_TOKEN` is set;
   - the crate, on crates.io when the secret `CARGO_REGISTRY_TOKEN` is set;
   - the Docker image, on `ghcr.io/scadra/passbolt-mcp`.
3. Check the clients by hand, as the [roadmap](../roadmap.md#next) says.

### What the release workflow may do

The jobs that compile, bundle or build the image only read the repository and hold no secret:
they hand their files over as artifacts. Nothing is published before all of them have passed.
Then one job each, with the one permission or secret it needs, and no code of the build:

| Job | Holds | Does |
| --- | --- | --- |
| `release` | `contents: write` | creates the GitHub release from the artifacts |
| `homebrew` | `HOMEBREW_TAP_TOKEN`, in its last step | commits the formula to the tap |
| `crates` | `CARGO_REGISTRY_TOKEN`, in its last step | uploads the crate already built and checked |
| `docker` | `packages: write` | pushes the image already built |
| `clean-artifacts` | `actions: write` | deletes the build files older than the last two releases |

The actions are pinned to a commit, with the version in a comment: to update one, change both.
The packer of the Claude Desktop bundle, `@anthropic-ai/mcpb`, is installed by `npm ci` from
`packaging/mcpb/package-lock.json`: to update it, change its version in
`packaging/mcpb/package.json` and run `npm install --package-lock-only` there.

The workflow cannot check who may create a `v*` tag: restrict it with a tag ruleset of the
repository (Settings, Rules), which also forbids moving or deleting a release tag.
