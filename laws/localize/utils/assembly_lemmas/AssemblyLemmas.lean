module

public import GroupingLemmas

@[expose] public section

/-!
Lemmas for `number_assembled/12` in the group "grouping" of
`Localize.Utils.DigitsLawsTest`. `group_output/4` groups the integer and
fraction with the models the grouping laws prove (`groupedInteger`,
`groupedFraction`), whose elements are digits and separators only
(`Plain`). `number_characters/3` writes the integer characters or a `0`,
the decimal symbol and the fraction when there is one, and the exponent
(`number_characters_eval`), so `integer_run/1` stops at the decimal or
exponent symbol and `exponent_run/1` at the exponent symbol, and each part
is read back by the grouping laws or by `zero_padded?/3`. `zeros_eval`,
`length_eval` and `zero_padded_eval` repeat those in `pad_integer_lemmas`,
which belongs to another group of this test module.
-/

open Lynx
open Elixir.Localize.Utils.Digits

namespace Elixir.Localize.Utils.DigitsLawsTest

/-- The integer characters `group_integer/5` returns. -/
def groupedInteger (ds : List Int) (f r : Nat) (m : Int) : List Term :=
  if f = 0 ∨ (ds.length : Int) < m then ds.map .integer
  else leftModel (.atom "separator") (f : Int) r (ds.map .integer)

/-- The fraction characters `group_fraction/3` returns. -/
def groupedFraction (ds : List Int) (s : Nat) : List Term :=
  if s = 0 then ds.map .integer else tModel (.atom "separator") s s (ds.map .integer) 0

set_option linter.unusedSimpArgs false in
theorem group_integer_eval (ds : List Int) (f r : Nat) (m : Int) :
    «group_integer/5» (Term.list (ds.map .integer)) (.integer f) (.integer r) (.integer m) (.atom "separator") =
      .ok (Term.list (groupedInteger ds f r m)) := by
  rcases f with _ | f
  · simp [«group_integer/5», groupedInteger]
  · by_cases short : (ds.length : Int) < m
    · have hlt : compare (ds.length : Int) m = .lt := Int.compare_eq_lt.mpr short
      have hf : ((f : Int) + 1) ≠ 0 := by omega
      simp [«group_integer/5», groupedInteger, Erlang.erlang.«</2», hlt, hf, short]
    · have hnlt : ¬ compare (ds.length : Int) m = .lt := fun h => short (Int.compare_eq_lt.mp h)
      have hp := place_eval (.atom "separator") r (ds.map Term.integer).reverse (f + 1) []
      rw [place_phase (.atom "separator") (f + 1) r _ 0 (f + 1) (by omega) (Or.inl (by simp))] at hp
      have hl := t_left (.atom "separator") ((f + 1 : Nat) : Int) r (ds.map Term.integer)
      simp only [List.append_nil, hl] at hp
      have hnil : Term.list [] = Term.nil := rfl
      rw [hnil] at hp
      push_cast at hp
      simp [«group_integer/5», groupedInteger, Erlang.erlang.«</2», hnlt, reverse1_eval, hp, short,
        show ((f : Int) + 1) ≠ 0 by omega]

set_option linter.unusedSimpArgs false in
theorem group_fraction_eval (ds : List Int) (s : Nat) :
    «group_fraction/3» (Term.list (ds.map .integer)) (.integer s) (.atom "separator") =
      .ok (Term.list (groupedFraction ds s)) := by
  rcases s with _ | s
  · simp [«group_fraction/3», groupedFraction]
  · have hp := place_eval (.atom "separator") (s + 1) (ds.map Term.integer) (s + 1) []
    rw [place_phase (.atom "separator") (s + 1) (s + 1) _ 0 (s + 1) (by omega) (Or.inl (by simp))] at hp
    have hnil : Term.list [] = Term.nil := rfl
    rw [hnil] at hp
    push_cast at hp
    simp [«group_fraction/3», groupedFraction, hp, reverse1_eval, show ((s : Int) + 1) ≠ 0 by omega]

/-- Every element is a digit character or the separator. -/
def Plain (l : List Term) : Prop := ∀ x ∈ l, x = .atom "separator" ∨ ∃ d : Int, x = .integer d

