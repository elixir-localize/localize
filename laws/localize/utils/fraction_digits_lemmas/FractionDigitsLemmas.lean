module

public import Elixir.Localize.Utils.DigitsLawsTest

@[expose] public section

/-!
Lemmas for the group "fraction digits" of `Localize.Utils.DigitsLawsTest`.
`Integer.digits/1` spells a coefficient, the last digit its remainder by
ten. `split_at_point/2` puts the point after the digits and their zeros, at
or before the first digit with leading zeros, or inside the digits
(`point_after`, `point_before`, `point_inside`). `bounded_core` shows that
`fraction_bounded?/5` holds of any split whose digits spell the coefficient
shifted by the fraction's places, with no more than `maximum` of them, and
whose last fraction digit is not zero when there are more than `minimum`:
`pad_fraction/3` adds the zeros up to `minimum` and scales the value by
the same power of ten. `fraction_holds` gives each split those facts; a
reduced coefficient's last digit is not zero.
-/

open Lynx
open Elixir.Localize.Utils.Digits

namespace Elixir.Localize.Utils.DigitsLawsTest

/-- `lists:reverse/1` on a list. -/
theorem reverse1_eval (xs : List Term) : Erlang.lists.«reverse/1» (Term.list xs) = .ok (Term.list xs.reverse) := by
  rcases xs with _ | ⟨a, _ | ⟨b, l⟩⟩
  · simp [Erlang.lists.«reverse/1»]
  · simp [Erlang.lists.«reverse/1»]
  · rcases l with _ | ⟨c, l⟩
    · simp [Erlang.lists.«reverse/1»]
    · have := Erlang.lists.«reverse/2_lists» (c :: l) [b, a]
      simp [Erlang.lists.«reverse/1»] at this ⊢
      simpa using this

