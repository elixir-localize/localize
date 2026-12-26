module

public import JoinLemmas
public import CurrencyTermsLemmas
public import Lynx
import Lynx.Runner.Elab

@[expose] public section

/-!
The laws `currency_amount_rounded/12` and `currency_integer_rounded/10`:
`Localize.Currency.round/3` and the formatter agree. `amount_terms` finds the
terms chosen, `roundedAmount` is the coefficient both leave at the currency's
places (`increment_amount` on the increment's path and `whole_amount` on the
path without one), `currency_round_eval` evaluates `round/3`, and
`written_amount` evaluates the formatter.
-/

open Lynx

set_option linter.unusedSimpArgs false

namespace Elixir.Localize.Utils.DecimalLawsTest

open Elixir.Localize.Utils.Decimal Elixir.Localize.Number.Format

/-- The options `round/3` is given. -/
def amountOptions (choice mode : Term) : Term :=
  Term.list [.tuple #[.atom "currency_digits", choice], .tuple #[.atom "rounding_mode", mode]]

theorem units_positive (r : Term) (hr : r = .atom "nil" ∨ ∃ u : Int, r = .integer u ∧ 0 ≤ u) :
    ∃ n : Int, 1 ≤ n ∧ «increment_units/1» r = .ok (.integer n) := by
  rcases hr with rfl | ⟨u, rfl, hu⟩
  · exact ⟨1, by omega, by simp [«increment_units/1», Term.isMember, Lynx.Except.guard, pure, Except.pure]⟩
  · by_cases z : u = 0
    · subst z
      exact ⟨1, by omega, by simp [«increment_units/1», Term.isMember, Lynx.Except.guard, pure, Except.pure]⟩
    · exact ⟨u, by omega, by simp [«increment_units/1», Term.isMember, Lynx.Except.guard, z, pure, Except.pure]⟩

/-- `checked_terms/3` passes a currency's digits with its units. -/
theorem checked_units (c r : Term) (d : Int) (d0 : 0 ≤ d) (d1 : d ≤ 6143)
    (hr : r = .atom "nil" ∨ ∃ u : Int, r = .integer u ∧ 0 ≤ u) :
    ∃ n : Int, 1 ≤ n ∧ «increment_units/1» r = .ok (.integer n) ∧
      Elixir.Localize.Currency.«checked_terms/3» c (.integer d) r =
        .ok (.tuple #[.atom "ok", .tuple #[.integer d, .integer n]]) := by
  obtain ⟨n, n1, hn⟩ := units_positive r hr
  obtain ⟨u, hu, eu⟩ := checked_eval c r d d0 d1 hr
  rw [hn] at hu; cases hu
  exact ⟨n, n1, hn, eu⟩

/-- The terms chosen for a currency, as the specification and `rounding_terms/2` give them. -/
theorem amount_terms (currency choice mode : Term) (hc : «currency?/1» currency = .ok Term.true)
    (ht : «currency_choice?/1» choice = .ok Term.true) :
    ∃ d u : Int, 0 ≤ d ∧ d ≤ 6143 ∧ 1 ≤ u ∧
      «chosen_terms/2» currency choice = .ok (.tuple #[.integer d, .integer u]) ∧
      Elixir.Localize.Currency.«rounding_terms/2» currency (amountOptions choice mode) =
        .ok (.tuple #[.atom "ok", .tuple #[.integer d, .integer u]]) := by
  obtain ⟨entries, d, k, r, q, i, rfl, fs, fd, d0, d1, fr, hr, fk, k0, k1, fq, hq, fi, hi⟩ := currency_of _ hc
  obtain ⟨u, u1, hu, eu⟩ := checked_units (.map entries) r d d0 d1 hr
  obtain ⟨v, v1, hv, ev⟩ := checked_units (.map entries) q k k0 k1 hq
  have iso : ∀ n : Int, 0 ≤ n → n ≤ 6143 → Elixir.Localize.Currency.«checked_terms/3» (.map entries)
      (.integer n) (.integer 0) = .ok (.tuple #[.atom "ok", .tuple #[.integer n, .integer 1]]) := by
    intro n n0 n1
    obtain ⟨w, _, hw, ew⟩ := checked_units (.map entries) (.integer 0) n n0 n1 (.inr ⟨0, rfl, by omega⟩)
    have w1 : w = 1 := by
      simpa [«increment_units/1», Term.isMember, Lynx.Except.guard, pure, Except.pure, eq_comm] using hw
    rw [ew, w1]
  have goal : ∀ (x y : Int) (chosen : Term), 
      (choice = .atom "nil" ∧ chosen = .atom "accounting" ∨ choice ≠ .atom "nil" ∧ choice ≠ .atom "false" ∧ chosen = choice) →
      Elixir.Localize.Currency.«currency_terms/2» (.map entries) chosen =
        .ok (.tuple #[.atom "ok", .tuple #[.integer x, .integer y]]) →
      Elixir.Localize.Currency.«rounding_terms/2» (.map entries) (amountOptions choice mode) =
        .ok (.tuple #[.atom "ok", .tuple #[.integer x, .integer y]]) := by
    intro x y chosen given terms
    have struct_eval : Elixir.Localize.Currency.«currency_struct/1» (.map entries) =
        .ok (.tuple #[.atom "ok", .map entries]) := by
      simp [Elixir.Localize.Currency.«currency_struct/1», Term.getMapKeys_map, List.mapM_cons, List.mapM_nil, fs,
        pure, Except.pure]
    rcases given with ⟨rfl, rfl⟩ | ⟨h1, h2, rfl⟩ <;>
      simp_all [amountOptions, Elixir.Localize.Currency.«rounding_terms/2»,
        Elixir.Localize.Currency.«currency_digits_choice/1», Elixir.Keyword.«get/2», Elixir.Keyword.«get/3»,
        Erlang.lists.«keyfind/3», Term.list, struct_eval, terms,
        Term.isMember, Lynx.Except.guard, Lynx.Except.andAlso, Lynx.Except.orElse,
        Erlang.erlang.«==/2», Erlang.erlang.«=:=/2», Erlang.erlang.«is_list/1», Erlang.erlang.«is_atom/1»,
        Erlang.erlang.«is_tuple/1», Erlang.erlang.«tuple_size/1», Erlang.erlang.«hd/1»,
        Erlang.erlang.«element/2», Term.true, Term.false, pure, Except.pure, bind, Except.bind]
  rcases choice_of _ ht with rfl | rfl | rfl | rfl | ⟨n, rfl, n0, n1⟩
  · exact ⟨d, u, d0, d1, u1, by
      simp [«chosen_terms/2», Term.getMapKeys_map, List.mapM_cons, List.mapM_nil, fd, fr, hu, Term.isMember,
        Lynx.Except.guard, pure, Except.pure, bind, Except.bind], goal d u (.atom "accounting") (.inl ⟨rfl, rfl⟩) (by
      simp [Elixir.Localize.Currency.«currency_terms/2», Term.getMapKeys_map, List.mapM_cons, List.mapM_nil, fs, fd,
        fr, eu, pure, Except.pure, bind, Except.bind])⟩
  · exact ⟨d, u, d0, d1, u1, by
      simp [«chosen_terms/2», Term.getMapKeys_map, List.mapM_cons, List.mapM_nil, fd, fr, hu, Term.isMember,
        Lynx.Except.guard, pure, Except.pure, bind, Except.bind], goal d u _ (.inr ⟨by simp, by simp, rfl⟩) (by
      simp [Elixir.Localize.Currency.«currency_terms/2», Term.getMapKeys_map, List.mapM_cons, List.mapM_nil, fs, fd,
        fr, eu, pure, Except.pure, bind, Except.bind])⟩
  · exact ⟨k, v, k0, k1, v1, by
      simp [«chosen_terms/2», Term.getMapKeys_map, List.mapM_cons, List.mapM_nil, fd, fr, fk, fq, hv, Term.isMember,
        Lynx.Except.guard, pure, Except.pure, bind, Except.bind], goal k v _ (.inr ⟨by simp, by simp, rfl⟩) (by
      simp [Elixir.Localize.Currency.«currency_terms/2», Term.getMapKeys_map, List.mapM_cons, List.mapM_nil, fs, fk,
        fq, ev, pure, Except.pure, bind, Except.bind])⟩
  · rcases hi with rfl | ⟨n, rfl, n0, n1⟩
    · exact ⟨d, 1, d0, d1, by omega, by
        simp [«chosen_terms/2», Term.getMapKeys_map, List.mapM_cons, List.mapM_nil, fd, fi, Term.isMember, fr, fk, fq,
          Lynx.Except.guard, pure, Except.pure, bind, Except.bind], goal d 1 _ (.inr ⟨by simp, by simp, rfl⟩) (by
        simp [Elixir.Localize.Currency.«currency_terms/2», Term.getMapKeys_map, List.mapM_cons, List.mapM_nil, fs, fd,
          fi, iso d d0 d1, pure, Except.pure, bind, Except.bind])⟩
    · exact ⟨n, 1, n0, n1, by omega, by
        simp [«chosen_terms/2», Term.getMapKeys_map, List.mapM_cons, List.mapM_nil, fd, fi, Term.isMember, fr, fk, fq,
          Lynx.Except.guard, pure, Except.pure, bind, Except.bind], goal n 1 _ (.inr ⟨by simp, by simp, rfl⟩) (by
        simp [Elixir.Localize.Currency.«currency_terms/2», Term.getMapKeys_map, List.mapM_cons, List.mapM_nil, fs, fd,
          fi, iso n n0 n1, pure, Except.pure, bind, Except.bind])⟩
  · exact ⟨n, 1, n0, n1, by omega, by
      simp [«chosen_terms/2», Term.getMapKeys_map, List.mapM_cons, List.mapM_nil, fd, fi, Term.isMember, fr, fk, fq,
        Lynx.Except.guard, pure, Except.pure, bind, Except.bind], goal n 1 _ (.inr ⟨by simp, by simp, rfl⟩) (by
      simp [Elixir.Localize.Currency.«currency_terms/2», Term.getMapKeys_map, List.mapM_cons, List.mapM_nil, fs,
        Term.isMember, Lynx.Except.guard, Lynx.Except.andAlso, Erlang.erlang.«is_integer/1», Erlang.erlang.«>=/2»,
        Erlang.erlang.«=</2», isLE_decide, isGE_decide, n0, n1, Term.true, pure, Except.pure, bind, Except.bind])⟩

/-- The same key order as the amount's: a `Decimal` given, or one made from an integer. -/
def shaped (whole : Bool) (s c e : Int) : Term := if whole then dec0 s c e else dec s c e

/-- The multiple of `sc * 10 ^ b` the mode chooses for `c * 10 ^ a`, in units of the step. -/
def chosenMultiple (m : String) (s : Int) (c : Nat) (a sc b : Int) : Int :=
  let value := (c : Int) * 10 ^ (a - min a b).toNat
  let step := sc * 10 ^ (b - min a b).toNat
  value / step + if awayB m (decide (s = 1)) (value / step) (value % step) step then 1 else 0

theorem chosen_nonneg (m : String) (s : Int) (c : Nat) (a sc b : Int) (hsc : 1 ≤ sc) :
    0 ≤ chosenMultiple m s c a sc b := by
  unfold chosenMultiple
  have hD : 0 < sc * 10 ^ (b - min a b).toNat := Int.mul_pos (by omega) (Int.pow_pos (by decide))
  have hV : 0 ≤ (c : Int) * 10 ^ (a - min a b).toNat := Int.mul_nonneg (by omega) (Int.pow_nonneg (by decide))
  have := Int.ediv_nonneg hV (Int.le_of_lt hD)
  dsimp only; split <;> omega

/-- The exponent `round_to_increment/3` leaves: the increment's for a number below a tenth of its place,
otherwise the smaller of the two. -/
def incExp (w a b : Int) : Int := if w + a < b then b else min a b

theorem incExp_le (w a b : Int) : incExp w a b ≤ b := by
  unfold incExp; split <;> omega

theorem incExp_ge (w a b : Int) : min a b ≤ incExp w a b := by
  unfold incExp; split <;> omega

/-- `round_to_increment/3`, with the coefficient it leaves. -/
theorem increment_value (whole : Bool) (s : Int) (c : Nat) (a sc b w : Int) (m : String) (hm : Seven m)
    (hs : s = 1 ∨ s = -1) (hsc : 1 ≤ sc) (hw : «coefficient_digits/1» (.integer c) = .ok (.integer w))
    (hcw : (c : Int) < 10 ^ w.toNat) (hw1 : 1 ≤ w) :
    «round_to_increment/3» (shaped whole s c a) (dec 1 sc b) (.atom m) =
      .ok (shaped whole s (chosenMultiple m s c a sc b * (sc * 10 ^ (b - incExp w a b).toNat)) (incExp w a b)) := by
  by_cases deep : w + a < b
  · have hX : incExp w a b = b := by simp [incExp, deep]
    rw [hX]
    unfold chosenMultiple
    have hab : min a b = a := Int.min_eq_left (by omega)
    rw [hab]
    generalize hv : (b - a).toNat = v
    have hwv : w.toNat + 1 ≤ v := by omega
    have hpow : (10 : Int) ^ (w.toNat + 1) ≤ 10 ^ v := by
      exact_mod_cast Nat.pow_le_pow_right (by decide) hwv
    have hsucc : (10 : Int) ^ (w.toNat + 1) = 10 ^ w.toNat * 10 := Int.pow_succ _ _
    have hp0 : (0 : Int) ≤ 10 ^ v := Int.pow_nonneg (by decide)
    have hscale : (10 : Int) ^ v ≤ sc * 10 ^ v := by
      have := Int.mul_le_mul_of_nonneg_right hsc hp0
      rwa [Int.one_mul] at this
    have hD : 2 * (c : Int) < sc * 10 ^ v := by omega
    have hq : (c : Int) / (sc * 10 ^ v) = 0 := Int.ediv_eq_zero_of_lt (by omega) (by omega)
    have hr : (c : Int) % (sc * 10 ^ v) = c := Int.emod_eq_of_lt (by omega) (by omega)
    have haw := away_below m (decide (s = 1)) c (sc * 10 ^ v) hD
    have q1 := rounded_quotient_eval m hm s hs 0 c (2 * c + 1) (by omega) (by omega) (by omega)
    have m1 := magnitude_eval m hm s hs
    have hlt : compare (w + a) b = .lt := Int.compare_eq_lt.mpr deep
    have hgt : compare sc 0 = .gt := Int.compare_eq_gt.mpr (by omega)
    simp only [Int.sub_self, Int.toNat_zero, Int.pow_zero, Int.mul_one, Int.sub_self, hq, hr, haw]
    generalize ((0 : Int) + if awayB m (decide (s = 1)) 0 c (2 * c + 1) then 1 else 0) = M at q1 ⊢
    cases whole <;>
      simp [shaped, dec, dec0, «round_to_increment/3», «below_step/4», Term.getMapKeys, Term.mapPut,
        Erlang.erlang.«is_integer/1», Erlang.erlang.«</2», Erlang.erlang.«+/2», hw, hlt,
        Erlang.erlang.«>/2», Erlang.erlang.«*/2», Erlang.erlang.«is_map/1», Erlang.maps.«update/3», Term.mapLookup,
        Lynx.Except.andAlso, m1, q1, hgt]
  · have hX : incExp w a b = min a b := by simp [incExp, deep]
    rw [hX]
    unfold chosenMultiple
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
    have q1 := rounded_quotient_eval m hm s hs ((c : Int) * 10 ^ u / (sc * 10 ^ v))
      ((c : Int) * 10 ^ u % (sc * 10 ^ v)) (sc * 10 ^ v) hq (Int.emod_nonneg _ (by omega))
      (Int.emod_lt_of_pos _ hD)
    have m1 := magnitude_eval m hm s hs
    dsimp only
    generalize ((c : Int) * 10 ^ u / (sc * 10 ^ v) + if awayB m (decide (s = 1))
      ((c : Int) * 10 ^ u / (sc * 10 ^ v)) ((c : Int) * 10 ^ u % (sc * 10 ^ v)) (sc * 10 ^ v) then 1 else 0) = M at q1 ⊢
    have hD0 : sc * 10 ^ v ≠ 0 := by omega
    have hgt : compare sc 0 = .gt := Int.compare_eq_gt.mpr (by omega)
    have hlt : ¬ compare (w + a) b = .lt := by rw [lt_decide]; exact deep
    cases whole <;>
      simp [shaped, dec, dec0, «round_to_increment/3», «at_common_exponent/4», Term.getMapKeys, Term.mapPut,
        min_eval, Erlang.erlang.«is_integer/1», Erlang.erlang.«</2», Erlang.erlang.«+/2», hw, hlt,
        Erlang.erlang.«>/2», Erlang.erlang.«-/2», Erlang.erlang.«*/2», Erlang.erlang.«div/2», Erlang.erlang.«rem/2»,
        Erlang.erlang.«is_map/1», Erlang.maps.«update/3», Term.mapLookup, Lynx.Except.andAlso, hau, hbv, hpu, hpv, hdiv, hmod, m1,
        q1, hgt, hD0]

/-- The coefficient of an amount rounded to `d` places, in steps of `u` of the last. -/
def roundedAmount (m : String) (s : Int) (c : Nat) (e d u : Int) : Int := chosenMultiple m s c e u (-d) * u

theorem amount_nonneg (m : String) (s : Int) (c : Nat) (e d u : Int) (hu : 1 ≤ u) :
    0 ≤ roundedAmount m s c e d u := Int.mul_nonneg (chosen_nonneg m s c e u (-d) hu) (by omega)

/-- With no increment the amount is the coefficient `round/3` leaves. -/
theorem whole_amount (m : String) (s : Int) (c : Nat) (e d : Int) :
    roundedAmount m s c e d 1 = roundedCoef m s c e d := by
  unfold roundedAmount chosenMultiple roundedCoef
  by_cases h : 0 ≤ e + d
  · have h1 : min e (-d) = -d := by omega
    have away : awayB m (decide (s = 1)) ((c : Int) * 10 ^ (e + d).toNat) 0 1 = false := by
      cases x : awayB m (decide (s = 1)) ((c : Int) * 10 ^ (e + d).toNat) 0 1 with
      | false => rfl
      | true => have := away_pos _ _ _ _ _ (by decide) (by decide) x; omega
    simp [h, h1, show e - -d = e + d by omega, away]
  · have h1 : min e (-d) = e := by omega
    simp [h, h1, show -d - e = -(e + d) by omega]

/-- A multiple at its own places or below them is not rounded again. -/
theorem exact_amount (m : String) (s C d : Int) (r : Nat) (e : Int) (he : e ≤ -d)
    (hr : (r : Int) = C * 10 ^ (-d - e).toNat) : roundedCoef m s r e d = C := by
  have hT : (0 : Int) < 10 ^ (-d - e).toNat := Int.pow_pos (by decide)
  unfold roundedCoef
  rw [show -(e + d) = -d - e by omega, hr, Int.mul_ediv_cancel _ (by omega), Int.mul_emod_left]
  by_cases h : 0 ≤ e + d
  · simp [h, show e + d = 0 by omega, show -d - e = 0 by omega]
  · have away : awayB m (decide (s = 1)) C 0 (10 ^ (-d - e).toNat) = false := by
      cases x : awayB m (decide (s = 1)) C 0 (10 ^ (-d - e).toNat) with
      | false => rfl
      | true => have := away_pos _ _ _ _ _ hT (by decide) x; omega
    simp [h, away]

/-- An amount already a multiple of the increment, at the currency's places, is unchanged. -/
theorem amount_again (m : String) (s : Int) (c : Nat) (e d u : Int) (r : Nat) (hu : 1 ≤ u)
    (hr : (r : Int) = roundedAmount m s c e d u) : roundedAmount m s r (-d) d u = r := by
  unfold roundedAmount at hr ⊢
  generalize chosenMultiple m s c e u (-d) = M at hr
  have away : awayB m (decide (s = 1)) M 0 u = false := by
    cases x : awayB m (decide (s = 1)) M 0 u with
    | false => rfl
    | true => have := away_pos _ _ _ _ _ (by omega) (by decide) x; omega
  have hd : (r : Int) / u = M := by rw [hr]; exact Int.mul_ediv_cancel _ (by omega)
  have hm : (r : Int) % u = 0 := by rw [hr]; exact Int.mul_emod_left _ _
  simp [chosenMultiple, hd, hm, away]
  exact hr.symm

/-- What `Localize.Currency.round/3` returns: the amount's sign, its rounded coefficient and as many
places as the currency has. -/
theorem currency_round_eval (A currency choice mode : Term) (whole : Bool) (s : Int) (c : Nat) (e d u : Int)
    (m : String) (hm : Seven m) (hs : s = 1 ∨ s = -1) (hu : 1 ≤ u)
    (hA : Elixir.Localize.Currency.«decimal_amount/1» A = .ok (.tuple #[.atom "ok", shaped whole s c e]))
    (low : -6176 ≤ e) (high : e ≤ 6144) (wide : e + d ≤ 6178)
    (moded : (mode = .atom "nil" ∧ m = "half_even") ∨ mode = .atom m)
    (terms : Elixir.Localize.Currency.«rounding_terms/2» currency (amountOptions choice mode) =
      .ok (.tuple #[.atom "ok", .tuple #[.integer d, .integer u]])) :
    Elixir.Localize.Currency.«round/3» A currency (amountOptions choice mode) =
      .ok (.tuple #[.atom "ok", shaped whole s (roundedAmount m s c e d u) (-d)]) := by
  have valid : Elixir.Localize.Currency.«validate_rounding_mode/1» (.atom m) = .ok (.atom "ok") := by
    rcases hm with rfl | rfl | rfl | rfl | rfl | rfl | rfl <;> rfl
  have fits : Elixir.Localize.Currency.«validate_exponent/2» (shaped whole s c e) (.integer d) = .ok (.atom "ok") := by
    cases whole <;>
      simp [shaped, dec, dec0, Elixir.Localize.Currency.«validate_exponent/2», Term.getMapKeys, Term.isMember,
        Lynx.Except.guard, Lynx.Except.andAlso, Erlang.erlang.«is_integer/1», Erlang.erlang.«>=/2»,
        Erlang.erlang.«=</2», Erlang.erlang.«+/2», isLE_decide, isGE_decide, low, high, wide, Term.true, Term.false,
        pure, Except.pure]
  have hstep := new3_eval 1 u (-d) (Or.inl rfl) (by omega)
  obtain ⟨w, hw, hw1, hcw⟩ := coefficient_bound c
  have rounds := increment_value whole s c e u (-d) w m hm hs hu hw hcw hw1
  have divided : Elixir.Localize.Currency.«round_decimal/4» (shaped whole s c e) (.integer d) (.integer u) (.atom m) =
      .ok (shaped whole s (roundedAmount m s c e d u) (-d)) := by
    have open_step : Elixir.Localize.Currency.«round_decimal/4» (shaped whole s c e) (.integer d) (.integer u)
        (.atom m) = Elixir.Localize.Currency.«at_exponent/2» (shaped whole s (chosenMultiple m s c e u (-d) *
          (u * 10 ^ (-d - incExp w e (-d)).toNat)) (incExp w e (-d))) (.integer (-d)) := by
      cases whole <;> simp only [shaped, Bool.false_eq_true, ↓reduceIte] at rounds ⊢ <;>
        simp only [dec, dec0] at rounds hstep ⊢ <;>
        simp [Elixir.Localize.Currency.«round_decimal/4», Term.getMapKeys, Term.isMember, Lynx.Except.guard,
          Erlang.erlang.«-/1», hstep, rounds]
    rw [open_step]
    unfold roundedAmount
    have hM := chosen_nonneg m s c e u (-d) hu
    generalize chosenMultiple m s c e u (-d) = M at hM
    by_cases below : incExp w e (-d) < -d
    · have h1 : incExp w e (-d) = e := by unfold incExp at below ⊢; split at below <;> simp_all <;> omega
      replace below : e < -d := by omega
      have hp := pow_ten (-d - e).toNat
      rw [show (((-d - e).toNat : Nat) : Int) = -d - e by omega] at hp
      have hT : (0 : Int) < 10 ^ (-d - e).toNat := Int.pow_pos (by decide)
      have hq : Int.tdiv (M * (u * 10 ^ (-d - e).toNat)) (10 ^ (-d - e).toNat) = M * u := by
        rw [← Int.mul_assoc, Int.tdiv_eq_ediv_of_nonneg (Int.mul_nonneg (Int.mul_nonneg hM (by omega)) (by omega))]
        exact Int.mul_ediv_cancel _ (by omega)
      rw [h1]
      cases whole <;>
        simp [shaped, dec, dec0, Elixir.Localize.Currency.«at_exponent/2», Term.getMapKeys, Term.mapPut,
          Lynx.Except.guard, Erlang.erlang.«</2», Erlang.erlang.«-/2», Erlang.erlang.«div/2», Erlang.erlang.«is_map/1»,
          Erlang.maps.«update/3», Term.mapLookup, lt_decide, below, hp, hq, show (10 : Int) ^ (-d - e).toNat ≠ 0 by omega, Term.true]
    · have h1 : incExp w e (-d) = -d := by have := incExp_le w e (-d); omega
      rw [h1]
      cases whole <;>
        simp [shaped, dec, dec0, Elixir.Localize.Currency.«at_exponent/2», Term.getMapKeys,
          Lynx.Except.guard, Erlang.erlang.«</2», lt_decide, Term.false, pure, Except.pure]
  have got : Elixir.Keyword.«get/2» (amountOptions choice mode) (.atom "rounding_mode") = .ok mode := by
    simp [amountOptions, Elixir.Keyword.«get/2», Elixir.Keyword.«get/3», Erlang.lists.«keyfind/3», Term.list,
      Lynx.Except.guard, Lynx.Except.andAlso, Erlang.erlang.«is_list/1», Erlang.erlang.«is_atom/1», Term.true,
      Erlang.erlang.«==/2», Term.compare, pure, Except.pure]
  have named : m ≠ "nil" ∧ m ≠ "false" := by
    rcases hm with rfl | rfl | rfl | rfl | rfl | rfl | rfl <;> decide
  have not_nil : Erlang.erlang.«==/2» (.atom m) (.atom "nil") = .ok (.atom "false") := by
    rcases hm with rfl | rfl | rfl | rfl | rfl | rfl | rfl <;> rfl
  have keyword : ∀ {α : Type} (f g : Unit → Except Lynx.Exception α),
      Lynx.Except.guard (Lynx.Except.orElse (Erlang.erlang.«==/2» (amountOptions choice mode) Term.nil)
        (Lynx.Except.andAlso (Erlang.erlang.«is_list/1» (amountOptions choice mode)) (do
          let a ← Erlang.erlang.«hd/1» (amountOptions choice mode)
          Lynx.Except.andAlso (Erlang.erlang.«is_tuple/1» a) (do
            let b ← Erlang.erlang.«hd/1» (amountOptions choice mode)
            let n ← Erlang.erlang.«tuple_size/1» b
            Lynx.Except.andAlso (Erlang.erlang.«==/2» n (.integer 2)) (do
              let c ← Erlang.erlang.«hd/1» (amountOptions choice mode)
              let k ← Erlang.erlang.«element/2» (.integer 1) c
              Erlang.erlang.«is_atom/1» k))))) f g = f () := by
    intro α f g
    simp [amountOptions, Term.list, Lynx.Except.guard, Lynx.Except.andAlso, Lynx.Except.orElse,
      Erlang.erlang.«==/2», Erlang.erlang.«is_list/1», Erlang.erlang.«is_atom/1», Erlang.erlang.«is_tuple/1»,
      Erlang.erlang.«tuple_size/1», Erlang.erlang.«hd/1», Erlang.erlang.«element/2», Term.true, Term.false,
      pure, Except.pure, bind, Except.bind]
  simp only [Elixir.Localize.Currency.«round/3», keyword, got]
  rcases moded with ⟨rfl, rfl⟩ | rfl <;>
    simp [Term.isMember, Lynx.Except.guard, named, not_nil, hA, valid, terms, fits, divided, Term.true,
      Term.false, pure, Except.pure, bind, Except.bind]

end Elixir.Localize.Utils.DecimalLawsTest
