---
description: Unified documentation for every repository in the Orinex project.
---

![Orinex banner](core/assets/banner.jpg){ width="100%" }

# Orinex documentation

Orinex is an escrow system for Stellar's Soroban smart-contract platform. Two
parties agree terms, the payer locks funds in the contract, and funds leave only
when the payer releases, the payee refunds, or a named arbiter settles a
dispute.

This site is the unified documentation for every repository in the
Orinex-Soroban project. It is built from the `main` branch of each repository
and is not versioned per release.

> **Unaudited:** the contracts and services have not been audited. Do not use
> real funds on mainnet before an independent audit.

## Repositories

| Repository | Role | Documentation |
| :--- | :--- | :--- |
| [`orinex-core`](https://github.com/Orinex-Soroban/orinex-core) | Rust Soroban escrow contract, tests, Wasm build scripts and deployment manifests | [Core documentation](core/introduction.md) |
| [`orinex-client`](https://github.com/Orinex-Soroban/orinex-client) | Typed TypeScript client, contract bindings and network manifests | [Client documentation](repos/orinex-client.md) |
| [`orinex-relay`](https://github.com/Orinex-Soroban/orinex-relay) | Off-chain Soroban RPC event poller, indexer and background worker | [Relay documentation](repos/orinex-relay.md) |
| [`orinex-console`](https://github.com/Orinex-Soroban/orinex-console) | Web console for wallet connection, transaction signing and contract state | [Console documentation](repos/orinex-console.md) |

```text
orinex-console ─┐
                ├─> orinex-client ─> Soroban RPC ─> orinex-core contract
orinex-relay ───┘
```

## Start here

- **Understand the protocol** — [Introduction](core/introduction.md) and
  [Protocol mechanics](core/protocol-mechanics.md).
- **Call the contract** — [Smart contract reference](core/contract-reference.md),
  [Building a client](core/developers/sdk.md) and
  [Indexing events](core/developers/events.md).
- **Use the console** — [orinex-console documentation](repos/orinex-console.md).
- **Deploy your own** — [Local setup and deployment](core/developers/setup.md).
- **Follow the user flows** — [Payer](core/guides/payer.md),
  [Payee](core/guides/payee.md) and [Arbiter](core/guides/arbiter.md) guides.

## Testnet deployment

Values from
[`deployments/testnet.json`](https://github.com/Orinex-Soroban/orinex-core/blob/main/deployments/testnet.json):

| Item | Value |
| :--- | :--- |
| Network | `testnet` (`Test SDF Network ; September 2015`) |
| Soroban RPC | `https://soroban-testnet.stellar.org` |
| Primary escrow contract | `CA43UELWFPN2YF2H77XIVCWR7KMBG66VHMKOOHO2YMD4Q5ODDGDRABZV` |
| Escrowed asset (XLM SAC) | `CDLZFC3SYJYDZT7K67VZ75HPJVIEUVNIXF47ZG2FB2RMQQVU2HHGCYSC` |
| Protocol fee | 250 bps (2.5%) |

The console is deployed at
[orinex-console.vercel.app](https://orinex-console.vercel.app).

## Contributing

Read the [core contributing guide](core/contributing.md) for repository
conventions and pull request rules. Each repository tracks issues on GitHub:

- [orinex-core issues](https://github.com/Orinex-Soroban/orinex-core/issues)
- [orinex-client issues](https://github.com/Orinex-Soroban/orinex-client/issues)
- [orinex-relay issues](https://github.com/Orinex-Soroban/orinex-relay/issues)
- [orinex-console issues](https://github.com/Orinex-Soroban/orinex-console/issues)
