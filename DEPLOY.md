# Deployment

## Sui testnet (persistent publication)

Package `0x3776395616da1574b8df8eb89f6dec800f1a51c4612f064a57405f23e7bacd44` (`amm::pool`), published with
`sui client publish --gas-budget 2000000000 --json Move` from the wallet
`0x7003bfe6b3a34f2cc9b1e5333a96b3d435b85ccd64b3ae524dd19d7ce070c696` (`SUI_CONFIG_DIR=~/.sui-testnet`, active env
`testnet`, chain id `4c78adac`). Recorded in `Move/Published.toml`.

The pool is `Pool<0x2::sui::SUI, 0x2::sui::SUI>`: the only coin type a fresh faucet wallet has, and an instance with
the same type on both sides still runs every code path (creation, swap) with the real bytecode and `u128` arithmetic.

| step | digest |
|---|---|
| publish | `C4BVHGbq5uGbQZPxsGrLnzo2DcuzEy4pETybRRtMZit8` |
| `create_pool<SUI, SUI>(0.05 SUI, 0.2 SUI, 30 bps)` — Pool `0xc3a1edfdecd0599f51c4bba11cb3bec67987a85935cbab197730baed3bf9f52d` (shared, initial version 1144450617), `LpShare` `0x18a459e3dead972b0a662fdedaf1669ef9c593fe38dbba0907900b37c016f9f7` | `2ANZC2yirdGv1qTqDPddZuPHRZjoV25jEhRLAhfF6kHE` |
| `swap_a_for_b<SUI, SUI>(pool, 0.025 SUI, min_out 0)` — output coin `0x6f1ece88b174f8b94bfb5cc7c23b962fb62e7e9cda2bef35337abb519f73fc26` | `Do1CJBTotLU3t281NsemmGrSERczzNfsgpw8DBfxA1fM` |

All three transactions: `status: success`.

```
PA=0x3776395616da1574b8df8eb89f6dec800f1a51c4612f064a57405f23e7bacd44
sui client ptb --split-coins gas [50000000, 200000000] --assign c \
  --move-call $PA::pool::create_pool '<0x2::sui::SUI,0x2::sui::SUI>' c.0 c.1 30 \
  --assign share --transfer-objects '[share]' @$ME --gas-budget 300000000
sui client ptb --split-coins gas [25000000] --assign d \
  --move-call $PA::pool::swap_a_for_b '<0x2::sui::SUI,0x2::sui::SUI>' @$POOL d.0 0 \
  --assign out --transfer-objects '[out]' @$ME --gas-budget 300000000
```

## Sui mainnet

Not deployed: needs a funded mainnet wallet (`SUI_CONFIG_DIR=~/.sui-mainnet`, active env `mainnet`), a second coin
type for a real `Pool<A, B>`, and the same `sui client publish --gas-budget 2000000000 --json Move`. The `UpgradeCap`
of the publication is the upgrade authority.
