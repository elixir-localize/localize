module

public import WrittenLemmas
public import Lynx
import Lynx.Runner.Elab

@[expose] public section

/-!
The laws `integer_priority_chosen/10` and `integer_priority_resolved/17`: a
rounding priority chooses for an integer as ECMA-402 does. The proof of the
choice is `priority_chosen_holds`, the `Decimal`'s own; `integer_magnitudes`
gives it the integer's rounding magnitude.
-/

open Lynx

set_option linter.unusedSimpArgs false

namespace Elixir.Localize.Utils.DecimalLawsTest

open Elixir.Localize.Utils.Decimal Elixir.Localize.Number.Format

/-- The digits counted are the width the specification says they are. -/
theorem width_holds (k : Nat) : ∃ W : Int, «coefficient_digits/1» (.integer k) = .ok (.integer W) ∧
    «width?/2» (.integer k) (.integer W) = .ok (.atom "true") := by
  by_cases z : k = 0
  · subst z
    exact ⟨1, coefficient_digits_zero, by simp [«width?/2», Erlang.erlang.«==/2», Term.compare, Lynx.Except.orElse]⟩
  · obtain ⟨m, hdc, hl, hb⟩ := coefficient_digits_eval k (by omega)
    have hten_m := ten_to_power m
    have hten_w : «ten_to/1» (.integer (1 + (m : Int))) = .ok (.integer ((10 : Int) ^ (m + 1))) := by
      rw [show (1 + (m : Int)) = ((m + 1 : Nat) : Int) by push_cast; omega]; exact ten_to_power _
    exact ⟨1 + m, hdc, by
      simp [«width?/2», Erlang.erlang.«==/2», Erlang.erlang.«-/2», Erlang.erlang.«=</2», Erlang.erlang.«</2»,
        Term.compare, Lynx.Except.orElse, Lynx.Except.andAlso, hten_m, hten_w, hl, hb, z, isLE_decide, lt_decide,
        show 1 + (m : Int) - 1 = m by omega]⟩

/-- An integer's significant rounding magnitude in the code, and the specification's of the magnitude it
rounds to, are the same integer `X`. -/
theorem integer_magnitudes (z k : Int) (m : String) (hm : Seven m) (hk : 1 ≤ k) :
    ∃ (r : Nat) (X W : Int),
      Elixir.Localize.Utils.Math.«round_significant/3» (.integer z) (.integer k) (.atom m) =
        .ok (.integer (signOf z * r)) ∧
      Rounding.«significant_rounding_magnitude/3» (.integer z) (.integer k) (.atom m) = .ok (.integer X) ∧
      «precision_magnitude/2» (dec 1 r 0) (.integer k) = .ok (.integer X) ∧
      «coefficient_digits/1» (.integer r) = .ok (.integer W) ∧
      «width?/2» (.integer r) (.integer W) = .ok (.atom "true") := by
  obtain ⟨w, _, hw⟩ := width_eval z.natAbs (by omega)
  obtain ⟨r, hr, _⟩ := integer_signed z k w m hm hk hw
  obtain ⟨W, hdc, width⟩ := width_holds r
  have magnitude : ((signOf z * (r : Int)).natAbs : Int) = r := by
    rcases signOf_cases z with h | h <;> rw [h] <;> omega
  refine ⟨r, W - 1 - (k - 1), W, hr, ?_, ?_, hdc, width⟩
  · have hv : «coefficient_digits/1» (.integer ((signOf z * (r : Int)).natAbs : Int)) = .ok (.integer W) := by
      rw [magnitude]; exact hdc
    generalize signOf z * (r : Int) = y at hv hr
    have ha : Erlang.erlang.«abs/1» (.integer y) = .ok (.integer (y.natAbs : Int)) := by simp only [Erlang.erlang.«abs/1»]
    have hy : Rounding.«magnitude/1» (.integer y) = .ok (.integer (W - 1)) := by
      rw [Rounding.«magnitude/1».eq_def]
      simp only [ha, hv, Erlang.erlang.«is_integer/1», Erlang.erlang.«-/2», Lynx.Except.guard, bind, Except.bind]
      simp [Term.true, Term.getMapKeys]
    have hexact : Rounding.«exact/1» (.integer z) = .ok (.integer z) := by simp [Rounding.«exact/1», pure, Except.pure]
    simp only [Rounding.«significant_rounding_magnitude/3», hexact, hr, hy, Erlang.erlang.«-/2», bind, Except.bind]
  · by_cases zero : r = 0
    · subst zero
      have one : W = 1 := by
        have := coefficient_digits_zero
        simp at hdc; rw [this] at hdc; simp at hdc; omega
      subst one
      rw [«precision_magnitude/2»]
      simp [dec, Term.getMapKeys, Erlang.erlang.«-/2»]
      omega
    · rw [precision_positive 1 r 0 k W (by omega) hdc]
      congr 2; omega

