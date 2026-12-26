module

public import ResolutionLemmas
public import DigitTupleLemmas
public import Lynx
import Lynx.Runner.Elab

@[expose] public section

/-!
Lemmas for `number_written/11` and `integer_written/9`: the rounding steps on
a magnitude and on the signed number. The specification rounds the number
itself; the code rounds its magnitude, with `:floor` and `:ceiling` swapped
for a negative one (`swap`). `significant_signed` and `increment_signed` say
the two give the same coefficient and exponent.
-/

open Lynx

set_option linter.unusedSimpArgs false

namespace Elixir.Localize.Utils.DecimalLawsTest

open Elixir.Localize.Utils.Decimal Elixir.Localize.Number.Format

/-- The seven rounding modes. -/
abbrev Seven (m : String) : Prop := m = "down" ∨ m = "up" ∨ m = "ceiling" ∨ m = "floor" ∨ m = "half_up" ∨
  m = "half_down" ∨ m = "half_even"

/-- The mode a magnitude is rounded by: `:floor` and `:ceiling` swap for a negative number. -/
def swap (m : String) (s : Int) : String :=
  if s = -1 then (if m = "floor" then "ceiling" else if m = "ceiling" then "floor" else m) else m

theorem swap_seven (m : String) (hm : Seven m) (s : Int) (hs : s = 1 ∨ s = -1) : Seven (swap m s) := by
  rcases hm with rfl | rfl | rfl | rfl | rfl | rfl | rfl <;> rcases hs with rfl | rfl <;> simp [swap, Seven]

/-- A mode rounds a signed number away from zero exactly when the swapped mode does its magnitude. -/
theorem away_magnitude (m : String) (hm : Seven m) (s : Int) (hs : s = 1 ∨ s = -1) (q r D : Int) :
    awayB (swap m s) (decide ((1 : Int) = 1)) q r D = awayB m (decide (s = 1)) q r D := by
  rcases hm with rfl | rfl | rfl | rfl | rfl | rfl | rfl <;> rcases hs with rfl | rfl <;> simp [swap, awayB]

/-- The coefficient `round/3` leaves at `p` places. -/
def roundedCoef (m : String) (s : Int) (n : Nat) (e p : Int) : Int :=
  if 0 ≤ e + p then (n : Int) * 10 ^ (e + p).toNat
  else (n : Int) / 10 ^ (-(e + p)).toNat +
    if awayB m (decide (s = 1)) ((n : Int) / 10 ^ (-(e + p)).toNat) ((n : Int) % 10 ^ (-(e + p)).toNat)
      (10 ^ (-(e + p)).toNat) then 1 else 0

theorem roundedCoef_nonneg (m : String) (s : Int) (n : Nat) (e p : Int) : 0 ≤ roundedCoef m s n e p := by
  unfold roundedCoef
  have hq : (0 : Int) ≤ (n : Int) / 10 ^ (-(e + p)).toNat :=
    Int.ediv_nonneg (by omega) (Int.pow_nonneg (by decide))
  split
  · exact Int.mul_nonneg (by omega) (Int.pow_nonneg (by decide))
  · split <;> omega

theorem round_eval (s : Int) (n : Nat) (e p : Int) (m : String) (hm : Seven m) (hs : s = 1 ∨ s = -1)
    (hp : e + p ≤ 6178) :
    «round/3» (dec s n e) (.integer p) (.atom m) = .ok (dec s (roundedCoef m s n e p) (-p)) := by
  unfold roundedCoef
  by_cases hl : 0 ≤ e + p
  · simp only [hl, ↓reduceIte]; exact round_whole s n e p m hs (by omega) hp hl
  · simp only [hl, ↓reduceIte]; exact round_frac s n e p m _ (Or.inl rfl) hm hs (by omega)

/-- The specification's `placed/3` has no such limit. -/
theorem placed_eval (s : Int) (n : Nat) (e p : Int) (m : String) (hm : Seven m) (hs : s = 1 ∨ s = -1) :
    «placed/3» (dec s n e) (.integer p) (.atom m) = .ok (dec s (roundedCoef m s n e p) (-p)) := by
  by_cases hl : 0 ≤ e + p
  · have hten := ten_to_power (e + p).toNat
    rw [show (((e + p).toNat : Nat) : Int) = e + p by omega] at hten
    have hnew := new3_eval s (n * 10 ^ (e + p).toNat) (-p) hs (Int.mul_nonneg (by omega) (Int.pow_nonneg (by decide)))
    simp [«placed/3», dec, Term.getMapKeys, Erlang.erlang.«+/2», Erlang.erlang.«>=/2», isGE_decide, hl, hten,
      Erlang.erlang.«*/2», Erlang.erlang.«-/1», roundedCoef] at hnew ⊢
    exact hnew
  · have := round_eval s n e p m hm hs (by omega)
    simp only [dec] at this ⊢
    simp [«placed/3», Term.getMapKeys, Erlang.erlang.«+/2», Erlang.erlang.«>=/2», isGE_decide, hl, this]

