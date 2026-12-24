module

public import DecimalRoundLemmas

@[expose] public section

/-!
Lemmas for `fraction_digits_rounded/7` in the group "round" of
`Localize.Utils.DecimalLawsTest`: `Math.fraction_digits/5` on a `Decimal`.
`round_reduce_eval` reads `round/3` then `reduce/1` with the lemmas in
`decimal_round_lemmas`; `split_facts` splits the reduced coefficient at the
point (after its digits and their zeros, before them with leading zeros, or
inside them); `math_pad_eval` pads to the minimum or keeps an empty
fraction when stripping; `padded_core` evaluates `fraction_padded?/5`; and
`not_multiple` shows that a value with fraction digits is not a whole
number, so stripping never removes them.
The split and padding lemmas repeat those in `fraction_digits_lemmas`,
which belong to another test module's group.
-/

open Lynx
open Elixir.Localize.Utils.Decimal
open Elixir.Localize.Utils.Digits

namespace Elixir.Localize.Utils.DecimalLawsTest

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

/-- `pad_fraction/3` adds zeros up to `minimum` places. -/
theorem pad_eval (fraction : List Term) (minimum : Int) (zero : Term) :
    «pad_fraction/3» (Term.list fraction) (.integer minimum) zero =
      .ok (Term.list (fraction ++ List.replicate (minimum - fraction.length).toNat zero)) := by
  simp [«pad_fraction/3», zeros_eval (minimum - fraction.length) [] zero]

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
    spell front 0 = n ∧ (∀ d ∈ front, 0 ≤ d ∧ d ≤ 9) ∧
    (n ≠ 0 → ∃ init, front = init ++ [((n % 10 : Nat) : Int)]) := by
  induction n using Nat.strongRecOn with
  | ind n ih =>
    intro acc
    by_cases zero : n = 0
    · subst zero
      refine ⟨[], ?_, rfl, by simp, by simp⟩
      rw [Elixir.Integer.«digits/3».eq_def]; simp
    · obtain ⟨front, hf, hs, hb, _⟩ := ih (n / 10) (by omega) ((n % 10 : Nat) :: acc)
      refine ⟨front ++ [((n % 10 : Nat) : Int)], ?_, ?_, ?_, fun _ => ⟨front, rfl⟩⟩
      · rw [Elixir.Integer.«digits/3».eq_def]
        split
        · rename_i heq; simp at heq; omega
        · have hmod : ((n : Int)).tmod 10 = ((n % 10 : Nat) : Int) := by
            rw [Int.tmod_eq_emod_of_nonneg (by omega)]; omega
          simp [hmod, Erlang.erlang.«rem/2»]
          simpa using hf
      · rw [spell_append, hs]; simp [spell]; omega
      · intro d member
        rcases List.mem_append.mp member with member | member
        · exact hb d member
        · simp at member; subst member; omega

/-- The digits of a positive coefficient, the last of them its last digit. -/
theorem integer_digits_positive (m : Nat) (h : m ≠ 0) : ∃ init : List Int,
    «integer_digits/1» (.integer m) = .ok (Term.list ((init ++ [((m % 10 : Nat) : Int)]).map .integer)) ∧
    spell (init ++ [((m % 10 : Nat) : Int)]) 0 = m ∧
    (∀ d ∈ init ++ [((m % 10 : Nat) : Int)], 0 ≤ d ∧ d ≤ 9) := by
  obtain ⟨front, hf, hs, hb, hl⟩ := digits_spell m []
  obtain ⟨init, rfl⟩ := hl h
  refine ⟨init, ?_, hs, hb⟩
  simp only [List.append_nil, List.map_nil] at hf
  simp [«integer_digits/1», Elixir.Integer.«digits/1», Elixir.Integer.«digits/2», hf]
  split
  · rename_i heq; simp at heq; omega
  · simp

/-- The digits of zero. -/
theorem integer_digits_zero :
    «integer_digits/1» (.integer 0) = .ok (Term.list [.integer 0]) := by
  simp [«integer_digits/1», Elixir.Integer.«digits/1», Elixir.Integer.«digits/2»]


