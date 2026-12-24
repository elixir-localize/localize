module

public import AmountLemmas
public import Lynx
import Lynx.Runner.Elab

@[expose] public section

/-!
The formatter's half of `currency_amount_rounded/12` and
`currency_integer_rounded/10`, and the laws. `currency_rounding_eval` is what
the options resolve to in a currency format, `decimal_shown` and
`integer_shown` write an amount as the digits of its rounded coefficient, and
`amount_agrees` and `integer_agrees` are the laws.
-/

open Lynx

set_option linter.unusedSimpArgs false

namespace Elixir.Localize.Utils.DecimalLawsTest

open Elixir.Localize.Utils.Decimal Elixir.Localize.Number.Format

/-- The tuple the formatter writes for the magnitude `V` at `d` places. -/
def shownAs (V : Term) (d imin imax : Int) (m : String) (strip : Bool) : Except Lynx.Exception Term :=
  Elixir.Localize.Utils.Math.«fraction_digits/5» V (.integer d) (.integer d) (.atom m) (boolAtom strip) >>= fun f =>
    Elixir.Localize.Utils.Digits.«output_tuple/1» (.tuple #[f, .integer 0]) >>=
    fun t => Elixir.Localize.Utils.Digits.«pad_integer/2» t (.integer imin) >>=
    fun t => Elixir.Localize.Utils.Digits.«truncate_integer/2» t (.integer imax)

/-- Magnitudes that round to one coefficient are written alike. -/
theorem shown_same (r n : Nat) (e a d imin imax : Int) (m : String) (strip : Bool) (hm : Seven m)
    (h1 : e + d ≤ 6178) (h2 : a + d ≤ 6178) (same : roundedCoef m 1 r e d = roundedCoef m 1 n a d) :
    shownAs (dec 1 r e) d imin imax m strip = shownAs (dec 1 n a) d imin imax m strip := by
  have e1 := round_eval 1 r e d m hm (Or.inl rfl) h1
  have e2 := round_eval 1 n a d m hm (Or.inl rfl) h2
  rw [same] at e1
  simp only [shownAs, Elixir.Localize.Utils.Math.«fraction_digits/5», round_fraction_eval, e1, e2]

/-- The increment a currency's terms give. -/
def amountIncrement (d u : Int) : Term := if u = 1 then .integer 0 else dec 1 u (-d)

theorem amount_increment_eval (d u : Int) :
    Rounding.«exact_increment/1» (amountIncrement d u) = .ok (stepT (if u = 1 then 0 else u) (-d)) := by
  unfold amountIncrement
  by_cases one : u = 1
  · simp only [one, ↓reduceIte]; rw [exact_integer]; simp [stepT]
  · simp only [one, ↓reduceIte]; rw [exact_decimal]; rfl

/-- What a currency format's options resolve to: the currency's places, its increment and the mode. -/
theorem currency_rounding_eval (d u dl dh : Int) (mode I n : Term) (m : String) (hu : 1 ≤ u)
    (moded : (mode = .atom "nil" ∧ m = "half_even") ∨ mode = .atom m) (hm : Seven m) :
    «currency_rounding/4» (.tuple #[.integer d, .integer u]) mode
        (.tuple #[.tuple #[.integer dl, .integer dh], I]) n =
      .ok (.tuple #[fractionT d d (givenT none none (some d)), amountIncrement d u, .atom m]) := by
  obtain ⟨o, e, ho, -, -, -, -, -, H, hr⟩ := resolve_eval none none none none none (some (d, u)) true (.atom "nil")
    mode (.atom "nil") (.tuple #[.tuple #[.integer 0, .integer 0], .tuple #[.integer dl, .integer dh], I]) n
  have filled_in : filled none none none (defaultDigits (some (d, u)) true) = (none, none, some d) := rfl
  rw [filled_in] at H
  have digits := digits_fraction H (Or.inl rfl) dl dh n
  have both : bounds none none (some d) dl dh = (d, d) := rfl
  rw [both] at digits
  have mode_eval : Rounding.«mode/1» mode = .ok (.atom m) := by
    rcases moded with ⟨rfl, rfl⟩ | rfl
    · rfl
    · rcases hm with rfl | rfl | rfl | rfl | rfl | rfl | rfl <;> rfl
  have increment : Rounding.«increment/3» (.atom "nil") (termsT (some (d, u))) I = .ok (amountIncrement d u) := by
    by_cases one : u = 1
    · subst one; rfl
    · have hnew := new3_eval 1 u (-d) (Or.inl rfl) (by omega)
      simp [Rounding.«increment/3», termsT, one, Erlang.erlang.«-/1», hnew, amountIncrement]
  rw [parameters_eval H, digits, increment, mode_eval] at hr
  simp only [opt, givenT, termsT, flagT] at ho hr
  simp only [«currency_rounding/4», ho, bind, Except.bind]
  simpa [fractionT, givenT, opt, bind, Except.bind, pure, Except.pure] using hr

theorem swapped_multiple (m : String) (hm : Seven m) (s : Int) (hs : s = 1 ∨ s = -1) (c : Nat) (a sc b : Int) :
    chosenMultiple (swap m s) 1 c a sc b = chosenMultiple m s c a sc b := by
  unfold chosenMultiple
  dsimp only
  rw [away_magnitude m hm s hs]

/-- The increment step on an amount's magnitude leaves one that rounds to the amount's coefficient. -/
theorem amount_step (V : Term) (s : Int) (c : Nat) (e d u : Int) (m : String) (hm : Seven m) (hs : s = 1 ∨ s = -1)
    (hu : 1 ≤ u) (wide : e + d ≤ 6178) (hV : V = dec 1 c e ∨ (V = .integer c ∧ e = 0)) :
    ∃ (V' : Term) (r : Nat) (a : Int),
      Rounding.«round_to_increment/3» V (stepT (if u = 1 then 0 else u) (-d)) (.atom (swap m s)) = .ok V' ∧
      (V' = dec 1 r a ∨ (V = .integer c ∧ V' = V ∧ r = c ∧ a = 0)) ∧ a + d ≤ 6178 ∧
      roundedCoef (swap m s) 1 r a d = roundedAmount m s c e d u := by
  by_cases one : u = 1
  · subst one
    refine ⟨V, c, e, ?_, ?_, wide, ?_⟩
    · simp [Rounding.«round_to_increment/3», stepT, Lynx.Except.guard, Erlang.erlang.«==/2», pure, Except.pure]
    · rcases hV with rfl | ⟨rfl, rfl⟩
      · exact Or.inl rfl
      · exact Or.inr ⟨rfl, rfl, rfl, rfl⟩
    · rw [whole_amount, roundedCoef_magnitude m hm s hs]
  · obtain ⟨w, hw, hw1, hcw⟩ := coefficient_bound c
    have value := increment_value false 1 c e u (-d) w (swap m s) (swap_seven m hm s hs) (Or.inl rfl) hu hw hcw hw1
    rw [swapped_multiple m hm s hs] at value
    have hM := chosen_nonneg m s c e u (-d) hu
    have hXle := incExp_le w e (-d)
    have hXge := incExp_ge w e (-d)
    obtain ⟨r, hr⟩ := Int.eq_ofNat_of_zero_le (show 0 ≤ chosenMultiple m s c e u (-d) *
      (u * 10 ^ (-d - incExp w e (-d)).toNat) from
      Int.mul_nonneg hM (Int.mul_nonneg (by omega) (Int.pow_nonneg (by decide))))
    rw [hr] at value
    have dV : Rounding.«to_decimal/1» V = .ok (dec 1 c e) := by
      rcases hV with rfl | ⟨rfl, rfl⟩
      · simp [Rounding.«to_decimal/1», dec, Term.getMapKeys, pure, Except.pure]
      · have hlt : ¬ compare (c : Int) 0 = .lt := by rw [lt_decide]; omega
        have := new3_eval 1 c 0 (Or.inl rfl) (by omega)
        simp [Rounding.«to_decimal/1», Term.getMapKeys, Lynx.Except.guard, Erlang.erlang.«is_integer/1»,
          Erlang.erlang.«</2», Lynx.Except.andAlso, hlt, this]
    refine ⟨dec 1 r (incExp w e (-d)), r, incExp w e (-d), ?_, Or.inl rfl, by omega, ?_⟩
    · have hne : u ≠ 0 := by omega
      simp only [shaped, Bool.false_eq_true, ↓reduceIte] at value
      simp only [dec] at dV value ⊢
      simp [Rounding.«round_to_increment/3», stepT, one, hne, dec, dV, value]
    · apply exact_amount _ _ _ _ _ _ (by omega)
      rw [← hr]; unfold roundedAmount; rw [Int.mul_assoc]

/-- `written/5` with a currency's rounding, once the amount's magnitude and sign are known. -/
theorem written_amount (A V : Term) (s : Int) (c : Nat) (e d u imin imax : Int) (g : Term) (m : String)
    (strip : Bool) (hm : Seven m) (hs : s = 1 ∨ s = -1) (hu : 1 ≤ u) (wide : e + d ≤ 6178)
    (hV : V = dec 1 c e ∨ (V = .integer c ∧ e = 0)) (exact : Rounding.«exact/1» A = .ok A)
    (scaled : Rounding.«scaled_magnitude/2» A (.integer 1) = .ok V)
    (negative : Rounding.«negative?/1» A = .ok (boolAtom (decide (s < 0)))) :
    ∃ (V' : Term) (r : Nat) (a : Int),
      «currency_written/3» A (.tuple #[fractionT d d g, amountIncrement d u, .atom m])
        (.tuple #[boolAtom strip, .tuple #[.integer imin, .integer imax]]) =
          shownAs V' d imin imax (swap m s) strip ∧
      (V' = dec 1 r a ∨ (V = .integer c ∧ V' = V ∧ r = c ∧ a = 0)) ∧ a + d ≤ 6178 ∧
      roundedCoef (swap m s) 1 r a d = roundedAmount m s c e d u := by
  obtain ⟨V', r, a, h1, h2, h3, h4⟩ := amount_step V s c e d u m hm hs hu wide hV
  refine ⟨V', r, a, ?_, h2, h3, h4⟩
  have hinc := amount_increment_eval d u
  have hswap := swapped_eval m hm s hs
  have b : Rounding.«fraction_bounds/3» (fractionT d d g) V' (stepT (if u = 1 then 0 else u) (-d)) =
      .ok (.tuple #[.integer d, .integer d]) := by
    simp [Rounding.«fraction_bounds/3», fractionT, pure, Except.pure]
  have significant : Rounding.«round_to_significant/3» V (fractionT d d g) (.atom (swap m s)) = .ok V := by
    simp [Rounding.«round_to_significant/3», fractionT, pure, Except.pure]
  simp only [«currency_written/3», Rounding.«written/5», Rounding.«magnitude_rounding/2», Rounding.«rounded/2»,
    exact, scaled, negative, hinc, hswap, significant, h1, Rounding.«digit_tuple/4», Rounding.«output/5», b, bind, Except.bind, pure,
    Except.pure, shownAs]

/-- The rounded amount is the multiple the mode chooses, with the currency's places. -/
theorem amount_rounded_holds (whole : Bool) (s : Int) (c : Nat) (e d u : Int) (D I : Term) (m : String)
    (hm : Seven m) (hs : s = 1 ∨ s = -1) (hu : 1 ≤ u) :
    «amount_rounded?/4» (shaped whole s (roundedAmount m s c e d u) (-d)) (.tuple #[.integer s, .integer c, .integer e])
      (.tuple #[.integer d, .integer u]) (.tuple #[D, I, .atom m]) = .ok (.atom "true") := by
  obtain ⟨w, hw, hw1, hcw⟩ := coefficient_bound c
  have law := increment_holds s c e u (-d) m hu hm hs
  have value := increment_value false s c e u (-d) w m hm hs hu hw hcw hw1
  simp only [shaped, Bool.false_eq_true, ↓reduceIte] at value
  simp only [«increment_chooses_multiple:ensures/6», new3_eval s c e hs (by omega),
    new3_eval 1 u (-d) (Or.inl rfl) (by omega), value, bind, Except.bind] at law
  have hM := chosen_nonneg m s c e u (-d) hu
  have hXle := incExp_le w e (-d)
  have hunit : ∀ D C : Int, «increment_unit/6» (.integer c) (.integer e) (.integer u) (.integer (-d))
      (.integer D) (.integer C) =
        .ok (.tuple #[.integer (if w + e < -d then u else D), .integer (if w + e < -d then -d else C)]) := by
    intro D C
    by_cases deep : w + e < -d
    · have hlt : compare (w + e) (-d) = .lt := Int.compare_eq_lt.mpr deep
      simp [«increment_unit/6», hw, Erlang.erlang.«</2», Erlang.erlang.«+/2», hlt, deep]
    · have hlt : ¬ compare (w + e) (-d) = .lt := by rw [lt_decide]; exact deep
      simp [«increment_unit/6», hw, Erlang.erlang.«</2», Erlang.erlang.«+/2», hlt, deep]
  have hX : (if w + e < -d then -d else min e (-d)) = incExp w e (-d) := rfl
  have hq := ten_to_power (-d - min e (-d)).toNat
  rw [show (((-d - min e (-d)).toNat : Nat) : Int) = -d - min e (-d) by omega] at hq
  have hp := ten_to_power (-d - incExp w e (-d)).toNat
  rw [show (((-d - incExp w e (-d)).toNat : Nat) : Int) = -d - incExp w e (-d) by omega] at hp
  have shape : roundedAmount m s c e d u * 10 ^ (-d - incExp w e (-d)).toNat =
      chosenMultiple m s c e u (-d) * (u * 10 ^ (-d - incExp w e (-d)).toNat) := by
    unfold roundedAmount; rw [Int.mul_assoc]
  have hnew := new3_eval s (roundedAmount m s c e d u * 10 ^ (-d - incExp w e (-d)).toNat) (incExp w e (-d)) hs
    (Int.mul_nonneg (amount_nonneg m s c e d u hu) (Int.pow_nonneg (by decide)))
  rw [← shape] at law
  generalize roundedAmount m s c e d u = C at hnew law ⊢
  cases whole <;>
    simp [shaped, dec, dec0, «amount_rounded?/4», Term.getMapKeys, Erlang.erlang.«-/1», Erlang.erlang.«-/2»,
      min_eval, hq, hp, hunit, hX, Erlang.erlang.«*/2», hnew, Lynx.Except.andAlso, Erlang.erlang.«==/2», Term.compare,
      Term.true] <;>
    simpa [dec, Term.true] using law

/-- A tuple with the digits of the rounded coefficient is what the specification asks of the formatter. -/
theorem amount_written_holds (whole : Bool) (T z : Term) (s C d u imin imax : Int) (strip : Bool) (hC : 0 ≤ C)
    (h1 : «digit_tuple?/8» T (.integer 1) (dec 1 C (-d)) (.integer d) (.integer d) (boolAtom strip)
      (.integer 0) (.tuple #[.integer imin, .integer imax]) = .ok Term.true)
    (h2 : Rounding.«zero?/1» T = .ok z)
    (h3 : («kept/3» (dec 1 C (-d)) (.integer d) (.integer imax) >>= fun k => «zero_coefficient?/1» k) = .ok z) :
    «amount_written?/4» T (shaped whole s C (-d)) (.tuple #[.integer d, .integer u])
      (.tuple #[boolAtom strip, .tuple #[.integer imin, .integer imax]]) = .ok (.atom "true") := by
  have hnew := new3_eval 1 C (-d) (Or.inl rfl) hC
  have self := equal_self z
  cases hk : «kept/3» (dec 1 C (-d)) (.integer d) (.integer imax) with
  | error x => rw [hk] at h3; simp at h3
  | ok k =>
    rw [hk] at h3
    simp only [bind, Except.bind] at h3
    have parts : Term.getMapKeys [.atom "__struct__", .atom "coef", .atom "exp"] (shaped whole s C (-d)) =
        [.atom "Elixir.Decimal", .integer C, .integer (-d)] := by
      cases whole <;> simp [shaped, dec, dec0, Term.getMapKeys]
    cases whole <;> simp only [shaped, Bool.false_eq_true, ↓reduceIte] at parts ⊢ <;>
      simp only [dec, dec0] at parts ⊢ <;>
      simp only [dec, Term.true] at hnew h1 hk <;>
      simp [«amount_written?/4», parts, hnew, h1, h2, hk, h3, self, Lynx.Except.andAlso, Term.true]

/-- The tuple shown for an amount, with the digits of its rounded coefficient. -/
theorem shown_digits (V' : Term) (s : Int) (c r : Nat) (e a d u imin imax : Int) (m : String) (strip : Bool)
    (hm : Seven m) (hs : s = 1 ∨ s = -1) (d0 : 0 ≤ d) (room : a + d ≤ 6178)
    (hV : V' = dec 1 r a ∨ (V' = .integer r ∧ a = 0))
    (same : roundedCoef (swap m s) 1 r a d = roundedAmount m s c e d u)
    (hmin : 0 ≤ imin) (hmax : 0 ≤ imax) (hle : imax = 0 ∨ imin ≤ imax) :
    ∃ T z : Term, shownAs V' d imin imax (swap m s) strip = .ok T ∧
      «digit_tuple?/8» T (.integer 1) (dec 1 (roundedAmount m s c e d u) (-d)) (.integer d) (.integer d)
        (boolAtom strip) (.integer 0) (.tuple #[.integer imin, .integer imax]) = .ok Term.true ∧
      Rounding.«zero?/1» T = .ok z ∧
      («kept/3» (dec 1 (roundedAmount m s c e d u) (-d)) (.integer d) (.integer imax) >>=
        fun k => «zero_coefficient?/1» k) = .ok z := by
  rw [← same]
  rcases hV with rfl | ⟨rfl, rfl⟩
  · exact decimal_tuple r a d d imin imax _ strip (swap_seven m hm s hs) d0 (Int.le_refl d) hmin hmax hle
  · exact integer_tuple r d d imin imax _ strip d0 (Int.le_refl d) hmin hmax hle

theorem decimal_parts (s c e : Int) :
    Rounding.«exact/1» (dec s c e) = .ok (dec s c e) ∧
    Rounding.«negative?/1» (dec s c e) = .ok (boolAtom (decide (s < 0))) := by
  constructor
  · simp [Rounding.«exact/1», dec, pure, Except.pure]
  · simp [Rounding.«negative?/1», dec, Term.getMapKeys, below_zero s]

/-- The law of a `Decimal` amount. -/
theorem amount_agrees (currency choice mode I : Term) (s : Int) (c : Nat) (e d u dl dh imin imax : Int) (m : String)
    (strip : Bool) (hm : Seven m) (hs : s = 1 ∨ s = -1) (hu : 1 ≤ u) (d0 : 0 ≤ d)
    (low : -6176 ≤ e) (high : e ≤ 6144) (wide : e + d ≤ 6178)
    (moded : (mode = .atom "nil" ∧ m = "half_even") ∨ mode = .atom m)
    (chosen : «chosen_terms/2» currency choice = .ok (.tuple #[.integer d, .integer u]))
    (terms : Elixir.Localize.Currency.«rounding_terms/2» currency (amountOptions choice mode) =
      .ok (.tuple #[.atom "ok", .tuple #[.integer d, .integer u]]))
    (hmin : 0 ≤ imin) (hmax : 0 ≤ imax) (hle : imax = 0 ∨ imin ≤ imax) :
    «currency_amount_rounded:ensures/12» (.integer s) (.integer c) (.integer e) currency choice mode
      (.integer dl) (.integer dh) I (boolAtom strip) (.integer imin) (.integer imax) = .ok (.atom "true") := by
  have hnew := new3_eval s c e hs (by omega)
  have finite : Elixir.Localize.Currency.«decimal_amount/1» (dec s c e) =
      .ok (.tuple #[.atom "ok", shaped false s c e]) := by
    rcases hs with rfl | rfl <;>
      simp [shaped, dec, Elixir.Localize.Currency.«decimal_amount/1», Term.getMapKeys, Term.isMember,
        Lynx.Except.guard, Lynx.Except.andAlso, Lynx.Except.orElse, Lynx.Except.tryWith, Erlang.erlang.«is_integer/1»,
        Erlang.erlang.«>=/2», isGE_decide, Erlang.erlang.«=:=/2», Term.true, Term.false, pure, Except.pure]
  have round := currency_round_eval (dec s c e) currency choice mode false s c e d u m hm hs hu finite low high wide
    moded terms
  have rounding := currency_rounding_eval d u dl dh mode I (dec s c e) m hu moded hm
  have holds := amount_rounded_holds false s c e d u (fractionT d d (givenT none none (some d))) (amountIncrement d u)
    m hm hs hu
  obtain ⟨C, hC⟩ := Int.eq_ofNat_of_zero_le (amount_nonneg m s c e d u hu)
  have again := amount_again m s c e d u C hu hC.symm
  obtain ⟨V1, r1, a1, w1, v1, p1, q1⟩ := written_amount (dec s c e) (dec 1 c e) s c e d u imin imax
    (givenT none none (some d)) m strip hm hs hu wide (Or.inl rfl) (decimal_parts s c e).1
    (by have := scaled_decimal s c e 1 (by omega); simpa using this) (decimal_parts s c e).2
  obtain ⟨V2, r2, a2, w2, v2, p2, q2⟩ := written_amount (dec s C (-d)) (dec 1 C (-d)) s C (-d) d u imin imax
    (givenT none none (some d)) m strip hm hs hu (by omega) (Or.inl rfl) (decimal_parts s C (-d)).1
    (by have := scaled_decimal s C (-d) 1 (by omega); simpa using this) (decimal_parts s C (-d)).2
  have v1 : V1 = dec 1 r1 a1 := by rcases v1 with h | ⟨h, -⟩; exact h; simp [dec] at h
  have v2 : V2 = dec 1 r2 a2 := by rcases v2 with h | ⟨h, -⟩; exact h; simp [dec] at h
  subst v1; subst v2
  have alike := shown_same r1 r2 a1 a2 d imin imax (swap m s) strip (swap_seven m hm s hs) p1 p2
    (by rw [q1, q2, again, hC])
  obtain ⟨T, z, t1, t2, t3, t4⟩ := shown_digits (dec 1 r1 a1) s c r1 e a1 d u imin imax m strip hm hs d0 p1
    (Or.inl rfl) q1 hmin hmax hle
  have written := amount_written_holds false T z s (roundedAmount m s c e d u) d u imin imax strip
    (amount_nonneg m s c e d u hu) t2 t3 t4
  rw [t1] at w1
  rw [← alike, t1] at w2
  rw [hC] at round holds written
  have same : Erlang.erlang.«=:=/2» T T = .ok (.atom "true") := by simp [Erlang.erlang.«=:=/2», Term.true]
  simp only [shaped, Bool.false_eq_true, ↓reduceIte] at round holds written
  simp only [«currency_amount_rounded:ensures/12», hnew, bind, Except.bind]
  simp only [amountOptions, Term.list] at round
  simp only [Term.list, round, chosen, «amount_agrees?/5», hnew, rounding, w1, w2, holds, written, same,
    Lynx.Except.andAlso, bind, Except.bind]

/-- The law of an integer amount. -/
theorem integer_agrees (currency choice mode I : Term) (z d u dl dh imin imax : Int) (m : String)
    (strip : Bool) (hm : Seven m) (hu : 1 ≤ u) (d0 : 0 ≤ d) (d1 : d ≤ 6143)
    (moded : (mode = .atom "nil" ∧ m = "half_even") ∨ mode = .atom m)
    (chosen : «chosen_terms/2» currency choice = .ok (.tuple #[.integer d, .integer u]))
    (terms : Elixir.Localize.Currency.«rounding_terms/2» currency (amountOptions choice mode) =
      .ok (.tuple #[.atom "ok", .tuple #[.integer d, .integer u]]))
    (hmin : 0 ≤ imin) (hmax : 0 ≤ imax) (hle : imax = 0 ∨ imin ≤ imax) :
    «currency_integer_rounded:ensures/10» (.integer z) currency choice mode
      (.integer dl) (.integer dh) I (boolAtom strip) (.integer imin) (.integer imax) = .ok (.atom "true") := by
  have hs := signOf_cases z
  have finite : Elixir.Localize.Currency.«decimal_amount/1» (.integer z) =
      .ok (.tuple #[.atom "ok", shaped true (signOf z) z.natAbs 0]) := by
    have := new1_eval z
    rw [show (if z < 0 then (-1 : Int) else 1) = signOf z from rfl] at this
    simp [shaped, Elixir.Localize.Currency.«decimal_amount/1», Term.getMapKeys, this, pure, Except.pure]
  have round := currency_round_eval (.integer z) currency choice mode true (signOf z) z.natAbs 0 d u m hm hs hu
    finite (by omega) (by omega) (by omega) moded terms
  have rounding := currency_rounding_eval d u dl dh mode I (.integer z) m hu moded hm
  have holds := amount_rounded_holds true (signOf z) z.natAbs 0 d u (fractionT d d (givenT none none (some d)))
    (amountIncrement d u) m hm hs hu
  have hsw : decide (z < 0) = decide (signOf z < 0) := by
    unfold signOf; by_cases neg : z < 0 <;> simp [neg]
  obtain ⟨V1, r1, a1, w1, v1, p1, q1⟩ := written_amount (.integer z) (.integer z.natAbs) (signOf z) z.natAbs 0 d u
    imin imax (givenT none none (some d)) m strip hm hs hu (by omega) (Or.inr ⟨rfl, rfl⟩)
    (by simp [Rounding.«exact/1», pure, Except.pure])
    (by simp [Rounding.«scaled_magnitude/2», Erlang.erlang.«abs/1», Erlang.erlang.«*/2»])
    (by rw [← hsw]; simp [Rounding.«negative?/1», Term.getMapKeys, below_zero z])
  obtain ⟨T, y, t1, t2, t3, t4⟩ := shown_digits V1 (signOf z) z.natAbs r1 0 a1 d u imin imax m strip hm hs d0 p1
    (by rcases v1 with h | ⟨-, h, rfl, h'⟩; exact Or.inl h; exact Or.inr ⟨h, h'⟩) q1 hmin hmax hle
  have written := amount_written_holds true T y (signOf z) (roundedAmount m (signOf z) z.natAbs 0 d u) d u imin imax
    strip (amount_nonneg m _ _ 0 d u hu) t2 t3 t4
  rw [t1] at w1
  have hsign : «sign_of/1» (.integer z) = .ok (.integer (signOf z)) := by
    unfold signOf
    by_cases neg : z < 0 <;>
      simp [«sign_of/1», Lynx.Except.guard, Erlang.erlang.«</2», lt_decide, neg, pure, Except.pure]
  have habs : Erlang.erlang.«abs/1» (.integer z) = .ok (.integer z.natAbs) := by simp [Erlang.erlang.«abs/1»]
  simp only [«currency_integer_rounded:ensures/10», bind, Except.bind]
  simp only [amountOptions, Term.list] at round
  simp only [Term.list, round, chosen, «integer_agrees?/5», rounding, hsign, habs, w1, holds, written,
    Lynx.Except.andAlso, bind, Except.bind]

/-- The mode `round/3` is given: one of the seven, or `nil` for `:half_even`. -/
theorem amount_mode_of (t : Term) (h : Lynx.Except.orElse (Erlang.erlang.«==/2» t (.atom "nil")) («mode?/1» t) =
    .ok Term.true) : ∃ m, ((t = .atom "nil" ∧ m = "half_even") ∨ t = .atom m) ∧ Seven m := by
  by_cases hn : t = .atom "nil"
  · exact ⟨"half_even", Or.inl ⟨hn, rfl⟩, by unfold Seven; simp⟩
  · have ne : Erlang.erlang.«==/2» t (.atom "nil") = .ok Term.false := by
      cases t <;> simp_all [Erlang.erlang.«==/2»]
    rw [ne] at h
    obtain ⟨m, rfl, named⟩ := mode_of t (by simpa [Lynx.Except.orElse, Term.false, bind, Except.bind] using h)
    exact ⟨m, Or.inr rfl, named⟩

end Elixir.Localize.Utils.DecimalLawsTest