/-- `zeros/3` puts `count` copies of `zero` in front of a list. -/
theorem zeros_eval (count : Int) (tail : List Term) (zero : Term) :
    «zeros/3» (.integer count) (Term.list tail) zero =
      .ok (Term.list (List.replicate count.toNat zero ++ tail)) := by
  induction h : count.toNat generalizing count tail with
  | zero =>
    rw [«zeros/3».eq_def]
    have hng : ¬ compare count 0 = Ordering.gt := by rw [Int.compare_eq_gt]; omega
    simp [Erlang.erlang.«>/2», hng]
  | succ n ih =>
    rw [«zeros/3».eq_def]
    have hgt : compare count 0 = Ordering.gt := Int.compare_eq_gt.mpr (by omega)
    have := ih (count - 1) (zero :: tail) (by omega)
    simp [Erlang.erlang.«>/2», hgt, this, List.replicate_succ']

/-- A step of `split_digits/3` while digits remain to be taken. -/
theorem split_step (d : Term) (ds taken : Term) (c : Int) (hc : c ≠ 0) :
    «split_digits/3» (.cons d ds) (.integer c) taken =
      «split_digits/3» ds (.integer (c - 1)) (.cons d taken) := by
  rw [«split_digits/3».eq_def]
  split
  · rename_i heq; simp at heq; omega
  · rename_i heq _; simp at heq; obtain ⟨rfl, rfl⟩ := heq; simp
  · rename_i h1 _; exact absurd rfl (h1 d ds)

/-- `split_digits/3` takes `count` digits onto `taken` and returns the rest. -/
theorem split_eval (digits : List Term) (count : Nat) (taken : List Term) (h : count ≤ digits.length) :
    «split_digits/3» (Term.list digits) (.integer count) (Term.list taken) =
      .ok (.tuple #[Term.list (taken.reverse ++ digits.take count), Term.list (digits.drop count)]) := by
  induction digits generalizing count taken with
  | nil =>
    simp at h; subst h
    rw [«split_digits/3».eq_def]; simp [reverse1_eval]
  | cons d ds ih =>
    cases count with
    | zero => rw [«split_digits/3».eq_def]; simp [reverse1_eval]
    | succ n =>
      rw [Term.list_cons, split_step _ _ _ _ (by omega)]
      have := ih n (d :: taken) (by simp at h; omega)
      simpa using this

/-- The number digits spell, read after `value`. -/
def spell : List Int → Int → Int
  | [], value => value
  | digit :: digits, value => spell digits (value * 10 + digit)

/-- Spelling a concatenation reads the back after the front. -/
theorem spell_append (front back : List Int) (value : Int) :
    spell (front ++ back) value = spell back (spell front value) := by
  induction front generalizing value with
  | nil => rfl
  | cons digit digits ih => exact ih _

/-- Trailing zeros multiply by a power of ten. -/
theorem spell_zeros (count : Nat) (value : Int) :
    spell (List.replicate count 0) value = value * 10 ^ count := by
  induction count generalizing value with
  | zero => simp [spell]
  | succ n ih => simp [List.replicate_succ, spell, ih, Int.pow_succ', Int.mul_assoc]

/-- The law's `undigits/2` is `spell`. -/
theorem undigits_eval (digits : List Int) (value : Int) :
    «undigits/2» (Term.list (digits.map .integer)) (.integer value) = .ok (.integer (spell digits value)) := by
  induction digits generalizing value with
  | nil => rw [«undigits/2».eq_def]; simp [spell]
  | cons digit digits ih => rw [«undigits/2».eq_def]; simp [spell, ih]

/-- `last_nonzero?/1` of digits ending in a non-zero digit. -/
theorem last_nonzero_eval (front : List Int) (last : Int) (h : last ≠ 0) :
    «last_nonzero?/1» (Term.list ((front ++ [last]).map .integer)) = .ok Term.true := by
  induction front with
  | nil => rw [«last_nonzero?/1».eq_def]; simp [Erlang.erlang.«/=/2», h, Term.true]
  | cons digit digits ih =>
    rw [«last_nonzero?/1».eq_def]
    cases digits with
    | nil => simpa using ih
    | cons _ _ => simpa using ih

/-- The law's `ten_to/1` is a power of ten. -/
theorem ten_to_power (k : Nat) : «ten_to/1» (.integer k) = .ok (.integer ((10 : Int) ^ k)) := by
  induction k with
  | zero => rw [«ten_to/1».eq_def]; simp [Erlang.erlang.«>/2»]
  | succ k ih =>
    have hgt : compare ((k : Int) + 1) 0 = Ordering.gt := Int.compare_eq_gt.mpr (by omega)
    rw [«ten_to/1».eq_def]
    simp [Erlang.erlang.«>/2», hgt, ih, Int.pow_succ']

/-- `pad_fraction/3` adds zeros up to `minimum` places. -/
theorem pad_eval (fraction : List Term) (minimum : Int) (zero : Term) :
    «pad_fraction/3» (Term.list fraction) (.integer minimum) zero =
      .ok (Term.list (fraction ++ List.replicate (minimum - fraction.length).toNat zero)) := by
  simp [«pad_fraction/3», zeros_eval (minimum - fraction.length) [] zero]

/-- `>=` on integers as a decision. -/
theorem isGE_decide (a b : Int) : (compare a b).isGE = decide (b ≤ a) := by
  by_cases h : a < b
  · rw [Int.compare_eq_lt.mpr h]; simp; omega
  · by_cases h2 : a = b
    · subst h2; rw [Int.compare_eq_eq.mpr rfl]; simp
    · rw [Int.compare_eq_gt.mpr (by omega)]; simp; omega

/-- A non-negative exponent puts its zeros after the digits, with no fraction. -/
theorem point_after (digits : List Term) (exp : Nat) :
    «split_at_point/2» (Term.list digits) (.integer exp) =
      .ok (.tuple #[Term.list (digits ++ List.replicate exp (.integer 0)), .nil]) := by
  simp [«split_at_point/2», «zeros/2», Erlang.erlang.«>=/2», zeros_eval exp [] (.integer 0), isGE_decide]

/-- A point at or before the first digit: a zero integer part and leading zeros. -/
theorem point_before (digits : List Term) (exp : Nat) (positive : 0 < exp) (h : digits.length ≤ exp) :
    «split_at_point/2» (Term.list digits) (.integer (-exp)) =
      .ok (.tuple #[Term.list [.integer 0],
        Term.list (List.replicate (exp - digits.length) (.integer 0) ++ digits)]) := by
  have hz := zeros_eval (-((digits.length : Int) + -exp)) digits (.integer 0)
  rw [show (-((digits.length : Int) + -exp)).toNat = exp - digits.length by omega] at hz
  simp [«split_at_point/2», «zeros/2», Erlang.erlang.«>=/2», isGE_decide, hz,
    show exp ≠ 0 by omega, show (digits.length : Int) + -exp ≤ 0 by omega]

/-- A point inside the digits splits them there. -/
theorem point_inside (digits : List Term) (exp : Nat) (positive : 0 < exp) (h : exp < digits.length) :
    «split_at_point/2» (Term.list digits) (.integer (-exp)) =
      .ok (.tuple #[Term.list (digits.take (digits.length - exp)),
        Term.list (digits.drop (digits.length - exp))]) := by
  have hs := split_eval digits (digits.length - exp) [] (by omega)
  rw [show (((digits.length - exp : Nat)) : Int) = (digits.length : Int) + -exp by omega] at hs
  simp at hs
  simp [«split_at_point/2», Erlang.erlang.«>=/2», isGE_decide, hs,
    show exp ≠ 0 by omega, show ¬ (digits.length : Int) + -exp ≤ 0 by omega]

/-- `Integer.digits/3` puts the digits of `n` in front of `acc`, the last of them `n % 10`. -/
theorem digits_spell (n : Nat) : ∀ (acc : List Int), ∃ front : List Int,
    Elixir.Integer.«digits/3» (.integer n) (.integer 10) (Term.list (acc.map .integer)) =
      .ok (Term.list ((front ++ acc).map .integer)) ∧
    spell front 0 = n ∧ (n ≠ 0 → ∃ init, front = init ++ [((n % 10 : Nat) : Int)]) := by
  induction n using Nat.strongRecOn with
  | ind n ih =>
    intro acc
    by_cases zero : n = 0
    · subst zero
      refine ⟨[], ?_, rfl, by simp⟩
      rw [Elixir.Integer.«digits/3».eq_def]; simp
    · obtain ⟨front, hf, hs, _⟩ := ih (n / 10) (by omega) ((n % 10 : Nat) :: acc)
      refine ⟨front ++ [((n % 10 : Nat) : Int)], ?_, ?_, fun _ => ⟨front, rfl⟩⟩
      · rw [Elixir.Integer.«digits/3».eq_def]
        split
        · rename_i heq; simp at heq; omega
        · have hmod : ((n : Int)).tmod 10 = ((n % 10 : Nat) : Int) := by
            rw [Int.tmod_eq_emod_of_nonneg (by omega)]; omega
          simp [hmod, Erlang.erlang.«rem/2»]
          simpa using hf
      · rw [spell_append, hs]; simp [spell]; omega

/-- The digits of a positive coefficient, the last of them its last digit. -/
theorem integer_digits_positive (m : Nat) (h : m ≠ 0) : ∃ init : List Int,
    «integer_digits/1» (.integer m) = .ok (Term.list ((init ++ [((m % 10 : Nat) : Int)]).map .integer)) ∧
    spell (init ++ [((m % 10 : Nat) : Int)]) 0 = m := by
  obtain ⟨front, hf, hs, hl⟩ := digits_spell m []
  obtain ⟨init, rfl⟩ := hl h
  refine ⟨init, ?_, hs⟩
  simp only [List.append_nil, List.map_nil] at hf
  simp [«integer_digits/1», Elixir.Integer.«digits/1», Elixir.Integer.«digits/2», hf]
  split
  · rename_i heq; simp at heq; omega
  · simp

/-- The digits of zero. -/
theorem integer_digits_zero :
    «integer_digits/1» (.integer 0) = .ok (Term.list [.integer 0]) := by
  simp [«integer_digits/1», Elixir.Integer.«digits/1», Elixir.Integer.«digits/2»]

/-- The `Decimal` struct `Decimal.new/3` builds from integers. -/
def decimalMap (sign coef exp : Int) : Term :=
  .map [(.atom "__struct__", .atom "Elixir.Decimal"), (.atom "sign", .integer sign),
    (.atom "coef", .integer coef), (.atom "exp", .integer exp)]

/-- `Decimal.new/3` with sign 1 builds `decimalMap`. -/
theorem decimal_new_positive (coef : Nat) (exp : Int) :
    Elixir.Decimal.«new/3» (.integer 1) (.integer coef) (.integer exp) = .ok (decimalMap 1 coef exp) := by
  have hge : (compare (coef : Int) 0).isGE = true := by
    rw [isGE_decide]; simp
  simp [decimalMap, Elixir.Decimal.«new/3», Lynx.Except.andAlso, Lynx.Except.orElse,
    Erlang.erlang.«is_integer/1», Erlang.erlang.«>=/2», Erlang.erlang.«=:=/2», hge]

/-- `to_tuple/1` on a `Decimal` splits its coefficient's digits at the point. -/
theorem to_tuple_eval (coef : Nat) (exp : Int) (digits whole fraction : Term)
    (hd : «integer_digits/1» (.integer coef) = .ok digits)
    (hs : «split_at_point/2» digits (.integer exp) = .ok (.tuple #[whole, fraction])) :
    «to_tuple/1» (decimalMap 1 coef exp) = .ok (.tuple #[whole, fraction, .integer 1]) := by
  simp [«to_tuple/1», decimalMap, Term.getMapKeys, hd, hs, Erlang.erlang.«==/2»]

/-- `=<` on integers as a decision. -/
theorem isLE_decide (a b : Int) : (compare a b).isLE = decide (a ≤ b) := by
  by_cases h : a < b
  · rw [Int.compare_eq_lt.mpr h]; simp; omega
  · by_cases h2 : a = b
    · subst h2; rw [Int.compare_eq_eq.mpr rfl]; simp
    · rw [Int.compare_eq_gt.mpr (by omega)]; simp; omega

/-- `fraction_bounded?/5` holds of a split whose digits read `coef` shifted by the fraction's places. -/
theorem bounded_core (whole fraction : List Term) (digits : List Int) (coef exp : Int) (minimum maximum : Nat)
    (split : whole ++ fraction = digits.map .integer)
    (shift : 0 ≤ fraction.length + exp)
    (value : spell digits 0 = coef * 10 ^ (fraction.length + exp).toNat)
    (long : fraction.length ≤ maximum) (ordered : minimum ≤ maximum)
    (last : fraction.length ≤ minimum ∨ «last_nonzero?/1» (Term.list fraction) = .ok Term.true) :
    «fraction_bounded?/5» (.tuple #[Term.list whole, Term.list fraction, .integer 1]) (.integer coef)
      (.integer exp) (.integer minimum) (.integer maximum) = .ok Term.true := by
  have hpad := pad_eval fraction minimum (.integer 0)
  generalize hp : ((minimum : Int) - fraction.length).toNat = p at hpad
  generalize hP : fraction ++ List.replicate p (.integer 0) = padded at hpad
  have hlen : padded.length = fraction.length + p := by rw [← hP]; simp
  have hWP : whole ++ padded = (digits ++ List.replicate p 0).map .integer := by
    rw [← hP, ← List.append_assoc, split]; simp
  generalize hM : digits ++ List.replicate p 0 = all at hWP
  have hspell : spell all 0 = coef * 10 ^ (fraction.length + exp).toNat * 10 ^ p := by
    rw [← hM, spell_append, spell_zeros, value]
  have hten : «ten_to/1» (.integer ((padded.length : Int) + exp)) =
      .ok (.integer (10 ^ (fraction.length + exp).toNat * 10 ^ p)) := by
    rw [show (padded.length : Int) + exp = (((fraction.length + exp).toNat + p : Nat) : Int) by omega,
      ten_to_power, Int.pow_add]
  have hor : Lynx.Except.orElse (Erlang.erlang.«==/2» (.integer padded.length) (.integer minimum))
      («last_nonzero?/1» (Term.list padded)) = .ok Term.true := by
    by_cases short : fraction.length ≤ minimum
    · simp [Erlang.erlang.«==/2», Term.true]; omega
    · have hp0 : p = 0 := by omega
      subst hp0
      simp at hP; subst hP
      simp [Erlang.erlang.«==/2»]
      rcases last with h | h
      · omega
      · exact fun _ => h
  have hle : (compare (padded.length : Int) maximum).isLE = true := by
    rw [isLE_decide]; simp; omega
  simp [«fraction_bounded?/5», hpad, hten, hWP, undigits_eval, hspell, Erlang.erlang.«>=/2»,
    Erlang.erlang.«=</2», isGE_decide, hle, ← Int.mul_assoc]
  refine ⟨by omega, ?_⟩
  by_cases same : (padded.length : Int) = minimum
  · simp [same]
  · simp [Erlang.erlang.«==/2», same] at hor
    simp [same, hor]

/-- The digits of any coefficient. -/
theorem integer_digits_any (coef : Nat) : ∃ digits : List Int,
    «integer_digits/1» (.integer coef) = .ok (Term.list (digits.map .integer)) ∧ spell digits 0 = coef := by
  by_cases zero : coef = 0
  · subst zero
    exact ⟨[0], by simpa using integer_digits_zero, rfl⟩
  · obtain ⟨init, hd, hs⟩ := integer_digits_positive coef zero
    exact ⟨_, hd, hs⟩

/-- A reduced `Decimal` with at most `maximum` places splits into digits `fraction_bounded?/5` accepts. -/
theorem fraction_holds (coef : Nat) (exp : Int) (minimum maximum : Nat)
    (reduced : (coef = 0 ∧ exp = 0) ∨ (0 < coef ∧ coef % 10 ≠ 0))
    (ordered : minimum ≤ maximum) (bound : -(maximum : Int) ≤ exp) :
    «fraction_digits_bounded:ensures/4» (.integer coef) (.integer exp) (.integer minimum) (.integer maximum) =
      .ok Term.true := by
  by_cases after : 0 ≤ exp
  · obtain ⟨e, rfl⟩ : ∃ e : Nat, exp = e := ⟨exp.toNat, by omega⟩
    obtain ⟨digits, hd, hs⟩ := integer_digits_any coef
    have ht := to_tuple_eval coef e _ _ _ hd (point_after _ e)
    have hc := bounded_core (digits.map .integer ++ List.replicate e (.integer 0)) [] (digits ++ List.replicate e 0)
      coef e minimum maximum (by simp) (by simp) (by simp [spell_append, spell_zeros, hs]) (by simp) ordered
      (Or.inl (by simp))
    simp at hc
    simp [«fraction_digits_bounded:ensures/4», decimal_new_positive, ht, hc]
  · obtain ⟨e, rfl⟩ : ∃ e : Nat, exp = -e := ⟨(-exp).toNat, by omega⟩
    have positive : coef ≠ 0 ∧ coef % 10 ≠ 0 := by omega
    obtain ⟨init, hd, hs⟩ := integer_digits_positive coef positive.1
    have hlast : ((coef % 10 : Nat) : Int) ≠ 0 := by omega
    generalize hl : ((coef % 10 : Nat) : Int) = last at hd hs hlast
    have hpos : 0 < e := by omega
    have hzeros : ∀ n, «last_nonzero?/1» (Term.list (List.replicate n (.integer 0) ++ (init ++ [last]).map .integer)) =
        .ok Term.true := by
      intro n
      rw [show List.replicate n (Term.integer 0) ++ (init ++ [last]).map .integer =
        ((List.replicate n 0 ++ init) ++ [last]).map .integer by simp]
      exact last_nonzero_eval _ _ hlast
    have hdrop : ∀ n, n ≤ init.length → «last_nonzero?/1» (Term.list (((init ++ [last]).map .integer).drop n)) =
        .ok Term.true := by
      intro n hn
      rw [← List.map_drop, List.drop_append_of_le_length hn]
      exact last_nonzero_eval _ _ hlast
    generalize hD : init ++ [last] = digits at hd hs hzeros hdrop
    have hk : digits.length = init.length + 1 := by rw [← hD]; simp
    by_cases before : digits.length ≤ e
    · have hp := point_before (digits.map .integer) e hpos (by simpa using before)
      have ht := to_tuple_eval coef (-e) _ _ _ hd hp
      have hc := bounded_core [.integer 0]
        (List.replicate (e - digits.length) (.integer 0) ++ digits.map .integer)
        (0 :: (List.replicate (e - digits.length) 0 ++ digits))
        coef (-e) minimum maximum (by simp) (by simp; omega)
        (by
          have hF : (List.replicate (e - digits.length) (Term.integer 0) ++ digits.map Term.integer).length = e := by
            simp; omega
          rw [hF]
          simp [spell, spell_append, spell_zeros, hs, show ((e : Int) + -e).toNat = 0 by omega])
        (by simp; omega) ordered (Or.inr (hzeros _))
      simp at ht hc
      simp [«fraction_digits_bounded:ensures/4», decimal_new_positive, ht, hc]
    · have hp := point_inside (digits.map .integer) e hpos (by simp; omega)
      have ht := to_tuple_eval coef (-e) _ _ _ hd hp
      have hF : ((digits.map Term.integer).drop ((digits.map Term.integer).length - e)).length = e := by
        simp; omega
      have hc := bounded_core ((digits.map Term.integer).take ((digits.map Term.integer).length - e))
        ((digits.map Term.integer).drop ((digits.map Term.integer).length - e)) digits
        coef (-e) minimum maximum (by rw [List.take_append_drop]) (by rw [hF]; omega)
        (by rw [hF]; simp [hs, show ((e : Int) + -e).toNat = 0 by omega])
        (by rw [hF]; omega) ordered (Or.inr (hdrop _ (by simp; omega)))
      simp at ht hc
      simp [«fraction_digits_bounded:ensures/4», decimal_new_positive, ht, hc]

end Elixir.Localize.Utils.DigitsLawsTest
