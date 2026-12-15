module

public import Elixir.Localize.Utils.MathLawsTest

@[expose] public section

/-!
Lemmas for the group "power of ten" of `Localize.Utils.MathLawsTest`.
`power_of_10/1` reads powers 0 to 326 from a tuple and computes larger ones
with `Integer.pow/2`, which squares the base and halves the exponent in
`Kernel.integer_pow/3`; `power_of_10_eval` shows both give ten to the power.
`power/2` on an integer and a non-negative integer power falls through
its `Decimal` clauses to `Integer.pow/2` (`power_nonneg`), the law's
`product/2` multiplies as many copies of the base (`product_eval`), and
`integer_pow_any` reads `Integer.pow/2` for any base.
-/

open Lynx
open Elixir.Localize.Utils.Math

namespace Elixir.Localize.Utils.MathLawsTest

set_option maxRecDepth 100000 in
set_option exponentiation.threshold 400 in
/-- The tuple `power_of_10/1` reads holds ten to each power from 0 to 326. Lynx names the literal by a hash of its value, so the name holds while the table does. -/
theorem table_literal :
    lynx_literal_6siscg5r = .tuple ((List.range 327).map (fun k => Term.integer ((10 : Int) ^ k))).toArray := by
  unfold lynx_literal_6siscg5r; rfl

/-- `elem/2` reads ten to the `k` at position `k + 1`. -/
theorem table_entry (k : Nat) (h : k < 327) :
    Erlang.erlang.«element/2» (.integer ((k : Int) + 1)) lynx_literal_6siscg5r = .ok (.integer (10 ^ k)) := by
  rw [table_literal]
  have one : (1 : Int) ≤ (k : Int) + 1 := by omega
  simp [Erlang.erlang.«element/2», one, h]

/-- Squaring the base doubles the exponent. -/
theorem sq_pow (b : Int) (n : Nat) : (b * b) ^ n = b ^ (2 * n) := by
  induction n with
  | zero => simp
  | succ n ih => rw [Int.pow_succ, ih, show 2 * (n + 1) = 2 * n + 1 + 1 by omega, Int.pow_succ, Int.pow_succ, Int.mul_assoc]