/-- The digits of any coefficient. -/
theorem integer_digits_any (coef : Nat) : ∃ digits : List Int,
    «integer_digits/1» (.integer coef) = .ok (Term.list (digits.map .integer)) ∧ spell digits 0 = coef ∧
    (∀ d ∈ digits, 0 ≤ d ∧ d ≤ 9) := by
  by_cases zero : coef = 0
  · subst zero
    exact ⟨[0], by simpa using integer_digits_zero, rfl, by simp⟩
  · obtain ⟨init, hd, hs, hb⟩ := integer_digits_positive coef zero
    exact ⟨_, hd, hs, hb⟩

/-- `to_tuple/1` on a `Decimal` splits its coefficient's digits at the point and keeps its sign. -/
theorem to_tuple_eval (s : Int) (hs : s = 1 ∨ s = -1) (coef : Nat) (exp : Int) (digits whole fraction : Term)
    (hd : «integer_digits/1» (.integer coef) = .ok digits)
    (hp : «split_at_point/2» digits (.integer exp) = .ok (.tuple #[whole, fraction])) :
    «to_tuple/1» (dec s coef exp) = .ok (.tuple #[whole, fraction, .integer s]) := by
  rcases hs with rfl | rfl <;>
    simp [«to_tuple/1», dec, Term.getMapKeys, hd, hp, Erlang.erlang.«==/2»]

/-- A reduced `Decimal` splits into digits that spell its coefficient shifted by the fraction's places,
with `-exp` fraction digits (none for a non-negative exponent), the last of them not zero. -/
theorem split_facts (s : Int) (hs : s = 1 ∨ s = -1) (coef : Nat) (exp : Int)
    (reduced : (coef = 0 ∧ exp = 0) ∨ (0 < coef ∧ coef % 10 ≠ 0)) :
    ∃ (whole fraction : List Term) (digits : List Int),
      «to_tuple/1» (dec s coef exp) = .ok (.tuple #[Term.list whole, Term.list fraction, .integer s]) ∧
      whole ++ fraction = digits.map .integer ∧ fraction.length = (-exp).toNat ∧
      spell digits 0 = coef * 10 ^ (fraction.length + exp).toNat ∧
      (fraction = [] ∨ «last_nonzero?/1» (Term.list fraction) = .ok Term.true) ∧
      (∀ d ∈ digits, 0 ≤ d ∧ d ≤ 9) := by
  by_cases after : 0 ≤ exp
  · obtain ⟨e, rfl⟩ : ∃ e : Nat, exp = e := ⟨exp.toNat, by omega⟩
    obtain ⟨digits, hd, hsp, hb⟩ := integer_digits_any coef
    refine ⟨digits.map .integer ++ List.replicate e (.integer 0), [], digits ++ List.replicate e 0,
      to_tuple_eval s hs coef e _ _ _ hd (point_after _ e), by simp, by simp, ?_, Or.inl rfl, ?_⟩
    · simp [spell_append, spell_zeros, hsp]
    · intro d member
      rcases List.mem_append.mp member with member | member
      · exact hb d member
      · simp [List.mem_replicate] at member; omega
  · obtain ⟨e, rfl⟩ : ∃ e : Nat, exp = -e := ⟨(-exp).toNat, by omega⟩
    have positive : coef ≠ 0 ∧ coef % 10 ≠ 0 := by omega
    obtain ⟨init, hd, hsp, hb⟩ := integer_digits_positive coef positive.1
    have hlast : ((coef % 10 : Nat) : Int) ≠ 0 := by omega
    generalize hl : ((coef % 10 : Nat) : Int) = last at hd hsp hlast hb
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
    generalize hD : init ++ [last] = digits at hd hsp hzeros hdrop hb
    have hk : digits.length = init.length + 1 := by rw [← hD]; simp
    by_cases before : digits.length ≤ e
    · have hp := point_before (digits.map .integer) e hpos (by simpa using before)
      have hF : (List.replicate (e - digits.length) (Term.integer 0) ++ digits.map Term.integer).length = e := by
        simp; omega
      refine ⟨[.integer 0], List.replicate (e - digits.length) (.integer 0) ++ digits.map .integer,
        0 :: (List.replicate (e - digits.length) 0 ++ digits), ?_, by simp, by rw [hF]; omega, ?_, Or.inr (hzeros _),
        ?_⟩
      · simpa using to_tuple_eval s hs coef (-e) _ _ _ hd hp
      · rw [hF]; simp [spell, spell_append, spell_zeros, hsp, show ((e : Int) + -e).toNat = 0 by omega]
      · intro d member
        simp only [List.mem_cons, List.mem_append, List.mem_replicate] at member
        rcases member with rfl | ⟨_, rfl⟩ | member
        · omega
        · omega
        · exact hb d member
    · have hp := point_inside (digits.map .integer) e hpos (by simp; omega)
      have hF : ((digits.map Term.integer).drop ((digits.map Term.integer).length - e)).length = e := by
        simp; omega
      refine ⟨(digits.map Term.integer).take ((digits.map Term.integer).length - e),
        (digits.map Term.integer).drop ((digits.map Term.integer).length - e), digits,
        to_tuple_eval s hs coef (-e) _ _ _ hd hp, by rw [List.take_append_drop], by rw [hF]; omega, ?_,
        Or.inr (hdrop _ (by simp; omega)), hb⟩
      rw [hF]; simp [hsp, show ((e : Int) + -e).toNat = 0 by omega]

/-- `Math.round/3` hands a `Decimal` to `Localize.Utils.Decimal.round/3`. -/
theorem math_round_eval (s c e p : Int) (mode : Term) :
    Elixir.Localize.Utils.Math.«round/3» (dec s c e) (.integer p) mode = «round/3» (dec s c e) (.integer p) mode := by
  rw [Elixir.Localize.Utils.Math.«round/3».eq_def]
  simp [dec, Term.getMapKeys]

/-- `round_fraction/3` rounds a `Decimal` and reduces it. -/
theorem round_fraction_eval (s c e p : Int) (mode : Term) :
    Elixir.Localize.Utils.Math.«round_fraction/3» (dec s c e) (.integer p) mode =
      («round/3» (dec s c e) (.integer p) mode >>= «reduce/1») := by
  have h := math_round_eval s c e p mode
  simp only [dec] at h ⊢
  simp [Elixir.Localize.Utils.Math.«round_fraction/3», Term.getMapKeys, h]

/-- `Math.pad_fraction/3` pads to the minimum, except an empty fraction when stripping. -/
theorem math_pad_eval (fraction : List Term) (minimum : Int) (strip : Bool) :
    Elixir.Localize.Utils.Math.«pad_fraction/3» (Term.list fraction) (.integer minimum) (boolAtom strip) =
      .ok (Term.list (if strip ∧ fraction = [] then []
        else fraction ++ List.replicate (minimum - fraction.length).toNat (.integer 0))) := by
  have hp := pad_eval fraction minimum (.integer 0)
  rcases fraction with _ | ⟨x, xs⟩ <;> cases strip <;> simp at hp <;>
    simp [Elixir.Localize.Utils.Math.«pad_fraction/3», boolAtom, hp]

set_option linter.unusedSimpArgs false in
/-- `fraction_padded?/5` holds of digits within the bounds that spell the rounded coefficient. -/
theorem padded_core (whole padded : List Term) (digits : List Int) (s s' c e minimum maximum : Int) (strip : Bool)
    (split : whole ++ padded = digits.map .integer)
    (value : spell digits 0 * 10 ^ (maximum - padded.length).toNat = c)
    (long : padded.length ≤ maximum) (nonneg : 0 ≤ c) (hmin : 0 ≤ minimum)
    (short : minimum ≤ padded.length ∨ (strip = true ∧ padded = []))
    (last : padded.length ≤ minimum ∨ «last_nonzero?/1» (Term.list padded) = .ok Term.true)
    (integral : strip = false ∨ c % 10 ^ maximum.toNat ≠ 0 ∨ padded = []) :
    «fraction_padded?/5» (.tuple #[Term.list whole, Term.list padded, .integer s]) (dec s' c e)
      (.integer minimum) (.integer maximum) (boolAtom strip) = .ok Term.true := by
  have hten : «ten_to/1» (.integer (maximum - padded.length)) =
      .ok (.integer (10 ^ (maximum - padded.length).toNat)) := by
    rw [show maximum - padded.length = (((maximum - padded.length).toNat : Nat) : Int) by omega, ten_to_power]
    simp
  have htm : «ten_to/1» (.integer maximum) = .ok (.integer (10 ^ maximum.toNat)) := by
    have h := ten_to_power maximum.toNat
    rwa [show ((maximum.toNat : Nat) : Int) = maximum by omega] at h
  have hpow : (10 : Int) ^ maximum.toNat ≠ 0 := Int.ne_of_gt (Int.pow_pos (by decide))
  have hmodeq : c.tmod (10 ^ maximum.toNat) = c % 10 ^ maximum.toNat := Int.tmod_eq_emod_of_nonneg nonneg
  have hle : (compare (padded.length : Int) maximum).isLE = true := by
    rw [isLE_decide]; simp; omega
  have value' : spell digits 0 * 10 ^ (maximum.toNat - padded.length) = c := by
    rw [show maximum.toNat - padded.length = (maximum - padded.length).toNat by omega]; exact value
  rcases integral with hx | hx | hx
  rotate_left 2
  · subst hx
    simp at hten value' split long
    have hl : (compare (0 : Int) maximum).isLE = true := by rw [isLE_decide]; simpa using long
    cases strip <;> by_cases hm : c % 10 ^ maximum.toNat = 0 <;> by_cases h0 : minimum ≤ 0 <;>
      simp_all [Int.not_lt.mpr hmin, «fraction_padded?/5», «places_bounded?/5», dec, Term.getMapKeys, Erlang.erlang.«=</2», Erlang.erlang.«>=/2»,
        isGE_decide, isLE_decide, undigits_eval, boolAtom, Erlang.erlang.«==/2», Erlang.erlang.«length/1»,
        Erlang.erlang.«rem/2», Erlang.erlang.«/=/2», Term.compare]
  all_goals cases strip <;> by_cases hm : c % 10 ^ maximum.toNat = 0
  all_goals try (first | (simp at hx; done) | exact absurd hm hx)
  all_goals
    by_cases h1 : minimum ≤ padded.length
    · by_cases h2 : (padded.length : Int) ≤ minimum
      · simp [«fraction_padded?/5», «places_bounded?/5», dec, Term.getMapKeys, Erlang.erlang.«=</2», Erlang.erlang.«>=/2», isGE_decide,
          isLE_decide, hle, h1, h2, split, undigits_eval, hten, value', Erlang.erlang.«==/2», boolAtom, htm,
          Erlang.erlang.«rem/2», hmodeq, Erlang.erlang.«/=/2», hx, hpow, Term.compare, hm]
      · simp [«fraction_padded?/5», «places_bounded?/5», dec, Term.getMapKeys, Erlang.erlang.«=</2», Erlang.erlang.«>=/2», isGE_decide,
          isLE_decide, hle, h1, h2, last.resolve_left h2, split, undigits_eval, hten, value', Erlang.erlang.«==/2»,
          boolAtom, htm, Erlang.erlang.«rem/2», hmodeq, Erlang.erlang.«/=/2», hx, hpow, Term.compare, hm]
    · rcases short.resolve_left h1 with ⟨⟨⟩, rfl⟩
      all_goals (simp at hten value' split long <;>
        simp_all [Int.not_lt.mpr hmin, «fraction_padded?/5», «places_bounded?/5», dec, Term.getMapKeys, Erlang.erlang.«=</2»,
          Erlang.erlang.«>=/2», isGE_decide, isLE_decide, undigits_eval, boolAtom, Erlang.erlang.«==/2»,
          Erlang.erlang.«length/1», Erlang.erlang.«rem/2», Erlang.erlang.«/=/2», Term.compare])

/-- A reduced coefficient times a power of ten is not a multiple of a larger power. -/
theorem not_multiple (r : Int) (j k : Nat) (hr : r % 10 ≠ 0) (hk : j < k) : (r * 10 ^ j) % 10 ^ k ≠ 0 := by
  intro h
  obtain ⟨q, hq⟩ := Int.dvd_of_emod_eq_zero h
  obtain ⟨t, ht⟩ : ∃ t, k = j + (t + 1) := ⟨k - j - 1, by omega⟩
  rw [ht, Int.pow_add, Int.mul_assoc, Int.mul_comm r] at hq
  have hpos : (10 : Int) ^ j ≠ 0 := Int.ne_of_gt (Int.pow_pos (by decide))
  have hrq : r = 10 ^ (t + 1) * q := Int.eq_of_mul_eq_mul_left hpos hq
  apply hr
  rw [hrq, Int.pow_succ, Int.mul_comm ((10 : Int) ^ t) 10, Int.mul_assoc]
  simp

/-- `round/3` to `p` places then `reduce/1`: a reduced coefficient `r` at `-p + j` with `c = r * 10^j`. -/
theorem round_reduce_eval (s : Int) (n : Nat) (e p : Int) (mode : String)
    (hm : mode = "down" ∨ mode = "up" ∨ mode = "ceiling" ∨ mode = "floor" ∨ mode = "half_up" ∨
      mode = "half_down" ∨ mode = "half_even")
    (hs : s = 1 ∨ s = -1) (hp : e + p ≤ 6178) (hp0 : 0 ≤ p) :
    ∃ (c : Int) (r : Nat) (j : Nat),
      «round/3» (dec s n e) (.integer p) (.atom mode) = .ok (dec s c (-p)) ∧
      «reduce/1» (dec s c (-p)) = .ok (dec s r (-p + j)) ∧ c = r * 10 ^ j ∧
      ((r = 0 ∧ -p + j = 0) ∨ (0 < r ∧ r % 10 ≠ 0)) := by
  obtain ⟨c, hc, hr⟩ := round_at_places s n e p mode hm hs hp
  by_cases zero : c = 0
  · subst zero
    refine ⟨0, 0, p.toNat, hr, ?_, by simp, Or.inl ⟨rfl, by omega⟩⟩
    rw [show -p + (p.toNat : Int) = 0 by omega]
    exact reduce_zero s (-p)
  · obtain ⟨r, j, hred, hrj, hz, hpos⟩ := reduce_int s c (-p) (by omega)
    obtain ⟨m, rfl⟩ := Int.eq_ofNat_of_zero_le (Int.le_of_lt hpos)
    exact ⟨c, m, j, hr, hred, hrj.symm, Or.inr ⟨by omega, by omega⟩⟩

/-- The digits of `c` at `maximum` places, `c` being `r` with `j` zeros after it: the fraction `to_tuple/1` splits off,
padded to `minimum`. -/
theorem padded_facts (s : Int) (r j : Nat) (c minimum maximum : Int) (strip : Bool) (hs : s = 1 ∨ s = -1)
    (h0 : 0 ≤ minimum) (ordered : minimum ≤ maximum) (hcr : c = r * 10 ^ j)
    (reduced : (r = 0 ∧ -maximum + j = 0) ∨ (0 < r ∧ r % 10 ≠ 0)) :
    ∃ (whole fraction padded : List Term) (digits : List Int),
      «to_tuple/1» (dec s r (-maximum + j)) = .ok (.tuple #[Term.list whole, Term.list fraction, .integer s]) ∧
      Elixir.Localize.Utils.Math.«pad_fraction/3» (Term.list fraction) (.integer minimum) (boolAtom strip) =
        .ok (Term.list padded) ∧
      whole ++ padded = digits.map .integer ∧ (∀ d ∈ digits, 0 ≤ d ∧ d ≤ 9) ∧
      spell digits 0 * 10 ^ (maximum - padded.length).toNat = c ∧
      padded.length ≤ maximum ∧ 0 ≤ c ∧
      (minimum ≤ padded.length ∨ (strip = true ∧ padded = [])) ∧
      (padded.length ≤ minimum ∨ «last_nonzero?/1» (Term.list padded) = .ok Term.true) ∧
      (strip = false ∨ c % 10 ^ maximum.toNat ≠ 0 ∨ padded = []) := by
  obtain ⟨whole, fraction, digits, htuple, split, hlen, value, last, bounds⟩ :=
    split_facts s hs r (-maximum + j) reduced
  have hpad := math_pad_eval fraction minimum strip
  have hF : (fraction.length : Int) ≤ maximum := by omega
  have hc0 : 0 ≤ c := by rw [hcr]; exact Int.mul_nonneg (by omega) (Int.pow_nonneg (by decide))
  have hshift : ((fraction.length : Int) + (-maximum + j)) = ((fraction.length + (-maximum + j)).toNat : Int) := by
    omega
  by_cases stripped : strip = true ∧ fraction = []
  · obtain ⟨rfl, rfl⟩ := stripped
    simp at hpad
    refine ⟨whole, [], [], digits, htuple, hpad, by simpa using split, bounds,
      by simp at value ⊢; rw [value, hcr, Int.mul_assoc, ← Int.pow_add]; congr 2; simp at hlen; omega,
      by simp; omega, hc0, Or.inr ⟨rfl, rfl⟩, Or.inl (by simp; omega), Or.inr (Or.inr rfl)⟩
  · simp only [stripped, ↓reduceIte] at hpad
    generalize hq : (minimum - fraction.length).toNat = q at hpad
    have hP : (fraction ++ List.replicate q (Term.integer 0)).length = fraction.length + q := by simp
    refine ⟨whole, fraction, fraction ++ List.replicate q (.integer 0), digits ++ List.replicate q 0, htuple, hpad,
      by rw [← List.append_assoc, split]; simp, ?_, ?_, by rw [hP]; push_cast; omega, hc0,
      Or.inl (by rw [hP]; push_cast; omega), ?_, ?_⟩
    · intro d member
      rcases List.mem_append.mp member with member | member
      · exact bounds d member
      · simp [List.mem_replicate] at member; omega
    · rw [hP, spell_append, spell_zeros, value, hcr, Int.mul_assoc, Int.mul_assoc, ← Int.pow_add, ← Int.pow_add]
      push_cast
      rw [show (fraction.length + (-maximum + j)).toNat + (q + (maximum - (fraction.length + q)).toNat) = j by
        omega]
    · rw [hP]
      by_cases small : (fraction.length : Int) ≤ minimum
      · exact Or.inl (by push_cast; omega)
      · have hq0 : q = 0 := by omega
        subst hq0
        rcases last with empty | nonzero
        · subst empty; simp at small; omega
        · exact Or.inr (by simpa using nonzero)
    · by_cases hst : strip = true
      · have hne : fraction ≠ [] := fun h => stripped ⟨hst, h⟩
        have hlt : j < maximum.toNat := by
          have : fraction.length ≠ 0 := by simpa using hne
          omega
        have hr : ((r : Nat) : Int) % 10 ≠ 0 := by
          rcases reduced with ⟨rfl, hz⟩ | ⟨_, hz⟩
          · exfalso; apply hne; exact List.eq_nil_of_length_eq_zero (by omega)
          · omega
        exact Or.inr (Or.inl (by rw [hcr]; exact not_multiple r j maximum.toNat hr hlt))
      · exact Or.inl (by simpa using hst)

/-- `Math.fraction_digits/5` on a `Decimal`: the integer and fraction digits it returns, the coefficient
`round/3` gives at `maximum` places, and the facts `padded_core` needs about them. -/
theorem fraction_digits_facts (s : Int) (n : Nat) (e minimum maximum : Int) (mode : String) (strip : Bool)
    (hm : mode = "down" ∨ mode = "up" ∨ mode = "ceiling" ∨ mode = "floor" ∨ mode = "half_up" ∨
      mode = "half_down" ∨ mode = "half_even")
    (hs : s = 1 ∨ s = -1) (hp : e + maximum ≤ 6178) (h0 : 0 ≤ minimum) (ordered : minimum ≤ maximum) :
    ∃ (c : Int) (whole padded : List Term) (digits : List Int),
      «round/3» (dec s n e) (.integer maximum) (.atom mode) = .ok (dec s c (-maximum)) ∧
      Elixir.Localize.Utils.Math.«fraction_digits/5» (dec s n e) (.integer maximum) (.integer minimum)
        (.atom mode) (boolAtom strip) = .ok (.tuple #[Term.list whole, Term.list padded, .integer s]) ∧
      whole ++ padded = digits.map .integer ∧ (∀ d ∈ digits, 0 ≤ d ∧ d ≤ 9) ∧
      spell digits 0 * 10 ^ (maximum - padded.length).toNat = c ∧
      padded.length ≤ maximum ∧ 0 ≤ c ∧
      (minimum ≤ padded.length ∨ (strip = true ∧ padded = [])) ∧
      (padded.length ≤ minimum ∨ «last_nonzero?/1» (Term.list padded) = .ok Term.true) ∧
      (strip = false ∨ c % 10 ^ maximum.toNat ≠ 0 ∨ padded = []) := by
  obtain ⟨c, r, j, hround, hred, hcr, reduced⟩ := round_reduce_eval s n e maximum mode hm hs hp (by omega)
  obtain ⟨whole, fraction, padded, digits, htuple, hpad, rest⟩ :=
    padded_facts s r j c minimum maximum strip hs h0 ordered hcr (by simpa using reduced)
  refine ⟨c, whole, padded, digits, hround, ?_, rest⟩
  simp [Elixir.Localize.Utils.Math.«fraction_digits/5», round_fraction_eval, hround, hred, htuple, hpad]

/-- The law's `ensures`. -/
theorem fraction_digits_holds (s : Int) (n : Nat) (e minimum maximum : Int) (mode : String) (strip : Bool)
    (hm : mode = "down" ∨ mode = "up" ∨ mode = "ceiling" ∨ mode = "floor" ∨ mode = "half_up" ∨
      mode = "half_down" ∨ mode = "half_even")
    (hs : s = 1 ∨ s = -1) (hp : e + maximum ≤ 6178) (h0 : 0 ≤ minimum) (ordered : minimum ≤ maximum) :
    «fraction_digits_rounded:ensures/7» (.integer s) (.integer n) (.integer e) (.integer minimum)
      (.integer maximum) (.atom mode) (boolAtom strip) = .ok Term.true := by
  obtain ⟨c, whole, padded, digits, hround, hfd, split, -, value, long, hc0, short, last, integral⟩ :=
    fraction_digits_facts s n e minimum maximum mode strip hm hs hp h0 ordered
  have hc := padded_core whole padded digits s s c (-maximum) minimum maximum strip split value long hc0 h0
    short last integral
  simp [«fraction_digits_rounded:ensures/7», new3_eval s n e hs (by omega), hfd, hround, hc]

/-- A term `is_boolean/1` accepts is `true` or `false`. -/
theorem boolean_of (t : Term) (h : Erlang.erlang.«is_boolean/1» t = .ok Term.true) : ∃ b, t = boolAtom b := by
  by_cases ht : t = .atom "true"
  · exact ⟨true, by simp [ht, boolAtom]⟩
  · by_cases hf : t = .atom "false"
    · exact ⟨false, by simp [hf, boolAtom]⟩
    · cases t <;> simp_all [Erlang.erlang.«is_boolean/1», Term.true]

end Elixir.Localize.Utils.DecimalLawsTest