theorem left_plain (f r : Int) : ∀ ds : List Int, Plain (leftModel (.atom "separator") f r (ds.map .integer))
  | [] => by simp [Plain, leftModel]
  | d :: ds => by
    have ih := left_plain f r ds
    intro x hx
    by_cases b : bnd ds.length f r <;> simp [leftModel, b] at hx
    · rcases hx with rfl | rfl | hx
      · exact Or.inr ⟨d, rfl⟩
      · exact Or.inl rfl
      · exact ih x hx
    · rcases hx with rfl | hx
      · exact Or.inr ⟨d, rfl⟩
      · exact ih x hx

theorem t_plain (s : Int) : ∀ (ds : List Int) (c : Int), Plain (tModel (.atom "separator") s s (ds.map .integer) c)
  | [], _ => by simp [Plain, tModel]
  | d :: ds, c => by
    have ih := t_plain s ds (c + 1)
    intro x hx
    by_cases b : bnd c s s <;> simp [tModel, b] at hx
    · rcases hx with rfl | rfl | hx
      · exact Or.inl rfl
      · exact Or.inr ⟨d, rfl⟩
      · exact ih x hx
    · rcases hx with rfl | hx
      · exact Or.inr ⟨d, rfl⟩
      · exact ih x hx

theorem map_plain (ds : List Int) : Plain (ds.map .integer) := by
  intro x hx; simp at hx; obtain ⟨d, _, rfl⟩ := hx; exact Or.inr ⟨d, rfl⟩

theorem grouped_integer_plain (ds : List Int) (f r : Nat) (m : Int) : Plain (groupedInteger ds f r m) := by
  unfold groupedInteger; split
  · exact map_plain ds
  · exact left_plain _ _ ds

theorem grouped_fraction_plain (ds : List Int) (s : Nat) : Plain (groupedFraction ds s) := by
  unfold groupedFraction; split
  · exact map_plain ds
  · exact t_plain _ ds 0

theorem grouped_integer_nil (ds : List Int) (f r : Nat) (m : Int) : groupedInteger ds f r m = [] ↔ ds = [] := by
  unfold groupedInteger; split
  · simp
  · rcases ds with _ | ⟨d, ds⟩ <;> simp [leftModel]

theorem grouped_fraction_nil (ds : List Int) (s : Nat) : groupedFraction ds s = [] ↔ ds = [] := by
  unfold groupedFraction; split
  · simp
  · rcases ds with _ | ⟨d, ds⟩
    · simp [tModel]
    · by_cases b : bnd 0 s s <;> simp [tModel, b]

/-- What follows the integer characters: nothing, or the decimal or exponent symbol. -/
def Stops (rest : List Term) : Prop :=
  rest = [] ∨ (∃ t, rest = .atom "decimal" :: t) ∨ (∃ t, rest = .atom "exponent" :: t)