/-- `Kernel.integer_pow/3` multiplies the accumulator by the base raised to the exponent, squaring the base and halving the exponent at each step. -/
theorem integer_pow_eval (e : Nat) : ∀ b a : Int,
    Elixir.Kernel.«integer_pow/3» (.integer b) (.integer a) (.integer e) =
      .ok (.integer (if e = 0 then 1 else a * b ^ e)) := by
  induction e using Nat.strongRecOn with
  | _ e ih =>
    intro b a
    rw [Elixir.Kernel.«integer_pow/3».eq_def]
    rcases Nat.lt_or_ge e 2 with small | big
    · rcases (by omega : e = 0 ∨ e = 1) with rfl | rfl
      · simp
      · simp only [Erlang.erlang.«*/2», Int.pow_one, Int.mul_comm]; simp
    · generalize hn : (e : Int) = n
      split
      · rename_i heq; simp at heq; omega
      · rename_i heq; simp at heq; omega
      · have ih2 := ih (e / 2) (by omega)
        have hhalf : (e : Int) >>> 1 = ((e / 2 : Nat) : Int) := by
          rw [Int.shiftRight_eq_div_pow]; omega
        subst hn
        have band_eval : Erlang.erlang.«band/2» (.integer (e : Int)) (.integer 1) = .ok (.integer ((e % 2 : Nat) : Int)) := by
          simp [Erlang.erlang.«band/2», Nat.and_one_is_mod]
        have bsr_eval : Erlang.erlang.«bsr/2» (.integer (e : Int)) (.integer 1) = .ok (.integer ((e / 2 : Nat) : Int)) := by
          simp only [Erlang.erlang.«bsr/2»]; rw [hhalf]
        have ih3 : ∀ b a : Int, Elixir.Kernel.«integer_pow/3» (.integer b) (.integer a) (.integer ((e : Int) / 2)) =
            .ok (.integer (a * b ^ (e / 2))) := by
          intro b a
          have := ih2 b a
          have nz : ¬ e / 2 = 0 := by omega
          simp only [nz, ↓reduceIte] at this
          simpa using this
        have ne : e ≠ 0 := by omega
        rcases Nat.mod_two_eq_zero_or_one e with ev | od
        · have hm : (e : Int) % 2 = 0 := by omega
          simp [band_eval, bsr_eval, Erlang.erlang.«==/2», hm, ih3, ne, sq_pow]
          congr 2; omega
        · have hm : ¬ (e : Int) % 2 = 0 := by omega
          simp [band_eval, bsr_eval, Erlang.erlang.«==/2», hm, ih3, ne, sq_pow]
          rw [Int.mul_assoc, ← Int.pow_succ', show 2 * (e / 2) + 1 = e by omega]

/-- The law's `ten_to/1` is ten to the power. -/
theorem ten_to_power (k : Nat) : «ten_to/1» (.integer k) =
    .ok (.integer ((10 : Int) ^ k)) := by
  induction k with
  | zero => rw [«ten_to/1».eq_def]; simp [Erlang.erlang.«>/2»]
  | succ k ih =>
    have hgt : compare ((k : Int) + 1) 0 = Ordering.gt := Int.compare_eq_gt.mpr (by omega)
    rw [«ten_to/1».eq_def]
    simp [Erlang.erlang.«>/2», hgt, ih, Int.pow_succ']

/-- `Integer.pow/2` raises ten to a positive power. -/
theorem integer_pow_ten (k : Nat) (nz : k ≠ 0) :
    Elixir.Integer.«pow/2» (.integer 10) (.integer k) = .ok (.integer ((10 : Int) ^ k)) := by
  have hpow := integer_pow_eval k 10 1
  simp only [nz, ↓reduceIte, Int.one_mul] at hpow
  have hge : compare (k : Int) 0 = .gt := Int.compare_eq_gt.mpr (by omega)
  simp [Elixir.Integer.«pow/2», Elixir.Kernel.«**/2», Lynx.Except.andAlso, Erlang.erlang.«is_integer/1»,
    Erlang.erlang.«>=/2», Erlang.erlang.«</2», hge, hpow]

/-- `power_of_10/1` is ten to every non-negative power, from the table up to 326 and from `Integer.pow/2` past it. -/
theorem power_of_10_eval (k : Nat) : «power_of_10/1» (.integer k) = .ok (.integer ((10 : Int) ^ k)) := by
  rw [«power_of_10/1».eq_def]
  rcases Nat.lt_or_ge k 327 with small | big
  · have hle : (compare (k : Int) 326).isLE = true := by
      by_cases lt : (k : Int) < 326
      · rw [Int.compare_eq_lt.mpr lt]; rfl
      · rw [Int.compare_eq_eq.mpr (by omega)]; rfl
    have hge : (compare (k : Int) 0).isGE = true := by
      by_cases lt : 0 < (k : Int)
      · rw [Int.compare_eq_gt.mpr lt]; rfl
      · rw [Int.compare_eq_eq.mpr (by omega)]; rfl
    simp [Lynx.Except.andAlso, Erlang.erlang.«is_integer/1», Erlang.erlang.«>=/2», Erlang.erlang.«=</2»,
      hle, hge, table_entry k small]
  · have hgt : compare (k : Int) 326 = .gt := Int.compare_eq_gt.mpr (by omega)
    have hge : compare (k : Int) 0 = .gt := Int.compare_eq_gt.mpr (by omega)
    simp [Lynx.Except.andAlso, Erlang.erlang.«is_integer/1», Erlang.erlang.«>=/2», Erlang.erlang.«=</2»,
      Erlang.erlang.«>/2», hgt, hge, integer_pow_ten k (by omega)]

/-- `Integer.pow/2` raises any integer to a non-negative power. -/
theorem integer_pow_any (b : Int) (k : Nat) :
    Elixir.Integer.«pow/2» (.integer b) (.integer k) = .ok (.integer (b ^ k)) := by
  have hpow := integer_pow_eval k b 1
  by_cases nz : k = 0
  · subst nz
    simp at hpow
    simp [Elixir.Integer.«pow/2», Elixir.Kernel.«**/2», Lynx.Except.andAlso, Erlang.erlang.«is_integer/1»,
      Erlang.erlang.«>=/2», Erlang.erlang.«</2», hpow]
  · simp only [nz, ↓reduceIte, Int.one_mul] at hpow
    have hge : compare (k : Int) 0 = .gt := Int.compare_eq_gt.mpr (by omega)
    simp [Elixir.Integer.«pow/2», Elixir.Kernel.«**/2», Lynx.Except.andAlso, Erlang.erlang.«is_integer/1»,
      Erlang.erlang.«>=/2», Erlang.erlang.«</2», hge, hpow]

/-- The law's `product/2` multiplies `k` copies of the base. -/
theorem product_eval (b : Int) (k : Nat) : «product/2» (.integer b) (.integer k) = .ok (.integer (b ^ k)) := by
  induction k with
  | zero => rw [«product/2».eq_def]; simp [Erlang.erlang.«>/2»]
  | succ k ih =>
    have hgt : compare ((k : Int) + 1) 0 = Ordering.gt := Int.compare_eq_gt.mpr (by omega)
    rw [«product/2».eq_def]
    simp [Erlang.erlang.«>/2», hgt, ih, Int.pow_succ']

theorem power_nonneg (b : Int) (k : Nat) :
    «power/2» (.integer b) (.integer k) = .ok (.integer (b ^ k)) := by
  have hge : (compare (k : Int) 0).isGE = true := by
    rcases Nat.eq_zero_or_pos k with h | h
    · subst h; rfl
    · rw [Int.compare_eq_gt.mpr (by omega)]; rfl
  rw [«power/2».eq_def]
  simp [hge, Term.getMapKeys, Erlang.erlang.«is_integer/1», Erlang.erlang.«>=/2», Lynx.Except.andAlso, Term.true,
    integer_pow_any]

end Elixir.Localize.Utils.MathLawsTest
