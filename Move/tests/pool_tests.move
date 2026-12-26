#[test_only]
module amm::pool_tests;

use amm::pool::{Self, LpShare, Pool};
use std::unit_test::assert_eq;
use sui::coin::{Self, Coin};
use sui::test_scenario;

public struct A has drop {}
public struct B has drop {}

const FEE: u64 = 30;

fun coin_a(s: &mut test_scenario::Scenario, value: u64): Coin<A> { coin::mint_for_testing<A>(value, s.ctx()) }
fun coin_b(s: &mut test_scenario::Scenario, value: u64): Coin<B> { coin::mint_for_testing<B>(value, s.ctx()) }

/// A fresh pool: 1000 A, 4000 B, 30 bps; the creator gets 1000 shares.
fun new_pool(s: &mut test_scenario::Scenario) {
    let share = pool::create_pool<A, B>(coin_a(s, 1000), coin_b(s, 4000), FEE, s.ctx());
    assert_eq!(pool::share_amount(&share), 1000);
    transfer::public_transfer(share, s.ctx().sender());
}

#[test]
fun create_pool_mints_initial_shares_and_shares_the_pool() {
    let mut s = test_scenario::begin(@0xA);
    new_pool(&mut s);
    s.next_tx(@0xB);
    let p = s.take_shared<Pool<A, B>>();
    assert_eq!(pool::reserve_a(&p), 1000);
    assert_eq!(pool::reserve_b(&p), 4000);
    assert_eq!(pool::total_shares(&p), 1000);
    assert_eq!(pool::fee_bps(&p), FEE);
    test_scenario::return_shared(p);
    s.end();
}

/// `amount_out` is the pure formula: 362, 3, 363 and 302 for the cases below.
#[test]
fun amount_out_is_the_constant_product_formula_with_fee() {
    assert_eq!(pool::amount_out(1000, 4000, 100, 30), 362);
    assert_eq!(pool::amount_out(1000, 4000, 1, 30), 3);
    assert_eq!(pool::amount_out(1000, 4000, 100, 0), 363);
    assert_eq!(pool::amount_out(1100, 3638, 100, 30), 302);
}

/// Swap 100 A into the pool: the caller gets 362 B, reserves become 1100 / 3638, and 1100 * 3638 = 4001800 >= 4000000.
#[test]
fun swap_a_for_b_moves_the_price_and_keeps_the_product() {
    let mut s = test_scenario::begin(@0xA);
    new_pool(&mut s);
    s.next_tx(@0xB);
    let mut p = s.take_shared<Pool<A, B>>();
    let out = pool::swap_a_for_b<A, B>(&mut p, coin_a(&mut s, 100), 362, s.ctx());
    assert_eq!(out.value(), 362);
    assert_eq!(pool::reserve_a(&p), 1100);
    assert_eq!(pool::reserve_b(&p), 3638);
    assert!(pool::reserve_a(&p) * pool::reserve_b(&p) >= 1000 * 4000);
    coin::burn_for_testing(out);
    test_scenario::return_shared(p);
    s.end();
}

/// The other direction from 1100 / 3638: 200 B in, 57 A out, reserves 1157 / 3838.
#[test]
fun swap_b_for_a_is_the_mirror_image() {
    let mut s = test_scenario::begin(@0xA);
    new_pool(&mut s);
    s.next_tx(@0xB);
    let mut p = s.take_shared<Pool<A, B>>();
    let out = pool::swap_a_for_b<A, B>(&mut p, coin_a(&mut s, 100), 0, s.ctx());
    coin::burn_for_testing(out);
    let back = pool::swap_b_for_a<A, B>(&mut p, coin_b(&mut s, 200), 57, s.ctx());
    assert_eq!(back.value(), 57);
    assert_eq!(pool::reserve_a(&p), 1100 - 57);
    assert_eq!(pool::reserve_b(&p), 3638 + 200);
    coin::burn_for_testing(back);
    test_scenario::return_shared(p);
    s.end();
}

