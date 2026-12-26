module

public import Elixir.Localize.Utils.MathLawsTest
public import CoefExponentLemmas

@[expose] public section

/-!
Lemmas for `maybe_integer_value/3` in the group "normal form" of
`Localize.Utils.MathLawsTest`. `maybe_integer/1` reduces the `Decimal`
and reads it as an integer when the reduced exponent is not negative.
`strip_exact` adds to `strip_zeros` that the stripped coefficient has no
trailing zero, which is what makes a negative reduced exponent mean a
fraction (`nat_fraction`). The `Kernel.integer_pow/3` lemmas repeat those
in `decimal_round_lemmas`, which belong to another test module's group.
-/

open Lynx
open Elixir.Localize.Utils.Digits

namespace Elixir.Localize.Utils.MathLawsTest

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

/-- A reduced `Decimal` with an exponent that is not negative is read as its integer. -/
theorem integral_or_whole (s S : Int) (k : Nat) (N : Term) :
    Elixir.Localize.Utils.Math.«integral_or/2» (decimalMap s S k) N = .ok (.integer (s * S * 10 ^ k)) := by
  have hge : (compare (k : Int) 0).isGE = true := by rw [isGE_decide]; simp
  rw [Elixir.Localize.Utils.Math.«integral_or/2».eq_def]
  simp [decimalMap, Term.getMapKeys, Lynx.Except.andAlso, Erlang.erlang.«is_integer/1»,
    Erlang.erlang.«>=/2», hge, Elixir.Localize.Utils.Math.«whole_number/1», pow_ten]

/-- A reduced `Decimal` with a negative exponent leaves the original value. -/
theorem integral_or_fraction (s S x : Int) (hx : x < 0) (N : Term) :
    Elixir.Localize.Utils.Math.«integral_or/2» (decimalMap s S x) N = .ok N := by
  have hge : (compare x 0).isGE = false := by rw [isGE_decide]; simp; omega
  rw [Elixir.Localize.Utils.Math.«integral_or/2».eq_def]
  simp [decimalMap, Term.getMapKeys, Lynx.Except.andAlso, Erlang.erlang.«is_integer/1»,
    Erlang.erlang.«>=/2», hge]


