/// A constant-product pool for two coin types. The LP position is an owned object `LpShare<A, B>`; the pool counts
/// the shares it has issued (`total_shares`).
///
/// Invariant: `reserve_a * reserve_b` never decreases across `swap_a_for_b`, `swap_b_for_a`, `add_liquidity` and
/// `remove_liquidity` (integer floor on every output and every minted share). `amount_out` is the pure formula;
/// `lean-sui-amm/Program.lean` proves its two bounds in Lean.
module amm::pool;

use sui::balance::Balance;
use sui::coin::{Self, Coin};
use sui::event;

const MAX_FEE_BPS: u64 = 10_000;
const MAX_U64: u128 = 18446744073709551615;

const EZeroAmount: u64 = 1;
const EBadFee: u64 = 2;
const ESlippage: u64 = 3;
const EOverflow: u64 = 4;
const ELpZero: u64 = 5;
const EEmptyPool: u64 = 6;

/// A liquidity position in a pool over `A` and `B`: the number of shares it stands for.
public struct LpShare<phantom A, phantom B> has key, store {
    id: UID,
    amount: u64,
}

public struct Pool<phantom A, phantom B> has key {
    id: UID,
    reserve_a: Balance<A>,
    reserve_b: Balance<B>,
    total_shares: u64,
    fee_bps: u64,
}

public struct PoolCreated has copy, drop {
    pool_id: ID,
    fee_bps: u64,
    reserve_a: u64,
    reserve_b: u64,
}

public struct Swapped has copy, drop {
    pool_id: ID,
    amount_in: u64,
    amount_out: u64,
    reserve_a: u64,
    reserve_b: u64,
}

public struct LiquidityAdded has copy, drop {
    pool_id: ID,
    shares: u64,
    reserve_a: u64,
    reserve_b: u64,
}

public struct LiquidityRemoved has copy, drop {
    pool_id: ID,
    shares: u64,
    amount_a: u64,
    amount_b: u64,
}

// ------------------------------------------------------------------ creation and liquidity

/// Create the pool with the first liquidity (`a` and `b` must both be positive) and return the initial `LpShare` of
/// `value(a)` shares. The pool is shared.
public fun create_pool<A, B>(
    a: Coin<A>,
    b: Coin<B>,
    fee_bps: u64,
    ctx: &mut TxContext,
): LpShare<A, B> {
    assert!(fee_bps <= MAX_FEE_BPS, EBadFee);
    let va = a.value();
    let vb = b.value();
    assert!(va > 0 && vb > 0, EZeroAmount);
    let pool = Pool<A, B> {
        id: object::new(ctx),
        reserve_a: a.into_balance(),
        reserve_b: b.into_balance(),
        total_shares: va,
        fee_bps,
    };
    event::emit(PoolCreated { pool_id: object::id(&pool), fee_bps, reserve_a: va, reserve_b: vb });
    transfer::share_object(pool);
    LpShare<A, B> { id: object::new(ctx), amount: va }
}

/// Add both sides; the shares minted are `min(a_in * total_shares / reserve_a, b_in * total_shares / reserve_b)`
/// (floor), returned as a new `LpShare`.
public fun add_liquidity<A, B>(
    pool: &mut Pool<A, B>,
    a: Coin<A>,
    b: Coin<B>,
    ctx: &mut TxContext,
): LpShare<A, B> {
    let va = a.value();
    let vb = b.value();
    assert!(va > 0 && vb > 0, EZeroAmount);
    let ra = pool.reserve_a.value();
    let rb = pool.reserve_b.value();
    assert!(ra > 0 && rb > 0, EEmptyPool);
    let supply = pool.total_shares;
    let by_a = mul_div(va, supply, ra);
    let by_b = mul_div(vb, supply, rb);
    let shares = if (by_a < by_b) { by_a } else { by_b };
    assert!(shares > 0, ELpZero);
    pool.reserve_a.join(a.into_balance());
    pool.reserve_b.join(b.into_balance());
    pool.total_shares = total_shares_add(supply, shares);
    event::emit(LiquidityAdded {
        pool_id: object::id(pool),
        shares,
        reserve_a: pool.reserve_a.value(),
        reserve_b: pool.reserve_b.value(),
    });
    LpShare<A, B> { id: object::new(ctx), amount: shares }
}

