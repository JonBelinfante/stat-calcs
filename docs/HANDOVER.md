# Handover

Short state for the next ticket (TOK-1).

## After AS-01

- The workspace has `crates/stats-core` (no dependencies) and `crates/stats-server` (library and thin binary). Neither has behaviour or tests yet.
- Lints are in the root `Cargo.toml`; test exemptions are in `clippy.toml`.
- Rust is pinned to 1.101.0.
- `TRACE.md` records tool versions. `config/tools.yaml` (BLD-5) does not exist yet.

## Checks used

```bash
cargo build --locked
cargo test --locked
cargo fmt --check
cargo clippy --locked --all-targets -- -D warnings
RUSTDOCFLAGS="-D warnings" cargo doc --locked --no-deps
```

Markdown files are also checked with the `markdown-check` skill.

## Watch for

- A Homebrew Rust is installed too. Keep `~/.cargo/bin` ahead of `/opt/homebrew/bin`, or the pinned toolchain is ignored.
- BLD-1 and SET-3 are only partly met; see `TRACE.md`.
- DEV-1 in `DEVIATIONS.md` awaits Jon.
- `deny.toml` comes with AS-03. The licence files (OSS-1) and `CITATION.cff` (OSS-6) do not exist yet.
