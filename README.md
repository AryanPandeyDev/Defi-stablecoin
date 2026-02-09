# foundry-defi-stablecoin

Minimal overcollateralized stablecoin system built with Foundry.

This repo contains:
- A stablecoin token (`DecentralizedStableCoin`, `DSC`) that can only be minted/burned by the engine.
- A core engine (`DSCEngine`) that manages collateral deposits, minting/burning, redemptions, and liquidations.
- A small oracle safety library (`OracleLib`) that reverts on stale Chainlink prices (protocol “freezes” if data is stale).

## Contracts

- `src/DecentralizedStableCoin.sol`: ERC20 + burnable; `onlyOwner` can `mint()` and `burn()` (owner should be `DSCEngine`).
- `src/DSCEngine.sol`: collateral accounting + health factor enforcement + liquidations.
- `src/libraries/OracleLib.sol`: Chainlink staleness checks used by `DSCEngine`.

## Quickstart

Install dependencies (submodules) if needed:

```bash
git submodule update --init --recursive
```

Build:

```bash
forge build
```

Run unit tests:

```bash
forge test --match-path test/unit/*
```

Run invariant/fuzz tests:

```bash
forge test --match-path test/fuzz/* -vv
```

Format:

```bash
forge fmt
```

## Deploy

The deployment flow is:
- `script/DeployDSC.s.sol` constructs `DecentralizedStableCoin` and `DSCEngine` and transfers ownership of `DSC` to the engine.
- `script/HelperConfig.s.sol` selects network config:
  - Local/anvil: deploys mocks (ERC20 + MockV3Aggregator feeds).
  - Sepolia: uses hardcoded token/feed addresses and reads `PRIVATE_KEY` from env.

Example (local/anvil):

```bash
anvil
forge script script/DeployDSC.s.sol:DeployDSC --rpc-url http://127.0.0.1:8545 --broadcast
```

Example (Sepolia):

```bash
export PRIVATE_KEY=...
forge script script/DeployDSC.s.sol:DeployDSC --rpc-url $SEPOLIA_RPC_URL --broadcast
```

## Security

This code is for learning/experimentation and has not been audited. Do not use in production.