theorem integer_run_eval (rest : List Term) (hs : Stops rest) : ∀ g : List Term, Plain g →
    «integer_run/1» (Term.list (g ++ rest)) = .ok (.tuple #[Term.list g, Term.list rest])
  | [], _ => by
    rcases hs with rfl | ⟨t, rfl⟩ | ⟨t, rfl⟩ <;> rw [«integer_run/1».eq_def] <;> simp
  | x :: g, hp => by
    have ih := integer_run_eval rest hs g (fun y hy => hp y (by simp [hy]))
    rcases hp x (by simp) with rfl | ⟨d, rfl⟩
    · rw [«integer_run/1».eq_def]; simp [ih]
    · rw [«integer_run/1».eq_def]; simp [ih]

theorem exponent_run_eval (rest : List Term) (hs : rest = [] ∨ ∃ t, rest = .atom "exponent" :: t) :
    ∀ g : List Term, Plain g →
    «exponent_run/1» (Term.list (g ++ rest)) = .ok (.tuple #[Term.list g, Term.list rest])
  | [], _ => by
    rcases hs with rfl | ⟨t, rfl⟩ <;> rw [«exponent_run/1».eq_def] <;> simp
  | x :: g, hp => by
    have ih := exponent_run_eval rest hs g (fun y hy => hp y (by simp [hy]))
    rcases hp x (by simp) with rfl | ⟨d, rfl⟩
    · rw [«exponent_run/1».eq_def]; simp [ih]
    · rw [«exponent_run/1».eq_def]; simp [ih]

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

/-- `length/1` counts a proper list. -/
theorem length_eval : ∀ l : List Term, Erlang.erlang.«length/1» (Term.list l) = .ok (.integer l.length)
  | [] => rfl
  | x :: l => by
    have h := length_eval l
    simp only [Term.list] at h ⊢
    rw [Erlang.erlang.«length/1», h]
    simp

/-- `zero_padded?/3` accepts `count` zeros in front of the digits. -/
theorem zero_padded_eval (tail : List Term) : ∀ count : Nat,
    «zero_padded?/3» (Term.list (List.replicate count (.integer 48) ++ tail)) (Term.list tail) (.integer count) =
      .ok Term.true
  | 0 => by
    rw [«zero_padded?/3».eq_def]
    simp [Erlang.erlang.«==/2», Term.true]
  | count + 1 => by
    have ih := zero_padded_eval tail count
    have hgt : compare ((count : Int) + 1) 0 = Ordering.gt := Int.compare_eq_gt.mpr (by omega)
    rw [«zero_padded?/3».eq_def]
    split
    · rename_i heq; simp at heq; omega
    · simp [List.replicate_succ, Erlang.erlang.«>/2», hgt, ih]

/-- The plus symbol of the law's exponent format. -/
def plusOf (signed : Bool) : Term := if signed then .atom "plus" else .atom "nil"

/-- The sign characters of an exponent. -/
def signChars (es : Int) (signed : Bool) : List Term :=
  if es < 0 then [.atom "minus"] else if signed then [.atom "plus"] else []

/-- The padded exponent digits. -/
def padded (w : Int) (e : List Term) : List Term := List.replicate (w - e.length).toNat (.integer 48) ++ e

set_option linter.unusedSimpArgs false in
theorem exponent_characters_eval (es w : Int) (e : List Term) (signed : Bool) :
    «exponent_characters/3» (.integer es) (Term.list e)
        (.tuple #[.integer w, .atom "exponent", .atom "minus", plusOf signed]) =
      .ok (Term.list (.atom "exponent" :: (signChars es signed ++ padded w e))) := by
  have hz := zeros_eval (w - e.length) e (.integer 48)
  by_cases neg : es < 0
  · have hl : compare es 0 = .lt := Int.compare_eq_lt.mpr neg
    simp [«exponent_characters/3», «exponent_sign_characters/3», Lynx.Except.guard, Erlang.erlang.«</2»,
      hl, length_eval, hz, signChars, neg, padded, Erlang.erlang.«++/2», bind, Except.bind]
  · have hl : ¬ compare es 0 = .lt := fun h => neg (Int.compare_eq_lt.mp h)
    cases signed <;>
      simp [«exponent_characters/3», «exponent_sign_characters/3», Lynx.Except.guard, Erlang.erlang.«</2»,
        hl, length_eval, hz, signChars, neg, padded, plusOf, Erlang.erlang.«++/2», bind, Except.bind]

theorem without_sign_eval (sign : Term) (z : List Term) :
    «without_sign/2» (Term.list (sign :: z)) sign = .ok (.tuple #[.atom "ok", Term.list z]) := by
  simp [«without_sign/2», Erlang.erlang.«=:=/2»]

/-- `</2` against zero. -/
theorem below_zero_eval (es : Int) :
    Erlang.erlang.«</2» (.integer es) (.integer 0) = .ok (if es < 0 then .atom "true" else .atom "false") := by
  by_cases neg : es < 0
  · have hl : compare es 0 = .lt := Int.compare_eq_lt.mpr neg
    simp [Erlang.erlang.«</2», hl, neg, Term.true]
  · have hl : ¬ compare es 0 = .lt := fun h => neg (Int.compare_eq_lt.mp h)
    simp [Erlang.erlang.«</2», hl, neg, Term.false]

set_option linter.unusedSimpArgs false in
/-- `is_nil/1` on the law's plus symbol. -/
theorem plus_nil_eval (signed : Bool) :
    Erlang.erlang.«==/2» (plusOf signed) (.atom "nil") = .ok (if signed then .atom "false" else .atom "true") := by
  cases signed <;> simp [Erlang.erlang.«==/2», plusOf, Term.compare, Term.true, Term.false]

theorem unsigned_eval (es : Int) (signed : Bool) (z : List Term) :
    «unsigned/4» (Term.list (signChars es signed ++ z)) (.integer es) (.atom "minus") (plusOf signed) =
      .ok (.tuple #[.atom "ok", Term.list z]) := by
  by_cases neg : es < 0
  · have hw := without_sign_eval (.atom "minus") z
    rw [«unsigned/4»]
    simp only [signChars, neg, below_zero_eval, ↓reduceIte, Lynx.Except.guard, Except.tryWith,
      List.singleton_append]
    exact hw
  · have hw := without_sign_eval (.atom "plus") z
    rw [«unsigned/4»]
    cases signed <;>
      simp only [signChars, neg, below_zero_eval, plus_nil_eval, ↓reduceIte, Lynx.Except.guard, Except.tryWith,
        Bool.false_eq_true, List.singleton_append, List.nil_append]
    · rfl
    · exact hw

set_option linter.unusedSimpArgs false in
/-- `max/2` on integers. -/
theorem max_eval (a b : Int) : Erlang.erlang.«max/2» (.integer a) (.integer b) = .ok (.integer (max a b)) := by
  by_cases h : b ≤ a
  · simp [Erlang.erlang.«max/2», Term.compare, isGE_decide, h, Int.max_def]
    omega
  · simp [Erlang.erlang.«max/2», Term.compare, isGE_decide, h, Int.max_def]
    omega

set_option linter.unusedSimpArgs false in
theorem padded_exponent_eval (w : Int) (e : List Term) :
    «padded_exponent?/3» (.tuple #[.atom "ok", Term.list (padded w e)]) (Term.list e) (.integer w) =
      .ok Term.true := by
  have hz := zero_padded_eval e (w - e.length).toNat
  have hk : ((List.replicate (w - e.length).toNat (Term.integer 48) ++ e).length : Int) - e.length =
      ((w - e.length).toNat : Int) := by simp
  have hm : ((List.replicate (w - e.length).toNat (Term.integer 48) ++ e).length : Int) = max w e.length := by
    simp [Int.max_def]; omega
  rw [«padded_exponent?/3»]
  simp only [padded, length_eval, max_eval, bind, Except.bind, Erlang.erlang.«-/2», hk, ← hm]
  simp [Erlang.erlang.«==/2», Lynx.Except.andAlso, Term.true]
  simpa [Term.true] using hz

set_option linter.unusedSimpArgs false in
theorem exponent_shown_eval (es w : Int) (e : List Term) (signed : Bool) :
    «exponent_shown?/4» (Term.list (.atom "exponent" :: (signChars es signed ++ padded w e))) (.integer es)
      (Term.list e) (.tuple #[.integer w, .atom "exponent", .atom "minus", plusOf signed]) = .ok Term.true := by
  rw [«exponent_shown?/4»]
  simp [Lynx.Except.guard, Erlang.erlang.«=:=/2», unsigned_eval, padded_exponent_eval, bind, Except.bind]
  exact fun h => by cases h

theorem exponent_hidden_eval (es : Term) (e : Term) :
    «exponent_shown?/4» Term.nil es e (.atom "nil") = .ok Term.true := by
  rw [«exponent_shown?/4»]
  simp [Erlang.erlang.«==/2», Term.true]

/-- The integer characters shown: a `0` for none. -/
def shownInteger (g : List Term) : List Term := if g = [] then [.integer 48] else g

/-- The decimal separator and the fraction characters, when there are any. -/
def shownFraction (g : List Term) : List Term := if g = [] then [] else .atom "decimal" :: g

/-- The exponent characters, when one is shown. -/
def shownExponent (shown : Bool) (es w : Int) (e : List Term) (signed : Bool) : List Term :=
  if shown then .atom "exponent" :: (signChars es signed ++ padded w e) else []

/-- The law's exponent format. -/
def formatOf (shown : Bool) (w : Int) (signed : Bool) : Term :=
  if shown then .tuple #[.integer w, .atom "exponent", .atom "minus", plusOf signed] else .atom "nil"

theorem exponent_format_eval (shown signed : Bool) (w : Int) :
    «exponent_format/3» (boolAtom shown) (.integer w) (boolAtom signed) = .ok (formatOf shown w signed) := by
  cases shown <;> cases signed <;> simp [«exponent_format/3», boolAtom, formatOf, plusOf]

theorem integer_characters_eval (g : List Term) :
    «integer_characters/1» (Term.list g) = .ok (Term.list (shownInteger g)) := by
  rcases g with _ | ⟨x, g⟩ <;> rfl

theorem fraction_characters_eval (g : List Term) :
    «fraction_characters/2» (Term.list g) (.atom "decimal") = .ok (Term.list (shownFraction g)) := by
  rcases g with _ | ⟨x, g⟩ <;> rfl

theorem exponent_characters_format (es w : Int) (e : List Term) (shown signed : Bool) :
    «exponent_characters/3» (.integer es) (Term.list e) (formatOf shown w signed) =
      .ok (Term.list (shownExponent shown es w e signed)) := by
  cases shown
  · rfl
  · simpa [formatOf, shownExponent] using exponent_characters_eval es w e signed

theorem number_characters_eval (sign : Term) (g fg : List Term) (es w : Int) (e : List Term) (shown signed : Bool) :
    «number_characters/3» (.tuple #[sign, Term.list g, Term.list fg, .integer es, Term.list e]) (.atom "decimal")
        (formatOf shown w signed) =
      .ok (Term.list (shownInteger g ++ (shownFraction fg ++ shownExponent shown es w e signed))) := by
  simp only [«number_characters/3», integer_characters_eval, fraction_characters_eval, exponent_characters_format,
    bind, Except.bind, Erlang.erlang.«++/2_lists»]

theorem shown_integer_plain (g : List Term) (hg : Plain g) : Plain (shownInteger g) := by
  unfold shownInteger; split
  · intro x hx; simp at hx; exact Or.inr ⟨48, hx⟩
  · exact hg

theorem exponent_stops (shown : Bool) (es w : Int) (e : List Term) (signed : Bool) :
    shownExponent shown es w e signed = [] ∨ ∃ t, shownExponent shown es w e signed = .atom "exponent" :: t := by
  cases shown <;> simp [shownExponent]

/-- With no fraction, `assembled?/4` reads the integer and exponent characters. -/
theorem assembled_no_fraction (ic ec : List Term) (hi : Plain ic)
    (he : ec = [] ∨ ∃ t, ec = .atom "exponent" :: t) (i f es e a b c d fmt : Term) :
    «assembled?/4» (Term.list (ic ++ ([] ++ ec))) (.tuple #[i, f, es, e]) (.tuple #[a, b, c, d]) fmt =
      Lynx.Except.andAlso
        (Lynx.Except.andAlso («integer_shown?/5» (Term.list ic) i a b c) («fraction_shown?/3» (.atom "none") f d)
          true)
        («exponent_shown?/4» (Term.list ec) es e fmt) true := by
  have hs : Stops ec := by
    rcases he with h | h
    · exact Or.inl h
    · exact Or.inr (Or.inr h)
  have hr := integer_run_eval ec hs ic hi
  rw [«assembled?/4», List.nil_append, hr]
  rcases he with rfl | ⟨t, rfl⟩ <;> simp [«fraction_run/1»]

/-- With a fraction, `assembled?/4` reads all three parts. -/
theorem assembled_fraction (ic fg ec : List Term) (hi : Plain ic) (hf : Plain fg)
    (he : ec = [] ∨ ∃ t, ec = .atom "exponent" :: t) (i f es e a b c d fmt : Term) :
    «assembled?/4» (Term.list (ic ++ ((.atom "decimal" :: fg) ++ ec))) (.tuple #[i, f, es, e])
        (.tuple #[a, b, c, d]) fmt =
      Lynx.Except.andAlso
        (Lynx.Except.andAlso («integer_shown?/5» (Term.list ic) i a b c) («fraction_shown?/3» (Term.list fg) f d)
          true)
        («exponent_shown?/4» (Term.list ec) es e fmt) true := by
  have hr := integer_run_eval ((.atom "decimal" :: fg) ++ ec) (Or.inr (Or.inl ⟨fg ++ ec, rfl⟩)) ic hi
  have hx := exponent_run_eval ec he fg hf
  rw [«assembled?/4», hr]
  simp [«fraction_run/1», hx]

theorem integer_shown_eval (ds : List Int) (f r : Nat) (m : Int) :
    «integer_shown?/5» (Term.list (shownInteger (groupedInteger ds f r m))) (Term.list (ds.map .integer))
      (.integer f) (.integer r) (.integer m) = .ok (.atom "true") := by
  rcases ds with _ | ⟨d, ds⟩
  · have hn : groupedInteger [] f r m = [] := (grouped_integer_nil [] f r m).mpr rfl
    rw [hn]
    simp [«integer_shown?/5», shownInteger, Erlang.erlang.«==/2»]
  · have hn : groupedInteger (d :: ds) f r m ≠ [] := fun h => by
      have := (grouped_integer_nil _ f r m).mp h
      simp at this
    have h := grouping_holds (d :: ds) f r m
    rw [«integer_grouping:ensures/4», group_integer_eval] at h
    simp only [shownInteger, hn, ↓reduceIte]
    simpa [«integer_shown?/5», bind, Except.bind] using h

theorem fraction_shown_eval (y : Term) (g : List Term) (fs : List Int) (sz : Nat)
    (hg : groupedFraction fs sz = y :: g) :
    «fraction_shown?/3» (Term.list (y :: g)) (Term.list (fs.map .integer)) (.integer sz) = .ok (.atom "true") := by
  have h := fraction_grouping_holds fs sz
  rw [«fraction_grouping:ensures/2», group_fraction_eval, hg] at h
  rcases fs with _ | ⟨x, fs⟩
  · simp [groupedFraction, tModel] at hg
  · simpa [«fraction_shown?/3», bind, Except.bind] using h

set_option linter.unusedSimpArgs false in
/-- The law's `ensures`. -/
theorem assembly_holds (sign : Term) (ds fs : List Int) (es : Int) (e : List Int) (f r : Nat) (m : Int) (sz : Nat)
    (shown signed : Bool) (w : Int) :
    «number_assembled:ensures/12» sign (Term.list (ds.map .integer)) (Term.list (fs.map .integer)) (.integer es)
      (Term.list (e.map .integer)) (.integer f) (.integer r) (.integer m) (.integer sz) (boolAtom shown)
      (.integer w) (boolAtom signed) = .ok Term.true := by
  have hi := integer_shown_eval ds f r m
  have hp := shown_integer_plain _ (grouped_integer_plain ds f r m)
  have he := exponent_stops shown es w (e.map .integer) signed
  have hx : «exponent_shown?/4» (Term.list (shownExponent shown es w (e.map .integer) signed)) (.integer es)
      (Term.list (e.map .integer)) (formatOf shown w signed) = .ok Term.true := by
    cases shown
    · exact exponent_hidden_eval _ _
    · exact exponent_shown_eval es w _ signed
  rw [«number_assembled:ensures/12»]
  simp only [«group_output/4», group_integer_eval, group_fraction_eval, exponent_format_eval, bind, Except.bind,
    pure, Except.pure]
  rw [number_characters_eval]
  simp only [bind, Except.bind]
  cases hg : groupedFraction fs sz with
  | nil =>
    have hn : fs = [] := (grouped_fraction_nil fs sz).mp hg
    subst hn
    rw [show shownFraction [] = [] from rfl, assembled_no_fraction _ _ hp he]
    simp [hi, hx, «fraction_shown?/3», Lynx.Except.andAlso, Term.true]
  | cons y g =>
    have hf := fraction_shown_eval y g fs sz hg
    have hpl : Plain g := fun x hx => grouped_fraction_plain fs sz x (by simp [hg, hx])
    rw [show shownFraction (y :: g) = .atom "decimal" :: y :: g from rfl, assembled_fraction _ _ _ hp (by
      intro x hx; rcases List.mem_cons.mp hx with rfl | hx
      · exact grouped_fraction_plain fs sz _ (by simp [hg])
      · exact hpl x hx) he]
    simp [hi, hx, hf, Lynx.Except.andAlso, Term.true]

/-- A term `is_boolean/1` accepts is `true` or `false`. -/
theorem boolean_of (t : Term) (h : Erlang.erlang.«is_boolean/1» t = .ok Term.true) : ∃ b, t = boolAtom b := by
  cases t <;> simp [Erlang.erlang.«is_boolean/1», Term.true] at h
  rename_i a
  by_cases ht : a = "true"
  · exact ⟨true, by simp [boolAtom, ht]⟩
  · by_cases hf : a = "false"
    · exact ⟨false, by simp [boolAtom, hf]⟩
    · simp_all

end Elixir.Localize.Utils.DigitsLawsTest
