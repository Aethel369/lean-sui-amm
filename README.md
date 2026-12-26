# lean-sui-amm

A constant-product AMM for two coin types on Sui: `Move/sources/pool.move` (`amm::pool`), its Move unit tests, and
the Lean proof of the swap formula's two bounds.

```
Move/sources/pool.move     amm::pool: Pool<A, B> (shared), LpShare<A, B> (owned), swap_a_for_b / swap_b_for_a,
                           create_pool / add_liquidity / remove_liquidity, amount_out
Move/tests/pool_tests.move 10 Move unit tests
Program.lean               swapOut (amount_out on Nat) and the theorems
Proof/Axioms.lean          #print axioms
```

## The pool

* `create_pool<A, B>(a: Coin<A>, b: Coin<B>, fee_bps, ctx): LpShare<A, B>` — both sides positive, `fee_bps ≤ 10000`;
  shares the `Pool`, returns `value(a)` shares (the "first liquidity" convention of the pool: shares start equal to
  the A side).
* `add_liquidity<A, B>(pool, a, b, ctx): LpShare<A, B>` — shares = `min(a_in * total_shares / reserve_a,
  b_in * total_shares / reserve_b)`, floor; refuses if that is 0.
* `remove_liquidity<A, B>(pool, share, min_a, min_b, ctx): (Coin<A>, Coin<B>)` — out = `share * reserve / total_shares`
  per side, floor, with slippage bounds; the share object is destroyed.
* `swap_a_for_b` / `swap_b_for_a(pool, input, min_out, ctx): Coin<...>` — adds the whole input to its reserve first and
  takes `amount_out` from the other.
* `amount_out(r_in, r_out, amount_in, fee_bps)` — `r_out * (amount_in * (10000 - fee)) / (r_in * 10000 + amount_in *
  (10000 - fee))`, floor, computed in `u128` with an overflow assertion.

`LpShare<A, B>` is an owned object (`key, store`), not a `Coin<LP>`: a generic type cannot be a one-time witness for
`sui::coin::create_currency`, so the pool counts its own `total_shares` and the share object carries its `amount`.

## Tests

```
export SUI_CONFIG_DIR=<a dir with an empty sui.keystore and a client.yaml>
sui move test --path Move
```

10 of 10 pass. The numbers in the tests are the formula's: `amount_out(1000, 4000, 100, 30) = 362`,
`amount_out(1000, 4000, 1, 30) = 3`, `amount_out(1000, 4000, 100, 0) = 363`,
`amount_out(1100, 3638, 100, 30) = 302`; a 100 A swap against 1000/4000 gives 362 B and reserve product 4001800 ≥
4000000; 200 B in against 1100/3638 gives 57 A; adding 100 A + 300 B to 1100/3638 mints `min(90, 82) = 82` shares,
and burning the first 1000 shares of 1082 takes 1109 A and 3639 B, leaving 91 / 299 with 82 shares. Refusal cases:
zero swap (1), slippage (3), fee > 10000 (2), empty side (1), remove below min (3).

## Lean

```
lake update && lake build
lake env lean Proof/Axioms.lean
```

`Program.swapOut` is `amount_out` on `Nat` and

* `Program.swapOut_lt`: with positive reserves the output is strictly below the reserve it comes from;
* `Program.swapOut_preserves_product`: `rIn * rOut ≤ (rIn + amountIn) * (rOut - out)` for any input and fee ≤ 10000.

Axioms: `propext` and `Quot.sound` (no `Classical.choice`).

## License

MIT.
