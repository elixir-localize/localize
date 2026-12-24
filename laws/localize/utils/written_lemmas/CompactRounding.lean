module

public import CompactRules
public import Lynx
import Lynx.Runner.Elab

@[expose] public section

/-!
Lemmas for `compact_rounded/11`: what rounding once does to the first digit of a number. It leaves it in place,
or carries to a power of ten, or leaves zero.
-/

open Lynx

set_option linter.unusedSimpArgs false

namespace Elixir.Localize.Utils.DecimalLawsTest

open Elixir.Localize.Utils.Decimal Elixir.Localize.Number.Format

theorem ten_pos (a : Nat) : (0 : Int) < 10 ^ a := Int.pow_pos (by decide)

theorem width_of (n a : Nat) (lo : (10 : Int) ^ a ≤ n) (hi : (n : Int) < 10 ^ (a + 1)) :
    «coefficient_digits/1» (.integer n) = .ok (.integer (1 + a)) := by
  have pos := ten_pos a
  obtain ⟨m, h, hl, hb⟩ := coefficient_digits_eval n (by omega)
  have : m = a := by
    rcases Nat.lt_trichotomy m a with lt | eq | gt
    · have := pow_le (m + 1) a lt; omega
    · exact eq
    · have := pow_le (a + 1) m gt; omega
  subst this; exact h

/-- What rounding at `p` places leaves of a coefficient of `k + 1` digits. -/
theorem rounded_first (m : String) (s : Int) (c : Nat) (e p : Int) (k : Nat) (hl : (10 : Int) ^ k ≤ c)
    (hb : (c : Int) < 10 ^ (k + 1)) :
    (roundedCoef m s c e p = 0 ∧ k + e + p < 0) ∨
      (∃ a : Nat, (a : Int) = k + e + p ∧ 10 ^ a ≤ roundedCoef m s c e p ∧ roundedCoef m s c e p < 10 ^ (a + 1)) ∨
      ∃ j : Nat, (j : Int) = max 0 (k + e + p + 1) ∧ roundedCoef m s c e p = 10 ^ j := by
  unfold roundedCoef
  by_cases whole : 0 ≤ e + p
  · simp only [whole, ↓reduceIte]
    refine Or.inr (Or.inl ⟨k + (e + p).toNat, by omega, ?_, ?_⟩)
    · rw [Int.pow_add]; exact Int.mul_le_mul_of_nonneg_right hl (Int.le_of_lt (ten_pos _))
    · rw [show k + (e + p).toNat + 1 = (k + 1) + (e + p).toNat by omega, Int.pow_add]
      exact Int.mul_lt_mul_of_pos_right hb (ten_pos _)
  · simp only [whole, ↓reduceIte]
    generalize ht : (-(e + p)).toNat = t
    have hT := ten_pos t
    generalize away : (if awayB m (decide (s = 1)) ((c : Int) / 10 ^ t) ((c : Int) % 10 ^ t) (10 ^ t) then (1 : Int)
      else 0) = u
    have hu : u = 0 ∨ u = 1 := by rw [← away]; split <;> simp
    by_cases short : k < t
    · have q0 : (c : Int) / 10 ^ t = 0 := Int.ediv_eq_zero_of_lt (by omega) (by have := pow_le (k + 1) t short; omega)
      rw [q0]
      rcases hu with rfl | rfl
      · exact Or.inl ⟨rfl, by omega⟩
      · exact Or.inr (Or.inr ⟨0, by omega, rfl⟩)
    · have q1 : (10 : Int) ^ (k - t) ≤ (c : Int) / 10 ^ t := by
        rw [Int.le_ediv_iff_mul_le hT, ← Int.pow_add, show k - t + t = k by omega]; exact hl
      have q2 : (c : Int) / 10 ^ t < 10 ^ (k - t + 1) := by
        rw [Int.ediv_lt_iff_lt_mul hT, ← Int.pow_add, show k - t + 1 + t = k + 1 by omega]; exact hb
      by_cases carried : (c : Int) / 10 ^ t + u = 10 ^ (k - t + 1)
      · exact Or.inr (Or.inr ⟨k - t + 1, by omega, carried⟩)
      · exact Or.inr (Or.inl ⟨k - t, by omega, by omega, by omega⟩)

