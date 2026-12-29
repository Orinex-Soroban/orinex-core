<!-- Banner / logo slot: replace this block with the Orinex banner image when available. -->
<!-- Example: <p align="center"><img src="docs/assets/banner.png" alt="Orinex banner" width="100%" /></p> -->
<p align="center">
  <strong>orinex-core</strong><br />
  <sub>Rust Soroban escrow contract, tests, Wasm build scripts and network manifests for Orinex</sub>
</p>

# orinex-core

[![CI](https://github.com/Orinex-Soroban/orinex-core/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/Orinex-Soroban/orinex-core/actions/workflows/ci.yml)
[![Docs](https://img.shields.io/badge/docs-unified%20site-blue.svg)](https://orinex-soroban.github.io/orinex-core/)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
[![Rust](https://img.shields.io/badge/rust-1.92.0-black?logo=rust)](rust-toolchain.toml)
[![soroban-sdk](https://img.shields.io/badge/soroban--sdk-30.0.0-7B2BF9?logo=stellar)](Cargo.toml)
[![Target](https://img.shields.io/badge/target-wasm32v1--none-black)](Makefile)
[![Network](https://img.shields.io/badge/testnet-deployed-1EB4D4)](deployments/testnet.json)

`orinex-core` is the contract layer for the Orinex escrow. Two parties agree
terms, one funds them, and the money moves only when the terms are met or a
named arbiter settles a dispute. It holds one SEP-41 asset per deployment,
takes a fee in basis points capped at 10%, and gives the payer a deadline-based
reclaim so funds cannot be stranded by an unresponsive payee.

> **Unaudited:** the contracts in this repository have not been audited. Do not
> put real funds in a deployment before an independent audit. See
> [`SECURITY.md`](SECURITY.md).

## Soroban contract overview

- **Soroban-native only.** Rust with `soroban-sdk 30.0.0`, built to Wasm for
  the `wasm32v1-none` target through `stellar contract build`. Deployment and
  verification use Soroban RPC through the `stellar` CLI. There is no Horizon
  path in the contract, build, or deploy scripts.
- **One contract, one responsibility.** `contracts/primary` holds funds for a
  single agreed deal and settles it exactly once. The lifecycle is
  `Created → Funded → Released | Refunded | Disputed`, with `Disputed` settled
  by the deal's arbiter as `Released` or `Refunded`.
- **Storage.** Instance storage holds config and the deal counter; persistent
  storage holds each `Deal`. Reads and writes bump the relevant TTL (instance:
  7-day threshold to 30 days; deals: 30-day threshold to 90 days).
- **Money.** Transfers use `soroban_sdk::token::Client`, amounts are `i128`,
  and `amount > 0` is enforced at creation. The fee is
  `amount * fee_bps / 10_000`, rounded down, in checked arithmetic, with
  `fee_bps <= 1000`.
- **Auth.** Every state transition calls `require_auth()` on the exact party
  that owns it: payer funds, releases and reclaims; payee refunds; the deal's
  arbiter settles disputes.
- **No admin escape hatch.** The admin can change the fee (within the cap) and
  the fee recipient only. No admin path can move escrowed funds or cancel a
  deal.
- **Errors and events.** `#[contracterror]` codes are append-only and returned
  as `Result`; every transition emits a typed `#[contractevent]` so indexers
  do not need to diff storage.

## Contract surface

| Function | Auth | Status required | Notes |
| :--- | :--- | :--- | :--- |
| `initialize(admin, token, fee_bps, fee_recipient)` | admin | — | Once per deployment; `fee_bps <= 1000` |
| `set_fee_bps(fee_bps)` | admin | — | Capped at 1000 |
| `set_fee_recipient(fee_recipient)` | admin | — | |
| `create_deal(payer, payee, arbiter, amount, deadline)` | payer | — | Returns `u64` deal id |
| `fund_deal(payer, deal_id)` | payer | Created | Before deadline |
| `release(payer, deal_id)` | payer | Funded | Splits net + fee |
| `refund(payee, deal_id)` | payee | Funded | Full amount, no fee |
| `raise_dispute(caller, deal_id)` | payer or payee | Funded | |
| `resolve_dispute(deal_id, release_to_payee)` | arbiter | Disputed | Fee applies on release |
| `refund_expired(payer, deal_id)` | payer | Funded, past deadline | Full amount, no fee |
| `get_config()` / `get_deal(id)` / `get_deal_count()` | — | — | Read-only |

Full parameters, error codes and events:
[`docs/contract-reference.md`](docs/contract-reference.md).

## Repository relationships

`orinex-core` is the source of truth for the contract ABI, error codes `1`–`12`,
event topics, Wasm artifact, and network deployment manifests.

| Repository | Role | Relationship to `orinex-core` |
| :--- | :--- | :--- |
| [`orinex-core`](https://github.com/Orinex-Soroban/orinex-core) | Rust Soroban escrow contract, tests, Wasm build scripts and deployment manifests | **This repository.** Source of truth for the contract and deployed addresses. |
| [`orinex-client`](https://github.com/Orinex-Soroban/orinex-client) | Typed TypeScript client and generated Soroban contract bindings | Depends on `orinex-core` for the ABI, error codes, event shapes and `deployments/*.json` values. |
| [`orinex-relay`](https://github.com/Orinex-Soroban/orinex-relay) | Off-chain Soroban RPC event poller, state indexer and background worker | Depends on `orinex-core` for event topics, payloads and the deployed contract ID. |
| [`orinex-console`](https://github.com/Orinex-Soroban/orinex-console) | Web interface for wallet connection, Soroban transaction signing and contract state inspection | Depends on `orinex-core` for the contract ID, ABI, error codes and manifests. |

## Testnet deployment

Values from [`deployments/testnet.json`](deployments/testnet.json). `TBD` means
not deployed or not verified.

| Network | Contract ID | Wasm sha256 | Status |
| :--- | :--- | :--- | :--- |
| `testnet` | [`CA43UELWFPN2YF2H77XIVCWR7KMBG66VHMKOOHO2YMD4Q5ODDGDRABZV`](https://stellar.expert/explorer/testnet/contract/CA43UELWFPN2YF2H77XIVCWR7KMBG66VHMKOOHO2YMD4Q5ODDGDRABZV) | `deae51926429a785a0b21366e4b3f901135d573702a4261492b763f5c282a77a` | deployed — unaudited |
| `mainnet` | `TBD` | `TBD` | `TBD` — not deployed |

| Item | Testnet value |
| :--- | :--- |
| Network passphrase | `Test SDF Network ; September 2015` |
| Soroban RPC | `https://soroban-testnet.stellar.org` |
| Escrowed asset (XLM SAC) | `CDLZFC3SYJYDZT7K67VZ75HPJVIEUVNIXF47ZG2FB2RMQQVU2HHGCYSC` |
| Protocol fee | 250 bps (2.5%) |

The [`v0.1.0` release](https://github.com/Orinex-Soroban/orinex-core/releases/tag/v0.1.0)
records the deployment transactions. Release notes must never list invented
contract IDs or Wasm hashes.

Deploy your own:

```bash
export ADMIN=G...            # contract admin
export TOKEN=C...            # SEP-41 asset contract id
export FEE_RECIPIENT=G...
export FEE_BPS=250           # optional, default 250
make deploy-testnet
```

`scripts/deploy_testnet.sh` builds the Wasm if needed, creates and funds a CLI
identity when absent, deploys through Soroban RPC, calls `initialize`, and
rewrites `deployments/testnet.json`. It never commits anything. Full
walkthrough: [`docs/developers/setup.md`](docs/developers/setup.md).

## Quick start

| Tool | Version |
| :--- | :--- |
| Rust | 1.92.0 (pinned by `rust-toolchain.toml`) |
| `stellar` CLI | 30.0.1 |
| Target | `wasm32v1-none` |

```bash
git clone https://github.com/Orinex-Soroban/orinex-core.git
cd orinex-core
rustup show                     # installs the pinned toolchain
rustup target add wasm32v1-none
cargo install --locked stellar-cli --version 30.0.1
make verify                     # fmt-check + clippy + tests + wasm build
```

`make build` alone runs `stellar contract build` and produces
`artifacts/primary.wasm`. `soroban-sdk 30` refuses a plain `cargo build` for
Wasm and tells you to use the CLI.

Rust 1.92.0 is pinned deliberately: `soroban-sdk 30` needs ≥1.91, and
`stellar-cli` rejects 1.91.0 specifically. Bumping the toolchain is its own PR.

## Repository structure

- `contracts/primary/src/lib.rs` — contract entrypoints and fee calculation.
- `contracts/primary/src/storage.rs` — `DataKey`, `Deal`, config and TTL policy.
- `contracts/primary/src/errors.rs` — append-only error codes `1`–`12`.
- `contracts/primary/src/events.rs` — typed contract events.
- `contracts/primary/src/test.rs` — unit and integration tests.
- `deployments/testnet.json` — deployed contract ID, Wasm hash and config.
- `scripts/build.sh` — `stellar contract build` for `wasm32v1-none`.
- `scripts/deploy_testnet.sh` — deploy, initialize and record the manifest.
- `scripts/create-issues.sh` — bulk `gh` issue creation for the Wave backlog.
- `scripts/set-metadata.sh` — repository topics and branch protection payload.
- `scripts/release-v0.1.0.sh` — manifest check, annotated tag and release notes.
- `docs/` — protocol, contract reference, guides and developer docs.
- `.github/workflows/ci.yml` — CI gates for formatting, linting, tests and Wasm.

## CI and branch protection

[`.github/workflows/ci.yml`](.github/workflows/ci.yml) runs on push to `main`
and on every pull request. Its jobs are named:

- `rustfmt` — `cargo fmt --all -- --check`
- `clippy` — `cargo clippy --workspace --all-targets --locked -- -D warnings`
- `cargo test` — `cargo test --workspace --all-targets --locked`
- `wasm build` — `bash scripts/build.sh` and uploads `artifacts/primary.wasm`

The required status checks for branch protection are `rustfmt`, `clippy`,
`cargo test`, and `wasm build`. `scripts/set-metadata.sh` sets the repository
topics and prints the exact branch-protection payload; run it with
`APPLY_PROTECTION=1` to apply the rule (one approval, strict up-to-date check,
resolved conversations, no force pushes or deletions). It needs an
admin-authenticated `gh` session.

## Maintainer scripts

| Script | Purpose |
| :--- | :--- |
| `scripts/create-issues.sh` | Create type and complexity labels plus the scoped backlog with `gh`. Covers contract work, TTL and storage audits, invariant tests, workspace CI, and deployment verification. Skips issues whose title already exists. `DRY_RUN=1` previews, `REPO=owner/name` overrides the repo. |
| `scripts/set-metadata.sh` | Set repository topics (`stellar`, `soroban`, `smart-contracts`, `rust`, `wasm`, `orinex`), verify the real CI check names from `ci.yml`, and print or apply branch protection for `main`. |
| `scripts/release-v0.1.0.sh` | Validate `deployments/testnet.json`, compare the local Wasm hash, create annotated tag `v0.1.0`, and publish a GitHub release whose body lists the deployed addresses from the manifest. Refuses to overwrite an existing tag or release. |

## Documentation

Unified docs for all Orinex repositories: <https://orinex-soroban.github.io/orinex-core/>.
They track `main` and are not versioned per release. The site is built with
MkDocs Material from `docs/`, `docs-site/` and the sibling repository READMEs;
run `make docs` after installing `requirements-docs.txt`.

- [`docs/positioning.md`](docs/positioning.md) — landscape and honest assessment
- [`docs/protocol-mechanics.md`](docs/protocol-mechanics.md) — lifecycle, fees, worked numbers
- [`docs/contract-reference.md`](docs/contract-reference.md) — every function, error, event
- [`docs/guides/`](docs/guides/) — payer, payee and arbiter walkthroughs
- [`docs/developers/`](docs/developers/) — setup, SDK usage, event indexing

## Contributing

Read [`CONTRIBUTING.md`](CONTRIBUTING.md) first. The short version:

- Claim an issue by commenting on it. Issues use type labels (`contract`,
  `tests`, `docs`, `infra`, `design`), complexity labels
  (`complexity:low`, `complexity:medium`, `complexity:high`), and
  `good first issue`.
- Run `make verify` before opening a PR. It runs `cargo fmt --all -- --check`,
  `cargo clippy --workspace --all-targets --locked -- -D warnings`,
  `cargo test --workspace --all-targets --locked`, and the Wasm build.
- Use branch names like `feat/<slug>`, `fix/<slug>`, `test/<slug>`,
  `docs/<slug>`, `chore/<slug>`, or `refactor/<slug>`.
- Use conventional commits (`type(scope): description`), one logical unit per
  commit, and stage only the files for that commit. Never run `git add .` or
  `git add -A` after the initial scaffold commit.
- Never invent contract IDs or Wasm hashes. Deployment values must come from a
  real build and deployment.

## Security

The contracts are **unaudited**. Do not put real money in a deployment of this
code before an independent audit. Report vulnerabilities privately through
[`SECURITY.md`](SECURITY.md) — not in a public issue. The security policy also
lists the in-scope contracts, Wasm artifacts and hashes.

## Maintainers

| Name | Handle | Telegram | Contact |
| :--- | :--- | :--- | :--- |
| Orinex | [@Deyanju23](https://github.com/Deyanju23) | TBD | [Issues & requests](https://github.com/Orinex-Soroban/orinex-core/issues) |

## Contributors

<a href="https://github.com/Orinex-Soroban/orinex-core/graphs/contributors">
  <img src="https://contrib.rocks/image?repo=Orinex-Soroban/orinex-core" alt="Contributors" />
</a>

Made with [contrib.rocks](https://contrib.rocks).

## License

MIT — see [`LICENSE`](LICENSE).