/-- What `placed/3` returns is the number rounded, as `rounded?/6` specifies it. -/
theorem placed_rounded (s : Int) (n : Nat) (e p : Int) (m : String) (hm : Seven m) (hs : s = 1 ∨ s = -1) :
    «rounded?/6» (dec s (roundedCoef m s n e p) (-p)) (.integer s) (.integer n) (.integer e) (.integer p) (.atom m) =
      .ok (.atom "true") := by
  by_cases hl : 0 ≤ e + p
  · have hge : (compare (e + p) 0).isGE = true := by rw [isGE_decide]; simp; omega
    have hten := ten_to_power (e + p).toNat
    rw [show (((e + p).toNat : Nat) : Int) = e + p by omega] at hten
    have hsg := sign_eq s hs
    simp [«rounded?/6», «chosen?/5», roundedCoef, hl, dec, Term.getMapKeys, Term.compare, Erlang.erlang.«==/2»,
      Erlang.erlang.«-/1», Erlang.erlang.«+/2», Erlang.erlang.«>=/2», Erlang.erlang.«*/2», Erlang.erlang.«is_integer/1»,
      Lynx.Except.andAlso, hge, hten, hsg]
  · have law := round_holds s n e p m hm hs (by omega)
    simp only [«round_chooses_neighbour:ensures/5», new3_eval s n e hs (by omega),
      round_eval s n e p m hm hs (by omega), bind, Except.bind] at law
    exact law

/-- A zero has the coefficient zero at every place. -/
theorem roundedCoef_zero (m : String) (hm : Seven m) (s e p : Int) : roundedCoef m s 0 e p = 0 := by
  have hD : (0 : Int) < 10 ^ (-(e + p)).toNat := Int.pow_pos (by decide)
  unfold roundedCoef
  split
  · simp
  · rcases hm with rfl | rfl | rfl | rfl | rfl | rfl | rfl <;> simp [awayB] <;> omega

theorem roundedCoef_magnitude (m : String) (hm : Seven m) (s : Int) (hs : s = 1 ∨ s = -1) (n : Nat) (e p : Int) :
    roundedCoef (swap m s) 1 n e p = roundedCoef m s n e p := by
  unfold roundedCoef
  rw [away_magnitude m hm s hs]

/-- `reduce/1` reads no sign. -/
theorem reduce_any (c e : Int) (hc : 0 < c) : ∃ r : Int, ∃ j : Nat,
    (∀ s, «reduce/1» (dec s c e) = .ok (dec s r (e + j))) ∧ r * 10 ^ j = c ∧ 0 < r := by
  obtain ⟨k, rfl⟩ := Int.eq_ofNat_of_zero_le (Int.le_of_lt hc)
  obtain ⟨r, j, hs, hr, hz, hp⟩ := strip_eval k (by omega) e
  refine ⟨r, j, fun s => ?_, hr, hp⟩
  have hne : k ≠ 0 := by omega
  simp [«reduce/1», dec, Term.getMapKeys, Term.isMember, hs, hne, Erlang.erlang.«is_map/1», Erlang.maps.«update/3», Term.mapLookup,
    Term.mapPut]

theorem pow_le (a b : Nat) (h : a ≤ b) : (10 : Int) ^ a ≤ 10 ^ b := by
  exact_mod_cast Nat.pow_le_pow_right (show 0 < 10 by decide) h