/-- The number `r` at the exponent `e` is `R` at `p` places. -/
def Rep (R p : Int) (r : Nat) (e : Int) : Prop := ∃ j : Nat, (r : Int) * 10 ^ j = R ∧ e = -p + j

theorem rep_pos {R p : Int} {r : Nat} {e : Int} (h : Rep R p r e) (hR : 0 < R) : 0 < r := by
  obtain ⟨j, h, -⟩ := h
  rcases Nat.eq_zero_or_pos r with rfl | h'
  · simp at h; omega
  · exact h'

theorem rep_zero {p : Int} {r : Nat} {e : Int} (h : Rep 0 p r e) : r = 0 := by
  obtain ⟨j, h, -⟩ := h
  have := ten_pos j
  rcases Int.mul_eq_zero.mp h with h | h <;> omega

/-- Trailing zeros taken from a number leave its first digit where it was. -/
theorem rep_width {R p : Int} {r : Nat} {e : Int} (h : Rep R p r e) (a : Nat) (lo : (10 : Int) ^ a ≤ R)
    (hi : R < 10 ^ (a + 1)) : ∃ w, «coefficient_digits/1» (.integer r) = .ok (.integer w) ∧
      w + e = 1 + a - p ∧ 1 ≤ w ∧ w ≤ 1 + a := by
  have pos := rep_pos h (by have := ten_pos a; omega)
  obtain ⟨j, h, he⟩ := h
  obtain ⟨b, hw, hl, hb⟩ := coefficient_digits_eval r pos
  have hJ := ten_pos j
  have h1 : (10 : Int) ^ (b + j) ≤ R := by
    rw [← h, Int.pow_add]; exact Int.mul_le_mul_of_nonneg_right hl (Int.le_of_lt hJ)
  have h2 : R < 10 ^ (b + j + 1) := by
    rw [← h, show b + j + 1 = (b + 1) + j by omega, Int.pow_add]; exact Int.mul_lt_mul_of_pos_right hb hJ
  have : b + j = a := by
    rcases Nat.lt_trichotomy (b + j) a with lt | eq | gt
    · have := pow_le (b + j + 1) a lt; omega
    · exact eq
    · have := pow_le (a + 1) (b + j) gt; omega
  exact ⟨1 + b, hw, by omega, by omega, by omega⟩

/-- A power of ten without its trailing zeros is one. -/
theorem power_reduced (r : Int) (j a : Nat) (h : r * 10 ^ j = 10 ^ a) (hr : r % 10 ≠ 0) : r = 1 ∧ j = a := by
  have hJ := ten_pos j
  rcases Nat.lt_trichotomy j a with lt | eq | gt
  · exfalso
    obtain ⟨d, rfl⟩ := Nat.exists_eq_add_of_lt lt
    have : r = 10 ^ (d + 1) := by
      apply Int.eq_of_mul_eq_mul_right (Int.ne_of_gt hJ)
      rw [h, ← Int.pow_add]; congr 1; omega
    rw [this, Int.pow_succ] at hr
    omega
  · subst eq
    exact ⟨Int.eq_of_mul_eq_mul_right (Int.ne_of_gt hJ) (by rw [h, Int.one_mul]), rfl⟩
  · exfalso
    obtain ⟨d, rfl⟩ := Nat.exists_eq_add_of_lt gt
    have hA := ten_pos a
    have : r * 10 ^ (d + 1) = 1 := by
      apply Int.eq_of_mul_eq_mul_right (Int.ne_of_gt hA)
      rw [Int.one_mul, Int.mul_assoc, ← Int.pow_add, ← h]; congr 2; omega
    rw [Int.pow_succ, ← Int.mul_assoc] at this
    omega

theorem coefficient_nonneg (m : String) (s : Int) (c : Nat) (e p : Int) : ∃ R : Nat, roundedCoef m s c e p = R :=
  Int.eq_ofNat_of_zero_le (roundedCoef_nonneg m s c e p)

