import Kit

/-!
# The constant-product pool, in Lean

`Move/sources/pool.move` is `amm::pool`. Its swap output is the pure function `amount_out`:

```
out = r_out * (amount_in * (10000 - fee_bps)) / (r_in * 10000 + amount_in * (10000 - fee_bps))
```

with integer division (floor). `swapOut` below is the same function on `Nat`, and the two theorems say what the pool
relies on for a swap: the output is strictly less than the reserve it comes from, and the product of the reserves does
not decrease.
-/

namespace Program

/-- `amm::pool::amount_out` on `Nat`: the constant-product swap output with a fee in basis points, floored. -/
def swapOut (rIn rOut amountIn feeBps : Nat) : Nat :=
  rOut * (amountIn * (10000 - feeBps)) / (rIn * 10000 + amountIn * (10000 - feeBps))

/-- The swap never takes the whole reserve: with a positive reserve the output is strictly below `rOut`. -/
theorem swapOut_lt {rIn rOut : Nat} (hri : 0 < rIn) (hro : 0 < rOut) (amountIn feeBps : Nat) :
    swapOut rIn rOut amountIn feeBps < rOut := by
  unfold swapOut
  have hpos : 0 < rIn * 10000 := Nat.mul_pos hri (Nat.zero_lt_succ 9999)
  have hden : 0 < rIn * 10000 + amountIn * (10000 - feeBps) :=
    Nat.lt_of_lt_of_le hpos (Nat.le_add_right _ _)
  rw [Nat.div_lt_iff_lt_mul hden]
  have hlt : amountIn * (10000 - feeBps) < rIn * 10000 + amountIn * (10000 - feeBps) :=
    Nat.lt_add_of_pos_left (n := amountIn * (10000 - feeBps)) hpos
  exact Nat.mul_lt_mul_of_pos_left hlt hro

/-- After a swap the product of the reserves does not decrease:
`rIn * rOut ≤ (rIn + amountIn) * (rOut - out)` for any `amountIn` and a fee of at most 10000 bps. -/
theorem swapOut_preserves_product {rIn : Nat} (hri : 0 < rIn) {feeBps : Nat} (hfee : feeBps ≤ 10000)
    (rOut amountIn : Nat) :
    rIn * rOut ≤ (rIn + amountIn) * (rOut - swapOut rIn rOut amountIn feeBps) := by
  rcases Nat.eq_zero_or_pos rOut with hr0 | hro
  · subst hr0; simp
  obtain ⟨f, hf⟩ : ∃ f, f = 10000 - feeBps := ⟨_, rfl⟩
  obtain ⟨n, hn⟩ : ∃ n, n = amountIn * f := ⟨_, rfl⟩
  obtain ⟨d, hd⟩ : ∃ d, d = rIn * 10000 + n := ⟨_, rfl⟩
  obtain ⟨q, hq⟩ : ∃ q, q = rOut * n / d := ⟨_, rfl⟩
  have hf' : f ≤ 10000 := by omega
  have hpos : 0 < rIn * 10000 := Nat.mul_pos hri (Nat.zero_lt_succ 9999)
  have hdpos : 0 < d := by omega
  have hnd : n < d := by rw [hd]; exact Nat.lt_add_of_pos_left (n := n) hpos
  have hout : swapOut rIn rOut amountIn feeBps = q := by
    unfold swapOut; rw [← hf, ← hn, ← hd, ← hq]
  rw [hout]
  have hq_lt : q < rOut := by
    rw [hq, Nat.div_lt_iff_lt_mul hdpos]
    simpa [Nat.mul_comm] using Nat.mul_lt_mul_of_pos_left hnd hro
  have hq_mul : q * d ≤ rOut * n := by rw [hq]; exact Nat.div_mul_le_self _ _
  -- the leave of rOut, times d, is at least rOut * (rIn * 10000)
  have hkey : rOut * (rIn * 10000) ≤ (rOut - q) * d := by
    have hsub : (rOut - q) * d = rOut * d - q * d := Nat.sub_mul _ _ _
    have h1 : rOut * d - rOut * n ≤ rOut * d - q * d := Nat.sub_le_sub_left hq_mul _
    have h2 : rOut * d - rOut * n = rOut * (rIn * 10000) := by
      rw [← Nat.mul_sub]; congr 1; omega
    omega
  -- rIn * d ≤ (rIn + amountIn) * (rIn * 10000)
  have h5 : rIn * d ≤ (rIn + amountIn) * (rIn * 10000) := by
    have h6 : rIn * n = rIn * amountIn * f := by rw [hn]; ac_rfl
    have h7 : rIn * amountIn * f ≤ rIn * amountIn * 10000 := Nat.mul_le_mul_left _ hf'
    have h8 : rIn * d = rIn * (rIn * 10000) + rIn * amountIn * f := by
      rw [hd, Nat.mul_add, h6]
    have h9 : (rIn + amountIn) * (rIn * 10000) = rIn * (rIn * 10000) + rIn * amountIn * 10000 := by
      rw [Nat.add_mul]; congr 1; ac_rfl
    omega
  have h10 : rIn * rOut * d ≤ rOut * ((rIn + amountIn) * (rIn * 10000)) := by
    have h := Nat.mul_le_mul_left rOut h5
    have e1 : rOut * (rIn * d) = rIn * rOut * d := by ac_rfl
    omega
  have h11 : rOut * ((rIn + amountIn) * (rIn * 10000)) ≤ (rIn + amountIn) * ((rOut - q) * d) := by
    have h := Nat.mul_le_mul_left (rIn + amountIn) hkey
    have e : (rIn + amountIn) * (rOut * (rIn * 10000)) = rOut * ((rIn + amountIn) * (rIn * 10000)) := by
      ac_rfl
    omega
  have h13 : rIn * rOut * d ≤ ((rIn + amountIn) * (rOut - q)) * d := by
    have e : (rIn + amountIn) * ((rOut - q) * d) = ((rIn + amountIn) * (rOut - q)) * d := by
      rw [Nat.mul_assoc]
    omega
  exact Nat.le_of_mul_le_mul_right h13 hdpos

end Program