/// Add liquidity to 1100 / 3638 with 100 A and 300 B: shares = min(90, 82) = 82; then burn the first 1000 shares:
/// out = floor(1000 * 1200 / 1082) = 1109 A and floor(1000 * 3938 / 1082) = 3639 B.
#[test]
fun add_and_remove_liquidity_follow_the_supply() {
    let mut s = test_scenario::begin(@0xA);
    new_pool(&mut s);
    s.next_tx(@0xB);
    let mut p = s.take_shared<Pool<A, B>>();
    let out = pool::swap_a_for_b<A, B>(&mut p, coin_a(&mut s, 100), 0, s.ctx());
    coin::burn_for_testing(out);
    let more = pool::add_liquidity<A, B>(&mut p, coin_a(&mut s, 100), coin_b(&mut s, 300), s.ctx());
    assert_eq!(pool::share_amount(&more), 82);
    assert_eq!(pool::total_shares(&p), 1082);
    assert_eq!(pool::reserve_a(&p), 1200);
    assert_eq!(pool::reserve_b(&p), 3938);
    transfer::public_transfer(more, @0xB);
    test_scenario::return_shared(p);
    s.next_tx(@0xA);
    let first = s.take_from_sender<LpShare<A, B>>();
    let mut p = s.take_shared<Pool<A, B>>();
    let (a_out, b_out) = pool::remove_liquidity<A, B>(&mut p, first, 1109, 3639, s.ctx());
    assert_eq!(a_out.value(), 1109);
    assert_eq!(b_out.value(), 3639);
    assert_eq!(pool::reserve_a(&p), 91);
    assert_eq!(pool::reserve_b(&p), 299);
    assert_eq!(pool::total_shares(&p), 82);
    coin::burn_for_testing(a_out);
    coin::burn_for_testing(b_out);
    test_scenario::return_shared(p);
    s.end();
}

#[test, expected_failure(abort_code = 1, location = amm::pool)]
fun a_zero_swap_aborts() {
    let mut s = test_scenario::begin(@0xA);
    new_pool(&mut s);
    s.next_tx(@0xB);
    let mut p = s.take_shared<Pool<A, B>>();
    let out = pool::swap_a_for_b<A, B>(&mut p, coin_a(&mut s, 0), 0, s.ctx());
    coin::burn_for_testing(out);
    abort
}

#[test, expected_failure(abort_code = 3, location = amm::pool)]
fun slippage_is_refused() {
    let mut s = test_scenario::begin(@0xA);
    new_pool(&mut s);
    s.next_tx(@0xB);
    let mut p = s.take_shared<Pool<A, B>>();
    let out = pool::swap_a_for_b<A, B>(&mut p, coin_a(&mut s, 100), 363, s.ctx());
    coin::burn_for_testing(out);
    abort
}

#[test, expected_failure(abort_code = 2, location = amm::pool)]
fun a_fee_above_10000_bps_aborts() {
    let mut s = test_scenario::begin(@0xA);
    let share = pool::create_pool<A, B>(coin_a(&mut s, 1000), coin_b(&mut s, 4000), 10_001, s.ctx());
    transfer::public_transfer(share, @0xA);
    abort
}

#[test, expected_failure(abort_code = 1, location = amm::pool)]
fun liquidity_with_one_empty_side_aborts() {
    let mut s = test_scenario::begin(@0xA);
    new_pool(&mut s);
    s.next_tx(@0xB);
    let mut p = s.take_shared<Pool<A, B>>();
    let more = pool::add_liquidity<A, B>(&mut p, coin_a(&mut s, 100), coin_b(&mut s, 0), s.ctx());
    transfer::public_transfer(more, @0xB);
    abort
}

#[test, expected_failure(abort_code = 3, location = amm::pool)]
fun removing_liquidity_below_min_aborts() {
    let mut s = test_scenario::begin(@0xA);
    new_pool(&mut s);
    s.next_tx(@0xA);
    let first = s.take_from_sender<LpShare<A, B>>();
    let mut p = s.take_shared<Pool<A, B>>();
    let (a_out, b_out) = pool::remove_liquidity<A, B>(&mut p, first, 1001, 0, s.ctx());
    coin::burn_for_testing(a_out);
    coin::burn_for_testing(b_out);
    abort
}