theorem once_rep (s : Int) (c : Nat) (e p : Int) (m : String) (hm : Seven m) (hs : s = 1 ∨ s = -1) :
    ∃ (r : Nat) (e' : Int), «once/3» (dec s c e) (.integer p) (.atom m) = .ok (dec s r e') ∧
      Rounding.«round_at/3» (dec s c e) (.integer p) (.atom m) = .ok (dec s r e') ∧
      «once?/4» (dec s r e') (dec s c e) (.integer p) (.atom m) = .ok (.atom "true") ∧
      Rep (roundedCoef m s c e p) p r e' ∧ -e' ≤ p := by
  obtain ⟨c', e', -, o1, o2⟩ := once_eval s c e (some p) m hm hs
  simp only [opt] at o1 o2
  by_cases drops : p < -e
  · obtain ⟨R, hR⟩ := coefficient_nonneg m s c e p
    have r := round_eval s c e p m hm hs (by omega)
    rw [hR] at r
    have o3 : «once/3» (dec s c e) (.integer p) (.atom m) = .ok (dec s R (-p)) := by
      rw [← r]
      simp [«once/3», «drops?/2», dec, Term.getMapKeys, Lynx.Except.guard, Term.isMember, Erlang.erlang.«-/1»,
        Erlang.erlang.«</2», lt_decide, drops]
    rw [o3] at o1
    simp only [dec, Except.ok.injEq, Term.map.injEq, List.cons.injEq, Prod.mk.injEq, Term.integer.injEq] at o1
    obtain ⟨rfl, rfl⟩ : R = c' ∧ -p = e' := by constructor <;> omega
    refine ⟨R, -p, o3, ?_, o2, ⟨0, by simp [hR], by simp⟩, by omega⟩
    rw [← r]
    simp [Rounding.«round_at/3», dec, Term.getMapKeys, Lynx.Except.guard, Erlang.erlang.«-/1», Erlang.erlang.«>=/2»,
      isGE_decide, show ¬ -e ≤ p by omega, Lynx.Except.tryWith]
  · have o3 : «once/3» (dec s c e) (.integer p) (.atom m) = .ok (dec s c e) := by
      simp [«once/3», «drops?/2», dec, Term.getMapKeys, Lynx.Except.guard, Term.isMember, Erlang.erlang.«-/1»,
        Erlang.erlang.«</2», lt_decide, drops]
    rw [o3] at o1
    simp only [dec, Except.ok.injEq, Term.map.injEq, List.cons.injEq, Prod.mk.injEq, Term.integer.injEq] at o1
    obtain ⟨rfl, rfl⟩ : c = c' ∧ e = e' := by constructor <;> omega
    refine ⟨c, e, o3, ?_, o2, ⟨(e + p).toNat, ?_, by omega⟩, by omega⟩
    · simp [Rounding.«round_at/3», dec, Term.getMapKeys, Lynx.Except.guard, Erlang.erlang.«-/1», Erlang.erlang.«>=/2»,
        isGE_decide, show -e ≤ p by omega, Lynx.Except.tryWith]
    · unfold roundedCoef; simp [show 0 ≤ e + p by omega]

/-- The code's one rounding of a mantissa by its digits, and the specification's at the place they ask for:
the same number, the code's with nothing left to round. -/
theorem rounded_once (D : Term) (N lo hi : Int) (fraction : Bool) (f g h : Option Int)
    (Q : MantissaDigits D N fraction lo hi f g h) (s : Int) (c : Nat) (e : Int)
    (m : String) (hm : Seven m) (hs : s = 1 ∨ s = -1) (hc : 0 < c) (k : Nat)
    (hk : «coefficient_digits/1» (.integer c) = .ok (.integer (1 + k))) (hl : (10 : Int) ^ k ≤ c)
    (hb : (c : Int) < 10 ^ (k + 1)) :
    ∃ (p : Int) (r r' : Nat) (e1 e2 : Int),
      «asked_places/2» D (dec s c e) = .ok (.integer p) ∧
      Rounding.«round_to_digits/3» (dec s c e) D (.atom m) = .ok (dec s r e1) ∧
      «once/3» (dec s c e) (.integer p) (.atom m) = .ok (dec s r' e2) ∧
      «once?/4» (dec s r' e2) (dec s c e) (.integer p) (.atom m) = .ok (.atom "true") ∧
      Rep (roundedCoef m s c e p) p r e1 ∧ Rep (roundedCoef m s c e p) p r' e2 ∧
      (0 < r → ∃ P, «asked_places/2» D (dec s r e1) = .ok (.integer P) ∧ -e1 ≤ P) := by
  have hne : c ≠ 0 := by omega
  cases fraction
  · obtain ⟨rfl, -, low, high, -, -, -, -⟩ := Q
    simp only [Bool.false_eq_true, ↓reduceIte] at low
    generalize hp : hi - (1 + k + e) = p
    obtain ⟨r', e2, o1, -, o2, rep, -⟩ := once_rep s c e p m hm hs
    have first : ∀ (n : Nat) (w x : Int), n ≠ 0 → «coefficient_digits/1» (.integer n) = .ok (.integer w) →
        «asked_places/2» (digitsT false lo hi f g h) (dec s n x) = .ok (.integer (hi - (w + x))) := by
      intro n w x hn hw
      simp [«asked_places/2», digitsT, significantT, «first_place/1», dec, Term.getMapKeys, hn, hw, Erlang.erlang.«+/2»,
        Erlang.erlang.«-/2»]
    have step := significant_step s c e hi m hc (by omega) k hk
    rw [show -(e + (1 + (k : Int)) - hi) = p by omega] at step
    have positive : 0 < roundedCoef m s c e p := by
      rcases rounded_first m s c e p k hl hb with ⟨-, short⟩ | ⟨a, ha, h1, h2⟩ | ⟨j, hj, h1⟩
      · omega
      · have := ten_pos a; omega
      · rw [h1]; exact ten_pos j
    obtain ⟨r, j, hr, hj, hmod, hr0⟩ : ∃ (r : Int) (j : Nat),
        Elixir.Localize.Utils.Math.«round_significant/3» (dec s c e) (.integer hi) (.atom m) =
          .ok (dec s r (-p + j)) ∧ r * 10 ^ j = roundedCoef m s c e p ∧ r % 10 ≠ 0 ∧ 0 < r := by
      rw [step]
      by_cases far : 6178 < e + p
      · obtain ⟨r, j, hr, hj, hmod, hr0⟩ := reduce_int s c e (by omega)
        refine ⟨r, j + (e + p).toNat, ?_, ?_, hmod, hr0⟩
        · rw [round_past _ _ _ _ _ far, show -p + ((j + (e + p).toNat : Nat) : Int) = e + j by omega]
          exact hr
        · unfold roundedCoef
          rw [Int.pow_add, ← Int.mul_assoc, hj]
          simp [show 0 ≤ e + p by omega]
      · rw [round_eval s c e p m hm hs (by omega)]
        exact reduce_int s _ (-p) positive
    obtain ⟨r, rfl⟩ := Int.eq_ofNat_of_zero_le (Int.le_of_lt hr0)
    refine ⟨p, r, r', -p + j, e2, ?_, ?_, o1, o2, ⟨j, hj, rfl⟩, rep, fun _ => ?_⟩
    · rw [first c (1 + k) e hne hk, hp]
    · simp only [Rounding.«round_to_digits/3», digitsT, significantT, Bool.false_eq_true, ↓reduceIte]
      exact hr
    · obtain ⟨b, hw, hlow, hhigh⟩ := coefficient_digits_eval r (by omega)
      refine ⟨_, first r (1 + b) _ (by omega) hw, ?_⟩
      have : (1 : Int) + b ≤ hi := by
        rcases rounded_first m s c e p k hl hb with ⟨-, short⟩ | ⟨a, ha, h1, h2⟩ | ⟨i, hi', h1⟩
        · omega
        · by_cases within : b < a + 1
          · omega
          · have b1 := pow_le (a + 1) b (by omega)
            have b2 : (r : Int) * 1 ≤ r * 10 ^ j := Int.mul_le_mul_of_nonneg_left (by have := ten_pos j; omega) (by omega)
            omega
        · obtain ⟨one, -⟩ := power_reduced r j i (by rw [hj, h1]) hmod
          rw [one] at hlow
          rcases Nat.eq_zero_or_pos b with rfl | b0
          · omega
          · have := pow_le 1 b b0; simp at this; omega
      omega
  · obtain ⟨rfl, -, -, -, -, -, -, -⟩ := Q
    obtain ⟨r', e2, o1, o3, o2, rep, le⟩ := once_rep s c e hi m hm hs
    have asked : ∀ v, «asked_places/2» (digitsT true lo hi f g h) v = .ok (.integer hi) := fun v => by
      simp [«asked_places/2», digitsT, fractionT]
    refine ⟨hi, r', r', e2, e2, asked _, ?_, o1, o2, rep, rep, fun _ => ⟨hi, asked _, le⟩⟩
    simpa [Rounding.«round_to_digits/3», digitsT, fractionT] using o3