/-- `rounded_magnitude/3` of an integer. -/
theorem rounded_magnitude_eval (z : Int) (r : Nat) (a : Term) (b : Option Int) (m : String)
    (hr : Elixir.Localize.Utils.Math.«round_significant/3» (.integer z) (.integer (b.getD 21)) (.atom m) =
      .ok (.integer (signOf z * r))) :
    «rounded_magnitude/3» (.integer z) (.tuple #[a, opt b]) (.atom m) = .ok (dec 1 r 0) := by
  have magnitude : ((signOf z * (r : Int)).natAbs : Int) = r := by
    rcases signOf_cases z with h | h <;> rw [h] <;> omega
  have hnew := new3_eval 1 r 0 (Or.inl rfl) (by omega)
  have habs : Erlang.erlang.«abs/1» (.integer (signOf z * r)) = .ok (.integer r) := by
    simp only [Erlang.erlang.«abs/1»]; rw [magnitude]
  simp only [«rounded_magnitude/3», maximum_eval, hr, habs, hnew, bind, Except.bind]

/-- The choice for an integer. -/
theorem integer_priority_holds (z : Int) (p : String) (hp : p = "more_precision" ∨ p = "less_precision")
    (a b f g h : Option Int) (dl dh : Int) (m : String) (hm : Seven m) (hb : ∀ k, b = some k → 1 ≤ k ∧ k ≤ 21) :
    «integer_priority_chosen:ensures/10» (.integer z) (.atom p) (opt a) (opt b) (opt f) (opt g) (opt h)
      (.integer dl) (.integer dh) (.atom m) = .ok (.atom "true") := by
  have hn : 1 ≤ b.getD 21 := by
    cases b with
    | none => simp
    | some k => simpa using (hb k rfl).1
  obtain ⟨r, X, W, hr, hsrm, hpm, hdc, hw⟩ := integer_magnitudes z (b.getD 21) m hm hn
  have chosen := priority_chosen_holds (.integer z) 1 r 0 X W p hp a b f g h dl dh m hsrm hpm hdc hw
  simp only [«integer_priority_chosen:ensures/10», rounded_magnitude_eval z r _ b m hr, bind, Except.bind, givenT]
    at chosen ⊢
  exact chosen

/-- `integer_priority_resolved/17` from its steps. -/
theorem integer_resolved_parts (n a b f g h nearest mode P D U k p q dl dh i o t r x z v : Term)
    (ho : «rounding_options/4» (.tuple #[a, b]) nearest mode P = .ok o) (ht : «terms/2» D U = .ok t)
    (hr : «resolve/5» o (.tuple #[f, g, h]) (.tuple #[.tuple #[p, q], .tuple #[dl, dh], i]) (.tuple #[t, k]) n = .ok r)
    (hx : «significant_given/2» (.tuple #[a, b]) (.tuple #[p, q]) = .ok x)
    (hz : «mode_or_default/1» mode = .ok z) (hv : «rounded_magnitude/3» n x z = .ok v) :
    «integer_priority_resolved:ensures/17» n a b f g h nearest mode P D U k p q dl dh i =
      «priority_resolved?/6» r v o (.tuple #[f, g, h]) (.tuple #[.tuple #[p, q], .tuple #[dl, dh], i])
        (.tuple #[t, k]) := by
  unfold «integer_priority_resolved:ensures/17»
  rw [ho, ht]
  simp only [bind, Except.bind]
  rw [hr, hx, hz]
  simp only
  rw [hv]

/-- What the options and the currency resolve to for an integer under a rounding priority. -/
theorem integer_priority_resolved_holds (z : Int) (a b f g h : Option Int) (t : Option (Int × Int))
    (k : Bool) (nearest mode du uu : Term) (P m : String) (p q dl dh : Int) (i : Term)
    (hu : «terms/2» du uu = .ok (termsT t))
    (ht : ∀ d u, t = some (d, u) → 0 ≤ d ∧ 1 ≤ u) (hP : P = "more_precision" ∨ P = "less_precision")
    (hz : Rounding.«mode/1» mode = .ok (.atom m)) (hm : Seven m)
    (hb : ∀ n, b = some n → 1 ≤ n ∧ n ≤ 21) (hq : (p = 0 ∧ q = 0) ∨ 1 ≤ q) :
    «integer_priority_resolved:ensures/17» (.integer z) (opt a) (opt b) (opt f) (opt g) (opt h)
      nearest mode (.atom P) du uu (flagT k) (.integer p) (.integer q) (.integer dl) (.integer dh) i =
        .ok (.atom "true") := by
  have range := given_significant_range a b p q hb hq
  obtain ⟨r, X, W, hr, hsrm, hpm, hdc, hw⟩ := integer_magnitudes z _ m hm range
  obtain ⟨o, y, ho, z2, hy, good⟩ := priority_resolved_steps a b f g h t k nearest mode P m p q dl dh i (.integer z)
    (dec 1 r 0) ht hP hz (priority_chosen_holds _ 1 r 0 X W P hP _ _ f g h _ _ m hsrm hpm hdc hw)
  rw [integer_resolved_parts _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ ho hu hy
    (significant_given_eval a b p q) z2 (rounded_magnitude_eval z r _ _ m hr)]
  exact good

end Elixir.Localize.Utils.DecimalLawsTest
