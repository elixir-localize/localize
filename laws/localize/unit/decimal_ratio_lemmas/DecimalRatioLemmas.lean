module

public import Elixir.Localize.Unit.ExactLawsTest

@[expose] public section

/-!
Lemmas for the group "decimal ratio" of `Localize.Unit.ExactLawsTest`. `Decimal.new/3` builds the struct, `from_number/1` reads its fields, and `Integer.pow/2` is `Kernel.integer_pow/3`, which squares the base and halves the exponent. The comparison and power lemmas are copies of those in `decimal_round_lemmas`, which a postlude of another test module cannot import.
-/

open Lynx

namespace Elixir.Localize.Unit.ExactLawsTest

theorem isGE_decide (a b : Int) : (compare a b).isGE = decide (b ≤ a) := by
  by_cases h : a < b
  · rw [Int.compare_eq_lt.mpr h]; simp; omega
  · by_cases h2 : a = b
    · subst h2; rw [Int.compare_eq_eq.mpr rfl]; simp
    · rw [Int.compare_eq_gt.mpr (by omega)]; simp; omega

theorem gt_decide (a b : Int) : (compare a b = .gt) = (b < a) := by
  by_cases h : b < a
  · simp [Int.compare_eq_gt.mpr h, h]
  · simp [h]; intro hc; exact h (Int.compare_eq_gt.mp hc)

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

theorem pow_ten (k : Nat) :
    Elixir.Integer.«pow/2» (.integer 10) (.integer k) = .ok (.integer ((10 : Int) ^ k)) := by
  have hpow := integer_pow_eval k 10 1
  have hk : (if k = 0 then (1 : Int) else 1 * 10 ^ k) = 10 ^ k := by split <;> simp_all
  rw [hk] at hpow
  have hnlt : ¬ compare (k : Int) 0 = .lt := fun h => by have := Int.compare_eq_lt.mp h; omega
  have hge : (compare (k : Int) 0).isGE = true := by rw [isGE_decide]; simp
  simp [Elixir.Integer.«pow/2», Elixir.Kernel.«**/2», Lynx.Except.andAlso, Erlang.erlang.«is_integer/1»,
    Erlang.erlang.«>=/2», Erlang.erlang.«</2», hge, hnlt, hpow]

def decimalMap (s c e : Int) : Term :=
  .map [(.atom "__struct__", .atom "Elixir.Decimal"), (.atom "sign", .integer s),
    (.atom "coef", .integer c), (.atom "exp", .integer e)]

theorem decimal_new_eval (s c e : Int) (hs : s = 1 ∨ s = -1) (hc : 0 ≤ c) :
    Elixir.Decimal.«new/3» (.integer s) (.integer c) (.integer e) = .ok (decimalMap s c e) := by
  rcases hs with rfl | rfl <;>
    simp [Elixir.Decimal.«new/3», decimalMap, Lynx.Except.guard, Lynx.Except.tryWith, Lynx.Except.andAlso,
      Lynx.Except.orElse, Lynx.Term.isMember, Erlang.erlang.«is_integer/1», isGE_decide, hc]

/-- `from_number/1` on a finite `Decimal` whose exponent is within 20000 either way. -/

theorem from_number_decimal (s c e : Int) (lo : -20000 ≤ e) (hi : e ≤ 20000) :
    Elixir.Localize.Unit.Conversion.Exact.«from_number/1» (decimalMap s c e) =
      .ok (.tuple #[.atom "ok",
        if c = 0 then .tuple #[.integer 0, .integer 1]
        else if e < 0 then .tuple #[.integer (s * c), .integer ((10 : Int) ^ (-e).toNat)]
        else .tuple #[.integer (s * c * (10 : Int) ^ e.toNat), .integer 1]]) := by
  rw [Elixir.Localize.Unit.Conversion.Exact.«from_number/1».eq_def]
  simp only [decimalMap, Lynx.Term.getMapKeys]
  by_cases c0 : c = 0
  · subst c0; simp
  · have notBig : ¬ (20000 : Int) < (e.natAbs : Int) := by omega
    have pe : ∀ k : Int, 0 ≤ k → Integer.«pow/2» (Term.integer 10) (Term.integer k) = .ok (.integer ((10 : Int) ^ k.toNat)) := by
      intro k hk
      have := pow_ten k.toNat
      rwa [Int.toNat_of_nonneg hk] at this
    have ng : ¬ compare ((e.natAbs : Nat) : Int) 20000 = Ordering.gt := by rw [Int.compare_eq_gt]; omega
    by_cases neg : e < 0
    · simp [c0, Erlang.erlang.«abs/1», Erlang.erlang.«>/2», ng, Except.tryWith, neg, pe (-e) (by omega)]
    · simp [c0, Erlang.erlang.«abs/1», Erlang.erlang.«>/2», ng, Except.tryWith, neg, pe e (by omega)]

theorem integer_of {t : Term} (h : Erlang.erlang.«is_integer/1» t = .ok (.atom "true")) : ∃ n, t = .integer n := by
  cases t <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at h ⊢

theorem names_model (x y n d : Int) :
    «names?/3» (.tuple #[.integer x, .integer y]) (.integer n) (.integer d) =
      .ok (if 0 < y ∧ x * d = n * y then Term.true else Term.false) := by
  by_cases h1 : 0 < y <;> by_cases h2 : x * d = n * y <;>
    simp [«names?/3», Lynx.Except.guard, Lynx.Except.andAlso, Erlang.erlang.«is_integer/1», h1, h2]

end Elixir.Localize.Unit.ExactLawsTest