/-- The significant step on a signed number and on its magnitude, by the swapped mode. The exponent
stays at or below the number's first digit. -/
theorem significant_signed (s : Int) (c : Nat) (e n w : Int) (m : String) (hm : Seven m) (hs : s = 1 ∨ s = -1)
    (hn : 1 ≤ n) (hw : «coefficient_digits/1» (.integer c) = .ok (.integer w)) :
    ∃ (r : Nat) (e' : Int),
      Elixir.Localize.Utils.Math.«round_significant/3» (dec s c e) (.integer n) (.atom m) = .ok (dec s r e') ∧
      Elixir.Localize.Utils.Math.«round_significant/3» (dec 1 c e) (.integer n) (.atom (swap m s)) =
        .ok (dec 1 r e') ∧ e' ≤ e + w := by
  rcases Nat.eq_zero_or_pos c with rfl | hc
  · have hle : ¬ (compare n 0).isLE = true := by rw [isLE_decide]; simp; omega
    have w1 : w = 1 := by
      have := coefficient_digits_zero
      simp at hw; rw [this] at hw; simp at hw; omega
    have h : ∀ t m', Elixir.Localize.Utils.Math.«round_significant/3» (dec t 0 e) (.integer n) (.atom m') =
        .ok (dec t 0 e) := by
      intro t m'
      rw [Elixir.Localize.Utils.Math.«round_significant/3».eq_def]
      simp [dec, Term.getMapKeys, Term.isMember, Erlang.erlang.«=</2», hle]
    exact ⟨0, e, h s m, h 1 _, by omega⟩
  · obtain ⟨k, hdc, hl, hb⟩ := coefficient_digits_eval c hc
    have hwk : w = 1 + k := by rw [hw] at hdc; simpa using hdc
    by_cases far : 6178 < e + -(e + (1 + (k : Int)) - n)
    · obtain ⟨r, j, hred, hrj, hr0⟩ := reduce_any c e (by omega)
      obtain ⟨r', rfl⟩ := Int.eq_ofNat_of_zero_le (Int.le_of_lt hr0)
      refine ⟨r', e + j, ?_, ?_, ?_⟩
      · rw [significant_step s c e n m hc hn k hdc, round_past _ _ _ _ _ far]; exact hred s
      · rw [significant_step 1 c e n _ hc hn k hdc, round_past _ _ _ _ _ far]; exact hred 1
      · have positive : (0 : Int) < 10 ^ j := Int.pow_pos (by decide)
        have one := Int.mul_le_mul_of_nonneg_right (show (1 : Int) ≤ r' by omega) (Int.le_of_lt positive)
        by_cases within : j ≤ k
        · omega
        · have := pow_le (k + 1) j (by omega)
          omega
    have hp : e + -(e + (1 + (k : Int)) - n) ≤ 6178 := by omega
    have r1 := round_eval s c e (-(e + (1 + k) - n)) m hm hs hp
    have r2 := round_eval 1 c e (-(e + (1 + k) - n)) (swap m s) (swap_seven m hm s hs) (Or.inl rfl) hp
    rw [roundedCoef_magnitude m hm s hs] at r2
    have bound : 0 < roundedCoef m s c e (-(e + (1 + k) - n)) ∧
        roundedCoef m s c e (-(e + (1 + k) - n)) ≤ 10 ^ n.toNat := by
      unfold roundedCoef
      by_cases whole : 0 ≤ e + -(e + (1 + (k : Int)) - n)
      · simp only [whole, ↓reduceIte]
        have hT : (0 : Int) < 10 ^ (e + -(e + (1 + (k : Int)) - n)).toNat := Int.pow_pos (by decide)
        refine ⟨Int.mul_pos (by omega) hT, ?_⟩
        have : (10 : Int) ^ n.toNat = 10 ^ (k + 1) * 10 ^ (e + -(e + (1 + (k : Int)) - n)).toNat := by
          rw [← Int.pow_add]; congr 1; omega
        rw [this]
        exact Int.mul_le_mul_of_nonneg_right (by omega) (by omega)
      · simp only [whole, ↓reduceIte]
        generalize ht : (-(e + -(e + (1 + (k : Int)) - n))).toNat = t
        have hT : (0 : Int) < 10 ^ t := Int.pow_pos (by decide)
        have low : (10 : Int) ^ t ≤ c := Int.le_trans (pow_le t k (by omega)) hl
        have q1 : 1 ≤ (c : Int) / 10 ^ t := by
          rw [Int.le_ediv_iff_mul_le hT]; omega
        have q2 : (c : Int) / 10 ^ t < 10 ^ n.toNat := by
          rw [Int.ediv_lt_iff_lt_mul hT, ← Int.pow_add, show n.toNat + t = k + 1 by omega]
          exact hb
        split <;> omega
    obtain ⟨r, j, hred, hrj, hr0⟩ := reduce_any _ (-(-(e + (1 + k) - n))) bound.1
    obtain ⟨r', rfl⟩ := Int.eq_ofNat_of_zero_le (Int.le_of_lt hr0)
    have hj : (j : Int) ≤ n := by
      by_cases over : j ≤ n.toNat
      · omega
      · exfalso
        have h1 := pow_le (n.toNat + 1) j (by omega)
        rw [Int.pow_succ] at h1
        have h2 : (10 : Int) ^ j ≤ r' * 10 ^ j := by
          have positive : (0 : Int) < 10 ^ j := Int.pow_pos (by decide)
          have := Int.mul_le_mul_of_nonneg_right (show (1 : Int) ≤ r' by omega) (Int.le_of_lt positive)
          omega
        have h3 : (0 : Int) < 10 ^ n.toNat := Int.pow_pos (by decide)
        omega
    refine ⟨r', -(-(e + (1 + k) - n)) + j, ?_, ?_, by omega⟩
    · rw [significant_step s c e n m hc hn k hdc, r1]; exact hred s
    · rw [significant_step 1 c e n _ hc hn k hdc, r2]; exact hred 1

/-- The increment step on a signed number and on its magnitude, at the smaller of the two exponents. -/
theorem increment_signed_common (s : Int) (c : Nat) (a sc b w : Int) (m : String) (hm : Seven m)
    (hs : s = 1 ∨ s = -1) (hsc : 1 ≤ sc) (hw : «coefficient_digits/1» (.integer c) = .ok (.integer w))
    (shallow : ¬ w + a < b) :
    ∃ r : Nat, «round_to_increment/3» (dec s c a) (dec 1 sc b) (.atom m) = .ok (dec s r (min a b)) ∧
      «round_to_increment/3» (dec 1 c a) (dec 1 sc b) (.atom (swap m s)) = .ok (dec 1 r (min a b)) := by
  generalize hu : (a - min a b).toNat = u
  generalize hv : (b - min a b).toNat = v
  have hau : a - min a b = u := by omega
  have hbv : b - min a b = v := by omega
  have hpu := pow_ten u
  have hpv := pow_ten v
  have hD : 0 < sc * 10 ^ v := Int.mul_pos (by omega) (Int.pow_pos (by decide))
  have hV : 0 ≤ (c : Int) * 10 ^ u := Int.mul_nonneg (by omega) (Int.pow_nonneg (by decide))
  have hdiv : Int.tdiv ((c : Int) * 10 ^ u) (sc * 10 ^ v) = (c : Int) * 10 ^ u / (sc * 10 ^ v) :=
    Int.tdiv_eq_ediv_of_nonneg hV
  have hmod : Int.tmod ((c : Int) * 10 ^ u) (sc * 10 ^ v) = (c : Int) * 10 ^ u % (sc * 10 ^ v) :=
    Int.tmod_eq_emod_of_nonneg hV
  have hq : 0 ≤ (c : Int) * 10 ^ u / (sc * 10 ^ v) := Int.ediv_nonneg hV (by omega)
  have quotient := fun m' hm' s' hs' => rounded_quotient_eval m' hm' s' hs' ((c : Int) * 10 ^ u / (sc * 10 ^ v))
    ((c : Int) * 10 ^ u % (sc * 10 ^ v)) (sc * 10 ^ v) hq (Int.emod_nonneg _ (by omega))
    (Int.emod_lt_of_pos _ hD)
  have q1 := quotient m hm s hs
  have q2 := quotient (swap m s) (swap_seven m hm s hs) 1 (Or.inl rfl)
  rw [away_magnitude m hm s hs] at q2
  have m1 := magnitude_eval m hm s hs
  have m2 := magnitude_eval (swap m s) (swap_seven m hm s hs) 1 (Or.inl rfl)
  generalize hM : ((c : Int) * 10 ^ u / (sc * 10 ^ v) + if awayB m (decide (s = 1))
    ((c : Int) * 10 ^ u / (sc * 10 ^ v)) ((c : Int) * 10 ^ u % (sc * 10 ^ v)) (sc * 10 ^ v) then 1 else 0) = M
    at q1 q2
  have hM0 : 0 ≤ M := by rw [← hM]; split <;> omega
  obtain ⟨r, hr⟩ := Int.eq_ofNat_of_zero_le (Int.mul_nonneg hM0 (Int.le_of_lt hD))
  have hD0 : sc * 10 ^ v ≠ 0 := by omega
  have hgt : compare sc 0 = .gt := Int.compare_eq_gt.mpr (by omega)
  have hlt : ¬ compare (w + a) b = .lt := by rw [lt_decide]; exact shallow
  refine ⟨r, ?_, ?_⟩ <;>
    simp [dec, «round_to_increment/3», «at_common_exponent/4», Term.getMapKeys, Term.mapPut, min_eval,
      Erlang.erlang.«is_integer/1», Erlang.erlang.«</2», Erlang.erlang.«+/2», hw, hlt,
      Erlang.erlang.«>/2», Erlang.erlang.«-/2», Erlang.erlang.«*/2», Erlang.erlang.«div/2», Erlang.erlang.«rem/2»,
      Erlang.erlang.«is_map/1», Erlang.maps.«update/3», Term.mapLookup, Lynx.Except.andAlso, hau, hbv, hpu, hpv, hdiv, hmod, m1, m2,
      q1, q2, hgt, hD0, hr]

/-- The increment step on a signed number and on its magnitude, below a tenth of the increment's place:
zero or one increment at the increment's exponent. -/
theorem increment_signed_below (s : Int) (c : Nat) (a sc b w : Int) (m : String) (hm : Seven m)
    (hs : s = 1 ∨ s = -1) (hsc : 1 ≤ sc) (hw : «coefficient_digits/1» (.integer c) = .ok (.integer w))
    (deep : w + a < b) :
    ∃ r : Nat, «round_to_increment/3» (dec s c a) (dec 1 sc b) (.atom m) = .ok (dec s r b) ∧
      «round_to_increment/3» (dec 1 c a) (dec 1 sc b) (.atom (swap m s)) = .ok (dec 1 r b) := by
  have quotient := fun m' hm' s' hs' => rounded_quotient_eval m' hm' s' hs' 0 c (2 * c + 1) (by omega)
    (by omega) (by omega)
  have q1 := quotient m hm s hs
  have q2 := quotient (swap m s) (swap_seven m hm s hs) 1 (Or.inl rfl)
  rw [away_magnitude m hm s hs] at q2
  have m1 := magnitude_eval m hm s hs
  have m2 := magnitude_eval (swap m s) (swap_seven m hm s hs) 1 (Or.inl rfl)
  generalize hM : ((0 : Int) + if awayB m (decide (s = 1)) 0 c (2 * c + 1) then 1 else 0) = M at q1 q2
  have hM0 : 0 ≤ M := by rw [← hM]; split <;> omega
  obtain ⟨r, hr⟩ := Int.eq_ofNat_of_zero_le (Int.mul_nonneg hM0 (show (0 : Int) ≤ sc by omega))
  have hgt : compare sc 0 = .gt := Int.compare_eq_gt.mpr (by omega)
  have hlt : compare (w + a) b = .lt := Int.compare_eq_lt.mpr deep
  refine ⟨r, ?_, ?_⟩ <;>
    simp [dec, «round_to_increment/3», «below_step/4», Term.getMapKeys, Term.mapPut,
      Erlang.erlang.«is_integer/1», Erlang.erlang.«</2», Erlang.erlang.«+/2», hw, hlt,
      Erlang.erlang.«>/2», Erlang.erlang.«*/2», Erlang.erlang.«is_map/1», Erlang.maps.«update/3», Term.mapLookup,
      Lynx.Except.andAlso, m1, m2, q1, q2, hgt, hr]

/-- The increment step on a signed number and on its magnitude. -/
theorem increment_signed (s : Int) (c : Nat) (a sc b : Int) (m : String) (hm : Seven m) (hs : s = 1 ∨ s = -1)
    (hsc : 1 ≤ sc) :
    ∃ (r : Nat) (x : Int), «round_to_increment/3» (dec s c a) (dec 1 sc b) (.atom m) = .ok (dec s r x) ∧
      «round_to_increment/3» (dec 1 c a) (dec 1 sc b) (.atom (swap m s)) = .ok (dec 1 r x) := by
  obtain ⟨w, hw, -, -⟩ := coefficient_bound c
  by_cases deep : w + a < b
  · obtain ⟨r, h1, h2⟩ := increment_signed_below s c a sc b w m hm hs hsc hw deep
    exact ⟨r, b, h1, h2⟩
  · obtain ⟨r, h1, h2⟩ := increment_signed_common s c a sc b w m hm hs hsc hw deep
    exact ⟨r, min a b, h1, h2⟩

end Elixir.Localize.Utils.DecimalLawsTest
