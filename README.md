# Null Wallet

[![CI](https://github.com/marcuscodewriter/null-wallet/actions/workflows/ci.yml/badge.svg)](https://github.com/marcuscodewriter/null-wallet/actions/workflows/ci.yml)

A self-custodial Solana wallet for iOS and Android, built with Flutter. Besides the usual send/receive/swap, it keeps a **private balance** for each token using Light Protocol's ZK-compressed token accounts, and it ships a dApp browser that injects a Wallet Standard provider so Solana sites can connect to it like a browser extension.

<p align="center">
  <img src="screenshots/iphone-final/1.png" width="220">
  <img src="screenshots/iphone-final/2.png" width="220">
  <img src="screenshots/iphone-final/3.png" width="220">
</p>
<p align="center">
  <img src="screenshots/iphone-final/4.png" width="220">
  <img src="screenshots/iphone-final/5.png" width="220">
  <img src="screenshots/iphone-final/6.png" width="220">
</p>

## Features

- **HD wallets**: BIP-39 mnemonics derived on `m/44'/501'/0'/0'` (Phantom-compatible), multiple wallets, keys in the iOS Keychain / Android Keystore via `flutter_secure_storage`, and Face ID / fingerprint unlock.
- **Public and private balances**: tokens can be moved between a normal SPL account and a ZK-compressed account (Light Protocol). The compression transactions are built by a small JavaScript bundle (`js_src/`) running in a headless WebView, because the Light SDK only exists for JS.
- **dApp browser**: an in-app browser that injects a provider supporting `connect`, `signTransaction`, `signAllTransactions` and `signMessage`. Every request is simulated before the approval sheet appears, so the user sees balance changes rather than raw bytes.
- **WalletConnect** (Reown WalletKit) for desktop dApps.
- **Swaps** through Jupiter, cross-chain swaps through a bridge API, and a token burner for closing out dust.
- **Portfolio**: live prices, token detail pages with charts, a watchlist, and transaction history with parsed balance changes.
- **Local analytics**: app events go to an on-device SQLite database (Drift) with an in-app viewer, and nothing leaves the phone unless an analytics URL is configured.

## Architecture

```
lib/
  config/     env (compile-time --dart-define), theme, constants
  services/   Solana RPC + signing, Jupiter, bridge, WalletConnect,
              JS bridge for Light Protocol, biometrics, analytics, rate limiting
  screens/    one file per screen
  widgets/    shared UI (glass cards, animated buttons, token rows)
  data/       Drift database for analytics
js_src/       webpack bundle for compressed-token transactions (runs in a WebView)
server/       Express service that builds shield/reveal transactions (what PRIVACY_API_URL points at)
test/         unit tests
```

State lives in a single `AppStateProvider` (Provider). RPC calls go through Helius with request rate limiting and a cached recent blockhash; the WebSocket subscription refreshes balances when the wallet's accounts change.

More detail: [dApp connection and signing flow](docs/wallet-connection.md), [iOS setup](docs/ios-setup.md).

## Running it

Requires Flutter 3.41+.

```bash
flutter pub get
cp .env.example .env   # add a Helius API key at minimum
flutter run --dart-define-from-file=.env
```

Keys are compiled in with `--dart-define`, never read from a bundled file. `PRIVACY_API_URL` and `BRIDGE_API_URL` point at the backend services for private transfers and cross-chain swaps; without them, those two features are unavailable and everything else works.

To rebuild the JavaScript bundle after changing `js_src/`:

```bash
cd js_src && npm ci && npx webpack
```

## Checks

```bash
flutter analyze
flutter test
```

## License

All rights reserved. The source is published for review; it isn't licensed for redistribution.
