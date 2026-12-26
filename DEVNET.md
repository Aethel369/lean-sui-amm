# Devnet run

Wallet: a fresh ed25519 address in its own config dir (`SUI_CONFIG_DIR=~/.sui-devnet`), funded from the devnet
faucet. Package published with `sui client test-publish --build-env testnet Move --gas-budget 2000000000`.

The pool on devnet is `Pool<0x2::sui::SUI, 0x2::sui::SUI>`: the only coin type available to a fresh devnet wallet is
SUI, and an instance with the same type on both sides still runs every code path (creation, liquidity, swap) with
the real bytecode and the real `u128` arithmetic.

| step | digest |
|---|---|
| publish — package `0xa09057f1422b630f8c72b29d3cbca45af432aa243c3ea61bdcefac9cf3cdce3b` | `EhRkA4TgYYuvrW2ErFuU3TFd8XkrCFDsiY7YgtRgyyUU` |
| `create_pool<SUI, SUI>(0.1 SUI, 0.4 SUI, 30 bps)` — Pool `0xdd8db82f7c0b1026ffbad7409b174b885330128084f5a7e083ad5f60cdd04961` (shared, initial version 8054992), initial `LpShare` `0xa6497762d8520f94aa80a6b04b0619004a69463632c78c5a7efd62855f58b507` | `9Btmi25wgksRFx9ieYtcN82g1eJo9BwycwtuJApnde1F` |
| `add_liquidity<SUI, SUI>(pool, 0.1 SUI, 0.4 SUI)` — new `LpShare` `0x28b3b3cdb33cba2e9a63c07ac29e857b058fd96b3e5e1266086fa565aeef8f01` | `2UUWaqSqw9jHnSS2cZCKcrSdgEt75sjDZPWCso1dNrvZ` |
| `swap_a_for_b<SUI, SUI>(pool, 0.05 SUI, min_out 0)` — output coin `0x616a9620a5567322a47eb1a23ebc5d5b6a57d8ca4872a7df94a999e7a6a888d7` | `4kNoxNQMAdbBWZcxMaFiWvHKnF1mBuEmL11aoSWzhCH3` |

Commands:

```
PA=0xa09057f1422b630f8c72b29d3cbca45af432aa243c3ea61bdcefac9cf3cdce3b
sui client ptb --split-coins gas [100000000, 400000000] --assign c \
  --move-call $PA::pool::create_pool '<0x2::sui::SUI,0x2::sui::SUI>' c.0 c.1 30 \
  --assign share --transfer-objects '[share]' @$ME --gas-budget 400000000
sui client ptb --split-coins gas [100000000, 400000000] --assign c \
  --move-call $PA::pool::add_liquidity '<0x2::sui::SUI,0x2::sui::SUI>' @$POOL c.0 c.1 \
  --assign s2 --transfer-objects '[s2]' @$ME --gas-budget 400000000
sui client ptb --split-coins gas [50000000] --assign d \
  --move-call $PA::pool::swap_a_for_b '<0x2::sui::SUI,0x2::sui::SUI>' @$POOL d.0 0 \
  --assign out --transfer-objects '[out]' @$ME --gas-budget 400000000
```

All four transactions: `status: success`. The `LpShare` returned by `create_pool` and `add_liquidity` and the
`Coin` returned by `swap_a_for_b` are returned to the caller and transferred in the same PTB.