/// Burn `share` and take out both sides in the pool's proportion (floor). The caller may then transfer the coins.
public fun remove_liquidity<A, B>(
    pool: &mut Pool<A, B>,
    share: LpShare<A, B>,
    min_a: u64,
    min_b: u64,
    ctx: &mut TxContext,
): (Coin<A>, Coin<B>) {
    let l = share.amount;
    assert!(l > 0, EZeroAmount);
    let supply = pool.total_shares;
    let ra = pool.reserve_a.value();
    let rb = pool.reserve_b.value();
    let out_a = mul_div(l, ra, supply);
    let out_b = mul_div(l, rb, supply);
    assert!(out_a >= min_a && out_b >= min_b, ESlippage);
    pool.total_shares = supply - l;
    let LpShare<A, B> { id, amount: _ } = share;
    id.delete();
    event::emit(LiquidityRemoved { pool_id: object::id(pool), shares: l, amount_a: out_a, amount_b: out_b });
    (coin::take(&mut pool.reserve_a, out_a, ctx), coin::take(&mut pool.reserve_b, out_b, ctx))
}

// ------------------------------------------------------------------ swaps

public fun swap_a_for_b<A, B>(
    pool: &mut Pool<A, B>,
    input: Coin<A>,
    min_out: u64,
    ctx: &mut TxContext,
): Coin<B> {
    let amount_in = input.value();
    assert!(amount_in > 0, EZeroAmount);
    let ra = pool.reserve_a.value();
    let rb = pool.reserve_b.value();
    assert!(ra > 0 && rb > 0, EEmptyPool);
    let out_amount = amount_out(ra, rb, amount_in, pool.fee_bps);
    assert!(out_amount >= min_out, ESlippage);
    pool.reserve_a.join(input.into_balance());
    let out = coin::take(&mut pool.reserve_b, out_amount, ctx);
    event::emit(Swapped {
        pool_id: object::id(pool),
        amount_in,
        amount_out: out_amount,
        reserve_a: pool.reserve_a.value(),
        reserve_b: pool.reserve_b.value(),
    });
    out
}

public fun swap_b_for_a<A, B>(
    pool: &mut Pool<A, B>,
    input: Coin<B>,
    min_out: u64,
    ctx: &mut TxContext,
): Coin<A> {
    let amount_in = input.value();
    assert!(amount_in > 0, EZeroAmount);
    let ra = pool.reserve_a.value();
    let rb = pool.reserve_b.value();
    assert!(ra > 0 && rb > 0, EEmptyPool);
    let out_amount = amount_out(rb, ra, amount_in, pool.fee_bps);
    assert!(out_amount >= min_out, ESlippage);
    pool.reserve_b.join(input.into_balance());
    let out = coin::take(&mut pool.reserve_a, out_amount, ctx);
    event::emit(Swapped {
        pool_id: object::id(pool),
        amount_in,
        amount_out: out_amount,
        reserve_a: pool.reserve_a.value(),
        reserve_b: pool.reserve_b.value(),
    });
    out
}

/// `r_out * (amount_in * (10000 - fee_bps)) / (r_in * 10000 + amount_in * (10000 - fee_bps))`, floor, in `u128`.
public fun amount_out(r_in: u64, r_out: u64, amount_in: u64, fee_bps: u64): u64 {
    assert!(fee_bps <= MAX_FEE_BPS, EBadFee);
    assert!(r_in > 0, EEmptyPool);
    let fee = MAX_FEE_BPS - fee_bps;
    let num = (amount_in as u128) * (fee as u128);
    let den = (r_in as u128) * (MAX_FEE_BPS as u128) + num;
    let out = (r_out as u128) * num / den;
    assert!(out <= MAX_U64, EOverflow);
    (out as u64)
}

// ------------------------------------------------------------------ views

public fun reserve_a<A, B>(pool: &Pool<A, B>): u64 { pool.reserve_a.value() }
public fun reserve_b<A, B>(pool: &Pool<A, B>): u64 { pool.reserve_b.value() }
public fun fee_bps<A, B>(pool: &Pool<A, B>): u64 { pool.fee_bps }
public fun total_shares<A, B>(pool: &Pool<A, B>): u64 { pool.total_shares }
public fun share_amount<A, B>(share: &LpShare<A, B>): u64 { share.amount }
// ------------------------------------------------------------------ helpers

fun total_shares_add(a: u64, b: u64): u64 {
    let s = (a as u128) + (b as u128);
    assert!(s <= MAX_U64, EOverflow);
    (s as u64)
}

fun mul_div(x: u64, y: u64, d: u64): u64 {
    assert!(d > 0, ELpZero);
    let p = (x as u128) * (y as u128);
    let q = p / (d as u128);
    assert!(q <= MAX_U64, EOverflow);
    (q as u64)
}