/-- `strip_trailing_zeros/2` as in `strip_zeros`, and the stripped coefficient has no trailing zero. -/
theorem strip_exact (coef : Nat) (positive : 0 < coef) : ∀ (exp : Int), ∃ (stripped zeros : Nat),
    Elixir.Localize.Utils.Decimal.«strip_trailing_zeros/2» (.integer coef) (.integer exp) =
      .ok (.tuple #[.integer stripped, .integer (exp + zeros)]) ∧
    coef = stripped * 10 ^ zeros ∧ stripped % 10 ≠ 0 := by
  induction coef using Nat.strongRecOn with
  | ind coef ih =>
    intro exp
    by_cases divisible : coef % 10 = 0
    · obtain ⟨stripped, zeros, hs, hc, hp⟩ := ih (coef / 10) (by omega) (by omega) (exp + 1)
      refine ⟨stripped, zeros + 1, ?_, ?_, hp⟩
      · rw [Elixir.Localize.Utils.Decimal.«strip_trailing_zeros/2».eq_def]
        have hmod : ((coef : Int)).tmod 10 = 0 := by
          rw [Int.tmod_eq_emod_of_nonneg (by omega)]; omega
        have hdiv : (coef : Int) / 10 = ((coef / 10 : Nat) : Int) := by omega
        have hexp : exp + ((zeros : Int) + 1) = exp + 1 + zeros := by omega
        simp [hmod, Erlang.erlang.«rem/2»]
        rw [hdiv, hexp]
        exact hs
      · rw [Nat.pow_succ]; have := Nat.div_add_mod coef 10; rw [divisible] at this
        rw [← Nat.mul_assoc, ← hc]; omega
    · refine ⟨coef, 0, ?_, by simp, divisible⟩
      rw [Elixir.Localize.Utils.Decimal.«strip_trailing_zeros/2».eq_def]
      have hmod : ((coef : Int)).tmod 10 ≠ 0 := by
        rw [Int.tmod_eq_emod_of_nonneg (by omega)]; omega
      simp [hmod, Erlang.erlang.«rem/2»]

/-- `maybe_integer/1` on a positive coefficient reads the reduced `Decimal`. -/
theorem maybe_positive (sign : Int) (coef : Nat) (exp : Int) (positive : 0 < coef) :
    ∃ (stripped zeros : Nat), Elixir.Localize.Utils.Math.«maybe_integer/1» (decimalMap sign coef exp) =
      Elixir.Localize.Utils.Math.«integral_or/2» (decimalMap sign stripped (exp + zeros)) (decimalMap sign coef exp) ∧
      coef = stripped * 10 ^ zeros ∧ stripped % 10 ≠ 0 := by
  obtain ⟨stripped, zeros, hs, hc, hp⟩ := strip_exact coef positive exp
  refine ⟨stripped, zeros, ?_, hc, hp⟩
  have hne : (coef : Int) ≠ 0 := by omega
  have hr : Elixir.Localize.Utils.Decimal.«reduce/1» (decimalMap sign coef exp) =
      .ok (decimalMap sign stripped (exp + zeros)) := by
    rw [Elixir.Localize.Utils.Decimal.«reduce/1».eq_def]
    simp [decimalMap, Term.getMapKeys, hs]
    split
    · rename_i heq; simp at heq; omega
    · simp [Erlang.maps.«update/3», Term.mapLookup, Term.mapPut]
  rw [Elixir.Localize.Utils.Math.«maybe_integer/1».eq_def]
  simp only [decimalMap] at hr ⊢
  simp [Term.getMapKeys, hr]

/-- `maybe_integer/1` reads a zero coefficient as 0, whatever the exponent. -/
theorem maybe_zero (sign exp : Int) :
    Elixir.Localize.Utils.Math.«maybe_integer/1» (decimalMap sign 0 exp) = .ok (.integer 0) := by
  have hr : Elixir.Localize.Utils.Decimal.«reduce/1» (decimalMap sign 0 exp) = .ok (decimalMap sign 0 (0 : Nat)) := by
    simp [decimalMap, Elixir.Localize.Utils.Decimal.«reduce/1», Term.getMapKeys, Erlang.maps.«update/3», Term.mapLookup, Term.mapPut]
  have hw := integral_or_whole sign 0 0 (decimalMap sign 0 exp)
  rw [Elixir.Localize.Utils.Math.«maybe_integer/1».eq_def]
  simp only [decimalMap] at hr hw ⊢
  simp [Term.getMapKeys, hr] at hw ⊢
  exact hw

/-- A coefficient with fewer trailing zeros than `k` is not a multiple of `10^k`. -/
theorem nat_fraction (S z k : Nat) (hS : S % 10 ≠ 0) (hzk : z < k) : (S * 10 ^ z) % 10 ^ k ≠ 0 := by
  intro h
  have hd : 10 ^ z * 10 ^ (k - z) ∣ S * 10 ^ z := by
    rw [← Nat.pow_add, show z + (k - z) = k by omega]; exact Nat.dvd_of_mod_eq_zero h
  rw [Nat.mul_comm (10 ^ z), Nat.mul_dvd_mul_iff_right (Nat.pow_pos (n := z) (by decide : 0 < 10))] at hd
  have h10 : 10 ∣ 10 ^ (k - z) := by simpa using Nat.pow_dvd_pow 10 (show 1 ≤ k - z by omega)
  exact hS (Nat.mod_eq_zero_of_dvd (Nat.dvd_trans h10 hd))

/-- A coefficient with at least `k` trailing zeros is a multiple of `10^k`. -/
theorem nat_whole (S z k : Nat) (hzk : k ≤ z) :
    (S * 10 ^ z) % 10 ^ k = 0 ∧ (S * 10 ^ z) / 10 ^ k = S * 10 ^ (z - k) := by
  have he : S * 10 ^ z = S * 10 ^ (z - k) * 10 ^ k := by
    rw [Nat.mul_assoc, ← Nat.pow_add, show z - k + k = z by omega]
  rw [he]
  exact ⟨Nat.mul_mod_left _ _, Nat.mul_div_cancel _ (Nat.pow_pos (n := k) (by decide : 0 < 10))⟩

/-- The law's `ensures`. -/
theorem maybe_integer_holds (sign : Int) (hs : sign = 1 ∨ sign = -1) (coef : Nat) (exp : Int) :
    «maybe_integer_value:ensures/3» (.integer sign) (.integer coef) (.integer exp) = .ok Term.true := by
  have hnew := decimal_new_integer sign hs coef exp
  by_cases zero : coef = 0
  · subst zero
    have hm := maybe_zero sign exp
    simp only [Int.natCast_zero] at hnew hm
    rcases Int.lt_or_le exp 0 with neg | nonneg
    · obtain ⟨k, hk⟩ := Int.eq_ofNat_of_zero_le (show 0 ≤ -exp by omega)
      have hlt : (compare exp 0).isGE = false := by rw [isGE_decide]; simp; omega
      have ht := ten_to_power k
      rw [← hk] at ht
      have hp : (10 : Int) ^ k ≠ 0 := Int.ne_of_gt (Int.pow_pos (by decide))
      simp [«maybe_integer_value:ensures/3», hnew, hm, «integral_value/3», Erlang.erlang.«>=/2», hlt, ht, hp,
        Erlang.erlang.«rem/2», Erlang.erlang.«div/2», Erlang.erlang.«==/2», Term.true]
    · obtain ⟨n, rfl⟩ := Int.eq_ofNat_of_zero_le nonneg
      have hge : (compare (n : Int) 0).isGE = true := by rw [isGE_decide]; simp
      simp [«maybe_integer_value:ensures/3», hnew, hm, «integral_value/3», Erlang.erlang.«>=/2», hge,
        ten_to_power, Erlang.erlang.«==/2», Term.true]
  · obtain ⟨S, z, hm, hc, hS⟩ := maybe_positive sign coef exp (by omega)
    rcases Int.lt_or_le (exp + z) 0 with frac | whole
    · rw [integral_or_fraction sign S (exp + z) frac] at hm
      obtain ⟨k, hk⟩ := Int.eq_ofNat_of_zero_le (show 0 ≤ -exp by omega)
      have hzk : z < k := by omega
      have hlt : (compare exp 0).isGE = false := by rw [isGE_decide]; simp; omega
      have ht := ten_to_power k
      rw [← hk] at ht
      have hp : (10 : Int) ^ k ≠ 0 := Int.ne_of_gt (Int.pow_pos (by decide))
      have hrem : (coef : Int).tmod (10 ^ k) ≠ 0 := by
        rw [Int.tmod_eq_emod_of_nonneg (by omega)]
        have := nat_fraction S z k hS hzk
        rw [← hc] at this
        exact_mod_cast this
      simp [«maybe_integer_value:ensures/3», hnew, hm, «integral_value/3», Erlang.erlang.«>=/2», hlt, ht, hp,
        Erlang.erlang.«rem/2», hrem, Erlang.erlang.«==/2», Term.true]
    · obtain ⟨n, hn⟩ := Int.eq_ofNat_of_zero_le whole
      rw [hn, integral_or_whole sign S n] at hm
      rcases Int.lt_or_le exp 0 with neg | nonneg
      · obtain ⟨k, hk⟩ := Int.eq_ofNat_of_zero_le (show 0 ≤ -exp by omega)
        have hkz : k ≤ z := by omega
        have hlt : (compare exp 0).isGE = false := by rw [isGE_decide]; simp; omega
        have ht := ten_to_power k
        rw [← hk] at ht
        have hp : (10 : Int) ^ k ≠ 0 := Int.ne_of_gt (Int.pow_pos (by decide))
        obtain ⟨hmod, hdiv⟩ := nat_whole S z k hkz
        rw [← hc] at hmod hdiv
        have hrem : (coef : Int).tmod (10 ^ k) = 0 := by
          rw [Int.tmod_eq_emod_of_nonneg (by omega)]
          exact_mod_cast hmod
        have hquot : (coef : Int).tdiv (10 ^ k) = S * 10 ^ n := by
          rw [Int.tdiv_eq_ediv_of_nonneg (by omega), show n = z - k by omega]
          exact_mod_cast hdiv
        simp [«maybe_integer_value:ensures/3», hnew, hm, «integral_value/3», Erlang.erlang.«>=/2», hlt, ht, hp,
          Erlang.erlang.«rem/2», hrem, Erlang.erlang.«div/2», hquot, Erlang.erlang.«==/2», Term.true, Int.mul_assoc]
      · obtain ⟨e, rfl⟩ := Int.eq_ofNat_of_zero_le nonneg
        have hge : (compare (e : Int) 0).isGE = true := by rw [isGE_decide]; simp
        have hv : (coef : Int) * 10 ^ e = S * 10 ^ n := by
          have : coef * 10 ^ e = S * 10 ^ n := by
            rw [hc, Nat.mul_assoc, ← Nat.pow_add, show z + e = n by omega]
          exact_mod_cast this
        simp [«maybe_integer_value:ensures/3», hnew, hm, «integral_value/3», Erlang.erlang.«>=/2», hge,
          ten_to_power, Erlang.erlang.«==/2», Term.true, Int.mul_assoc, hv]

end Elixir.Localize.Utils.MathLawsTest
