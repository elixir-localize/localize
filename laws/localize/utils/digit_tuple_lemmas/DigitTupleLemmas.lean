module

public import DecimalFractionLemmas

@[expose] public section

/-!
Lemmas for `digit_tuple_rounded/10`: the formatter's digit pipeline after
`Math.fraction_digits/5`. `output_eval`, `pad_integer_eval` and
`truncate_eval` evaluate the three `Digits` steps, `kept_spell` and
`mod_shift` say what the kept integer digits spell, and
`digit_tuple_holds` reads the tuple back through `padded_core`.
-/

open Lynx
open Elixir.Localize.Utils.Decimal
open Elixir.Localize.Utils.Digits

namespace Elixir.Localize.Utils.DecimalLawsTest

/-- `Digits.characters/1` adds `?0` to every digit. -/
theorem characters_eval : ∀ l : List Int,
    «characters/1» (Term.list (l.map .integer)) = .ok (Term.list ((l.map (· + 48)).map .integer))
  | [] => by rw [«characters/1».eq_def]; rfl
  | d :: l => by
    rw [«characters/1».eq_def]
    simp [characters_eval l]

/-- The law's `uncharacters/1` subtracts `?0` from every character. -/
theorem uncharacters_eval : ∀ l : List Int,
    «uncharacters/1» (Term.list (l.map .integer)) = .ok (Term.list ((l.map (· - 48)).map .integer))
  | [] => by rw [«uncharacters/1».eq_def]; rfl
  | d :: l => by
    rw [«uncharacters/1».eq_def]
    simp [uncharacters_eval l]

/-- `uncharacters/1` reads back what `characters/1` writes. -/
theorem uncharacters_characters (l : List Int) :
    «uncharacters/1» (Term.list (List.map (Term.integer ∘ fun x => x + 48) l)) = .ok (Term.list (l.map .integer)) := by
  have hr : (l.map (· + 48)).map (· - 48) = l := by
    induction l with
    | nil => rfl
    | cons d l ih => simp at ih ⊢; exact ih
  have h := uncharacters_eval (l.map (· + 48))
  rw [hr] at h
  simpa using h

/-- `length/1` counts a proper list. -/
theorem length_eval : ∀ l : List Term, Erlang.erlang.«length/1» (Term.list l) = .ok (.integer l.length)
  | [] => rfl
  | x :: l => by
    have h := length_eval l
    simp only [Term.list] at h ⊢
    rw [Erlang.erlang.«length/1», h]
    simp

/-- `drop_leading/2` drops `count` elements from the front of a list, or all of them. -/
theorem drop_eval : ∀ (digits : List Term) (count : Int),
    «drop_leading/2» (Term.list digits) (.integer count) = .ok (Term.list (digits.drop count.toNat))
  | [], count => by
    rw [«drop_leading/2».eq_def]; simp
  | d :: digits, count => by
    rw [«drop_leading/2».eq_def]
    by_cases positive : 0 < count
    · have hgt : compare count 0 = Ordering.gt := Int.compare_eq_gt.mpr positive
      have ih := drop_eval digits (count - 1)
      have ht : count.toNat = (count - 1).toNat + 1 := by omega
      simp [Erlang.erlang.«>/2», hgt, ih]
      rw [ht]
      rfl
    · have hng : ¬ compare count 0 = Ordering.gt := by rw [Int.compare_eq_gt]; omega
      have ht : count.toNat = 0 := by omega
      simp [Erlang.erlang.«>/2», hng, ht]

/-- `Integer.digits/1` spells a natural number. -/
theorem exponent_digits (k : Nat) : ∃ D : List Int,
    Elixir.Integer.«digits/1» (.integer k) = .ok (Term.list (D.map .integer)) ∧ spell D 0 = k := by
  by_cases zero : k = 0
  · subst zero
    exact ⟨[0], by simp [Elixir.Integer.«digits/1», Elixir.Integer.«digits/2»], rfl⟩
  · obtain ⟨front, hf, hs, -, -⟩ := digits_spell k []
    refine ⟨front, ?_, hs⟩
    simp only [List.append_nil, List.map_nil] at hf
    simp [Elixir.Integer.«digits/1», Elixir.Integer.«digits/2», hf]
    split
    · rename_i heq; simp at heq; omega
    · rfl

/-- `output_tuple/1` writes the digits as characters and the exponent as its sign and digits. -/
theorem output_eval (W P : List Int) (s x : Int) : ∃ (E : List Int) (es : Int),
    Elixir.Localize.Utils.Digits.«output_tuple/1»
        (.tuple #[.tuple #[Term.list (W.map .integer), Term.list (P.map .integer), .integer s], .integer x]) =
      .ok (.tuple #[.integer s, Term.list ((W.map (· + 48)).map .integer),
        Term.list ((P.map (· + 48)).map .integer), .integer es, Term.list ((E.map (· + 48)).map .integer)]) ∧
      es * spell E 0 = x := by
  obtain ⟨E, hd, hs⟩ := exponent_digits x.natAbs
  have habs : Erlang.erlang.«abs/1» (.integer x) = .ok (.integer (x.natAbs : Int)) := by
    simp [Erlang.erlang.«abs/1»]
  rcases Int.lt_or_le x 0 with neg | nonneg
  · refine ⟨E, -1, ?_, by rw [hs]; omega⟩
    have hlt : compare x 0 = .lt := Int.compare_eq_lt.mpr neg
    simp [Elixir.Localize.Utils.Digits.«output_tuple/1», habs, hd, characters_eval, Erlang.erlang.«>=/2», hlt]
  · refine ⟨E, 1, ?_, by rw [hs]; omega⟩
    have hge : (compare x 0).isGE = true := by
      rcases Int.lt_or_eq_of_le nonneg with lt | eq
      · rw [Int.compare_eq_gt.mpr lt]; rfl
      · rw [Int.compare_eq_eq.mpr eq.symm]; rfl
    have hv : (x.natAbs : Int) = x := by omega
    rw [hv] at hd habs
    simp [Elixir.Localize.Utils.Digits.«output_tuple/1», habs, hd, characters_eval, Erlang.erlang.«>=/2», hge]

/-- `pad_integer/2` puts zeros in front of the integer up to the minimum. -/
theorem pad_integer_eval (sign fraction es e : Term) (digits : List Term) (minimum : Int) :
    Elixir.Localize.Utils.Digits.«pad_integer/2» (.tuple #[sign, Term.list digits, fraction, es, e])
        (.integer minimum) =
      .ok (.tuple #[sign, Term.list (List.replicate (minimum - digits.length).toNat (.integer 48) ++ digits),
        fraction, es, e]) := by
  simp [Elixir.Localize.Utils.Digits.«pad_integer/2», zeros_eval]

/-- `truncate_integer/2` with a maximum of zero returns the tuple. -/
theorem truncate_zero (t : Term) :
    Elixir.Localize.Utils.Digits.«truncate_integer/2» t (.integer 0) = .ok t := by
  rw [Elixir.Localize.Utils.Digits.«truncate_integer/2».eq_def]
  rfl

/-- `truncate_integer/2` with any other maximum drops the integer's excess front. -/
theorem truncate_eval (sign fraction es e : Term) (digits : List Term) (maximum : Int) (nonzero : maximum ≠ 0) :
    Elixir.Localize.Utils.Digits.«truncate_integer/2» (.tuple #[sign, Term.list digits, fraction, es, e])
        (.integer maximum) =
      .ok (.tuple #[sign, Term.list (digits.drop ((digits.length : Int) - maximum).toNat), fraction, es, e]) := by
  rw [Elixir.Localize.Utils.Digits.«truncate_integer/2».eq_def]
  split
  · rename_i heq; simp at heq; omega
  · rename_i heq _
    simp at heq
    obtain ⟨rfl, rfl, rfl, rfl, rfl⟩ := heq
    simp [drop_eval]
  · rename_i h _
    exact (h sign (Term.list digits) fraction es e rfl).elim

/-- The digit tuple after `output_tuple/1`, `pad_integer/2` and `truncate_integer/2`. -/
theorem tail_eval (W P : List Int) (s x imin imax : Int) :
    ∃ (E : List Int) (es : Int),
      (Elixir.Localize.Utils.Digits.«output_tuple/1»
          (.tuple #[.tuple #[Term.list (W.map .integer), Term.list (P.map .integer), .integer s], .integer x]) >>=
        fun t => Elixir.Localize.Utils.Digits.«pad_integer/2» t (.integer imin) >>=
        fun t => Elixir.Localize.Utils.Digits.«truncate_integer/2» t (.integer imax)) =
      .ok (.tuple #[.integer s,
        Term.list (((if imax = 0 then List.replicate (imin - W.length).toNat 0 ++ W
          else (List.replicate (imin - W.length).toNat 0 ++ W).drop
            (((imin - W.length).toNat + W.length : Nat) - imax).toNat).map (· + 48)).map .integer),
        Term.list ((P.map (· + 48)).map .integer), .integer es, Term.list ((E.map (· + 48)).map .integer)]) ∧
      es * spell E 0 = x := by
  obtain ⟨E, es, ho, he⟩ := output_eval W P s x
  refine ⟨E, es, ?_, he⟩
  by_cases zero : imax = 0
  · subst zero
    simp [ho, pad_integer_eval, truncate_zero]
  · simp [ho, pad_integer_eval, truncate_eval _ _ _ _ _ imax zero, zero]


/-- Spelling after a value shifts the value past the digits. -/
theorem spell_shift (digits : List Int) (value : Int) :
    spell digits value = value * 10 ^ digits.length + spell digits 0 := by
  induction digits generalizing value with
  | nil => simp [spell]
  | cons digit digits ih =>
    simp only [spell, List.length_cons]
    rw [ih (value * 10 + digit), ih (0 * 10 + digit)]
    simp [Int.pow_succ', Int.add_mul, Int.mul_assoc]
    omega

/-- Digits spell a value below ten to their count. -/
theorem spell_bounds (digits : List Int) (h : ∀ d ∈ digits, 0 ≤ d ∧ d ≤ 9) :
    0 ≤ spell digits 0 ∧ spell digits 0 < 10 ^ digits.length := by
  induction digits with
  | nil => simp [spell]
  | cons digit digits ih =>
    have hd := h digit (by simp)
    have ⟨lo, hi⟩ := ih (fun d m => h d (by simp [m]))
    have hp : (0 : Int) < 10 ^ digits.length := Int.pow_pos (by decide)
    simp only [spell, List.length_cons]
    rw [spell_shift digits (0 * 10 + digit), Int.pow_succ']
    constructor
    · have := Int.mul_nonneg (show (0 : Int) ≤ 0 * 10 + digit by omega) (Int.le_of_lt hp); omega
    · have : (0 * 10 + digit) * 10 ^ digits.length ≤ 9 * 10 ^ digits.length :=
        Int.mul_le_mul_of_nonneg_right (by omega) (Int.le_of_lt hp)
      omega

/-- Leading zeros spell nothing. -/
theorem spell_leading (count : Nat) (digits : List Int) :
    spell (List.replicate count 0 ++ digits) 0 = spell digits 0 := by
  rw [spell_append, spell_zeros]
  simp

/-- `(A * N + b) % (M * N)` keeps `A % M` above a `b` below `N`. -/
theorem mod_shift (A b M N : Int) (hM : 0 < M) (hb : 0 ≤ b) (hbN : b < N) :
    (A * N + b) % (M * N) = (A % M) * N + b := by
  have hr0 : 0 ≤ A % M := Int.emod_nonneg A (by omega)
  have hrM : A % M < M := Int.emod_lt_of_pos A hM
  have hN : 0 < N := by omega
  have hsplit : A * N + b = ((A % M) * N + b) + (M * N) * (A / M) := by
    have h := Int.emod_add_mul_ediv A M
    have : A * N = (A % M) * N + (M * N) * (A / M) := by
      conv => lhs; rw [← h]
      rw [Int.add_mul, Int.mul_assoc, Int.mul_comm (A / M) N, ← Int.mul_assoc]
    omega
  rw [hsplit, Int.add_mul_emod_self_left]
  apply Int.emod_eq_of_lt
  · exact Int.add_nonneg (Int.mul_nonneg hr0 (Int.le_of_lt hN)) hb
  · have : (A % M) * N ≤ (M - 1) * N := Int.mul_le_mul_of_nonneg_right (by omega) (Int.le_of_lt hN)
    have : (M - 1) * N = M * N - N := by rw [Int.sub_mul, Int.one_mul]
    omega

/-- Dropping digits from the front keeps the value below ten to the count left. -/
theorem spell_drop (L : List Int) (h : ∀ d ∈ L, 0 ≤ d ∧ d ≤ 9) (d : Nat) :
    spell (L.drop d) 0 = spell L 0 % 10 ^ (L.length - d) := by
  have hsplit : spell L 0 = spell (L.take d) 0 * 10 ^ (L.drop d).length + spell (L.drop d) 0 := by
    conv => lhs; rw [← List.take_append_drop d L]
    rw [spell_append, spell_shift]
  have hb := spell_bounds (L.drop d) (fun x m => h x (List.mem_of_mem_drop m))
  rw [hsplit, List.length_drop]
  rw [Int.add_comm, Int.add_mul_emod_self_right]
  exact (Int.emod_eq_of_lt hb.1 (by simpa using hb.2)).symm

/-- A remainder scales with a positive multiplier. -/
theorem mod_scale (X Y r : Int) (hY : 0 < Y) (hr : 0 < r) : (X * r) % (Y * r) = (X % Y) * r := by
  have h := Int.emod_add_mul_ediv X Y
  have hm0 : 0 ≤ X % Y := Int.emod_nonneg X (by omega)
  have hmY : X % Y < Y := Int.emod_lt_of_pos X hY
  have hsplit : X * r = (X % Y) * r + (Y * r) * (X / Y) := by
    conv => lhs; rw [← h]
    rw [Int.add_mul, Int.mul_assoc, Int.mul_comm (X / Y) r, ← Int.mul_assoc]
  rw [hsplit, Int.add_mul_emod_self_left]
  apply Int.emod_eq_of_lt
  · exact Int.mul_nonneg hm0 (Int.le_of_lt hr)
  · exact Int.mul_lt_mul_of_pos_right hmY hr

/-- Two digit lists spell the first shifted past the second. -/
theorem spell_concat (front back : List Int) :
    spell (front ++ back) 0 = spell front 0 * 10 ^ back.length + spell back 0 := by
  rw [spell_append, spell_shift]

/-- `kept/3` keeps the rounded coefficient, or its last `imax + max` digits. -/
theorem kept_eval (s c maximum imax : Int) (hc : 0 ≤ c) (hm : 0 ≤ maximum) (hi : 0 ≤ imax) :
    «kept/3» (dec s c (-maximum)) (.integer maximum) (.integer imax) =
      .ok (dec s (if imax = 0 then c else c % 10 ^ (imax + maximum).toNat) (-maximum)) := by
  by_cases zero : imax = 0
  · subst zero
    rw [«kept/3».eq_def]
    simp
  · have ht := ten_to_power (imax + maximum).toNat
    rw [show (((imax + maximum).toNat : Nat) : Int) = imax + maximum by omega] at ht
    have hmod : c.tmod (10 ^ (imax + maximum).toNat) = c % 10 ^ (imax + maximum).toNat :=
      Int.tmod_eq_emod_of_nonneg hc
    rw [«kept/3».eq_def]
    split
    · rename_i heq; simp at heq; omega
    · have hpow : (10 : Int) ^ (imax + maximum).toNat ≠ 0 := Int.ne_of_gt (Int.pow_pos (by decide))
      simp [dec, Term.getMapKeys, ht, Erlang.erlang.«rem/2», hmod, zero, hpow,
        Erlang.maps.«update/3», Term.mapLookup, Term.mapPut]

/-- `digits?/1` accepts digits. -/
theorem digits_check : ∀ (l : List Int), (∀ d ∈ l, 0 ≤ d ∧ d ≤ 9) →
    «digits?/1» (Term.list (l.map .integer)) = .ok Term.true
  | [], _ => by rw [«digits?/1».eq_def]; rfl
  | d :: l, h => by
    have hd := h d (by simp)
    have hge : (compare d 0).isGE = true := by rw [isGE_decide]; simp; omega
    have hle : (compare d 9).isLE = true := by rw [isLE_decide]; simp; omega
    rw [«digits?/1».eq_def]
    simp [digits_check l (fun x m => h x (by simp [m])), Erlang.erlang.«is_integer/1», Erlang.erlang.«>=/2»,
      Erlang.erlang.«=</2», hge, hle, Lynx.Except.andAlso, Term.true]

/-- `integer_bounded?/3` of a count within the bounds. -/
theorem bounded_check (count imin imax : Int) (lo : imin ≤ count) (hi : imax = 0 ∨ count ≤ imax) :
    «integer_bounded?/3» (.integer count) (.integer imin) (.integer imax) = .ok Term.true := by
  have hge : (compare count imin).isGE = true := by rw [isGE_decide]; simp; omega
  rw [«integer_bounded?/3».eq_def]
  split
  · simp [Erlang.erlang.«>=/2», hge, Term.true]
  · rename_i hne
    have hnz : imax ≠ 0 := fun h => hne (by rw [h])
    have hle : (compare count imax).isLE = true := by rw [isLE_decide]; simp; omega
    simp [Erlang.erlang.«>=/2», Erlang.erlang.«=</2», hge, hle, Lynx.Except.andAlso, Term.true]

/-- `digit_tuple?/8` of a tuple whose digits satisfy the bounds and spell the kept coefficient. -/
theorem spec_holds (K P E : List Int) (s c es x minimum maximum imin imax : Int) (strip : Bool)
    (hK : ∀ d ∈ K, 0 ≤ d ∧ d ≤ 9) (hP : ∀ d ∈ P, 0 ≤ d ∧ d ≤ 9)
    (lo : imin ≤ K.length) (hi : imax = 0 ∨ (K.length : Int) ≤ imax) (hi0 : 0 ≤ imax)
    (value : spell (K ++ P) 0 * 10 ^ (maximum - P.length).toNat =
      if imax = 0 then c else c % 10 ^ (imax + maximum).toNat)
    (long : P.length ≤ maximum) (nonneg : 0 ≤ c) (h0 : 0 ≤ minimum)
    (short : minimum ≤ P.length ∨ (strip = true ∧ P = []))
    (last : P.length ≤ minimum ∨ «last_nonzero?/1» (Term.list (P.map .integer)) = .ok Term.true)
    (integral : strip = false ∨ c % 10 ^ maximum.toNat ≠ 0 ∨ P = [])
    (exponent : es * spell E 0 = x) :
    «digit_tuple?/8» (.tuple #[.integer s, Term.list ((K.map (· + 48)).map .integer),
        Term.list ((P.map (· + 48)).map .integer), .integer es, Term.list ((E.map (· + 48)).map .integer)])
      (.integer s) (dec s c (-maximum)) (.integer minimum) (.integer maximum) (boolAtom strip) (.integer x)
      (.tuple #[.integer imin, .integer imax]) = .ok Term.true := by
  have hkept := kept_eval s c maximum imax nonneg (by omega) hi0
  generalize hc' : (if imax = 0 then c else c % 10 ^ (imax + maximum).toNat) = c' at hkept value
  have hc0 : 0 ≤ c' := by
    rw [← hc']; split
    · exact nonneg
    · exact Int.emod_nonneg _ (Int.ne_of_gt (Int.pow_pos (by decide)))
  have hint : strip = false ∨ c' % 10 ^ maximum.toNat ≠ 0 ∨ P = [] := by
    rcases integral with h | h | h
    · exact Or.inl h
    · refine Or.inr (Or.inl ?_)
      rw [← hc']
      split
      · exact h
      · rw [Int.emod_emod_of_dvd]
        · exact h
        · exact ⟨10 ^ imax.toNat, by rw [← Int.pow_add]; congr 1; omega⟩
    · exact Or.inr (Or.inr h)
  have hc := padded_core (K.map .integer) (P.map .integer) (K ++ P) s s c' (-maximum) minimum maximum strip
    (by simp) (by simpa using value) (by simpa using long) hc0 h0 (by simpa using short) (by simpa using last)
    (by simpa using hint)
  have hu := undigits_eval E 0
  simp [«digit_tuple?/8», uncharacters_characters, digits_check K hK, digits_check P hP,
    bounded_check K.length imin imax lo hi, hkept, hc, Erlang.erlang.«==/2», Lynx.Except.andAlso, hu, exponent,
    Term.true]

/-- The kept integer digits spell the integer part's last `imax` digits. -/
theorem kept_spell (W : List Int) (hW : ∀ d ∈ W, 0 ≤ d ∧ d ≤ 9) (z imax : Nat) (positive : 0 < imax) :
    spell ((List.replicate z 0 ++ W).drop (((z + W.length : Nat) : Int) - imax).toNat) 0 =
      spell W 0 % 10 ^ imax := by
  have hL : ∀ d ∈ List.replicate z 0 ++ W, 0 ≤ d ∧ d ≤ 9 := by
    intro d member
    rcases List.mem_append.mp member with member | member
    · simp [List.mem_replicate] at member; omega
    · exact hW d member
  rw [spell_drop _ hL, spell_leading]
  simp only [List.length_append, List.length_replicate]
  by_cases short : z + W.length ≤ imax
  · have hb := spell_bounds W hW
    have hd : ((((z + W.length : Nat) : Int) - imax).toNat) = 0 := by omega
    rw [hd, Nat.sub_zero]
    have h1 : (10 : Int) ^ W.length ≤ 10 ^ (z + W.length) := by
      have := Nat.pow_le_pow_right (show 0 < 10 by decide) (show W.length ≤ z + W.length by omega)
      exact_mod_cast this
    have h2 : (10 : Int) ^ (z + W.length) ≤ 10 ^ imax := by
      have := Nat.pow_le_pow_right (show 0 < 10 by decide) short
      exact_mod_cast this
    rw [Int.emod_eq_of_lt hb.1 (by omega), Int.emod_eq_of_lt hb.1 (by omega)]
  · rw [show z + W.length - ((((z + W.length : Nat) : Int) - imax).toNat) = imax by omega]

/-- The law's `ensures`. -/
theorem digit_tuple_holds (s : Int) (n : Nat) (e minimum maximum : Int) (mode : String) (strip : Bool)
    (x imin imax : Int)
    (hm : mode = "down" ∨ mode = "up" ∨ mode = "ceiling" ∨ mode = "floor" ∨ mode = "half_up" ∨
      mode = "half_down" ∨ mode = "half_even")
    (hs : s = 1 ∨ s = -1) (hp : e + maximum ≤ 6178) (h0 : 0 ≤ minimum) (ordered : minimum ≤ maximum)
    (hmin : 0 ≤ imin) (hmax : 0 ≤ imax) (hle : imax = 0 ∨ imin ≤ imax) :
    «digit_tuple_rounded:ensures/10» (.integer s) (.integer n) (.integer e) (.integer minimum)
      (.integer maximum) (.atom mode) (boolAtom strip) (.integer x) (.integer imin) (.integer imax) =
      .ok Term.true := by
  obtain ⟨c, whole, padded, digits, hround, hfd, split, bounds, value, long, hc0, short, last, integral⟩ :=
    fraction_digits_facts s n e minimum maximum mode strip hm hs hp h0 ordered
  obtain ⟨W, P, rfl, rfl, rfl⟩ : ∃ W P : List Int, whole = W.map .integer ∧ padded = P.map .integer ∧
      digits = W ++ P := by
    refine ⟨digits.take whole.length, digits.drop whole.length, ?_, ?_, (List.take_append_drop _ _).symm⟩
    · rw [List.map_take, ← split]; simp
    · rw [List.map_drop, ← split]; simp
  simp only [List.length_map, List.map_eq_nil_iff] at value long short integral last
  have hW : ∀ d ∈ W, 0 ≤ d ∧ d ≤ 9 := fun d m => bounds d (List.mem_append_left _ m)
  have hP : ∀ d ∈ P, 0 ≤ d ∧ d ≤ 9 := fun d m => bounds d (List.mem_append_right _ m)
  obtain ⟨E, es, ho, hes⟩ := output_eval W P s x
  generalize hz : (imin - W.length).toNat = z
  have hL : ∀ d ∈ List.replicate z 0 ++ W, 0 ≤ d ∧ d ≤ 9 := by
    intro d member
    rcases List.mem_append.mp member with member | member
    · simp [List.mem_replicate] at member; omega
    · exact hW d member
  by_cases zero : imax = 0
  · subst zero
    have hspec := spec_holds (List.replicate z 0 ++ W) P E s c es x minimum maximum imin 0 strip hL hP
      (by simp; omega) (Or.inl rfl) (by omega)
      (by simp only [↓reduceIte]; rw [List.append_assoc, spell_leading]; exact value)
      long hc0 h0 short last integral hes
    simp [«digit_tuple_rounded:ensures/10», new3_eval s n e hs (by omega), hfd, ho, pad_integer_eval,
      truncate_zero, hround, hz] at hspec ⊢
    exact hspec
  · have hpos : 0 < imax := by omega
    have hspell := kept_spell W hW z imax.toNat (by omega)
    rw [show (((z + W.length : Nat) : Int) - (imax.toNat : Int)).toNat =
        (((z + W.length : Nat) : Int) - imax).toNat by omega] at hspell
    generalize hK : (List.replicate z 0 ++ W).drop (((z + W.length : Nat) : Int) - imax).toNat = K at hspell
    have hKb : ∀ d ∈ K, 0 ≤ d ∧ d ≤ 9 := by
      rw [← hK]; exact fun d m => hL d (List.mem_of_mem_drop m)
    have hKlen : (K.length : Int) = min (((z + W.length : Nat) : Int)) imax := by
      rw [← hK, List.length_drop]; simp; omega
    have hPb := spell_bounds P hP
    have hval : spell (K ++ P) 0 * 10 ^ (maximum - P.length).toNat = c % 10 ^ (imax + maximum).toNat := by
      have hT : (0 : Int) < 10 ^ imax.toNat := Int.pow_pos (by decide)
      have hN : (0 : Int) < 10 ^ P.length := Int.pow_pos (by decide)
      have hR : (0 : Int) < 10 ^ (maximum - P.length).toNat := Int.pow_pos (by decide)
      have hsplit : (10 : Int) ^ (imax + maximum).toNat =
          (10 ^ imax.toNat * 10 ^ P.length) * 10 ^ (maximum - P.length).toNat := by
        rw [← Int.pow_add, ← Int.pow_add]; congr 1; omega
      rw [← value, hsplit, mod_scale _ _ _ (Int.mul_pos hT hN) hR, spell_concat, spell_concat, hspell,
        mod_shift _ _ _ _ hT hPb.1 hPb.2]
    have hspec := spec_holds K P E s c es x minimum maximum imin imax strip hKb hP
      (by rw [hKlen]; omega) (Or.inr (by rw [hKlen]; omega)) hmax (by simp only [zero, ↓reduceIte]; exact hval)
      long hc0 h0 short last integral hes
    have hmapped : (List.replicate z (Term.integer 48) ++ (W.map (· + 48)).map Term.integer).drop
        (((z + W.length : Nat) : Int) - imax).toNat = (K.map (· + 48)).map Term.integer := by
      rw [← hK, List.map_drop, List.map_drop]
      simp
    simp only [«digit_tuple_rounded:ensures/10», new3_eval s n e hs (by omega), hfd, ho, pad_integer_eval,
      truncate_eval _ _ _ _ _ imax zero, hround, bind, Except.bind]
    simp only [List.length_map, hz, List.length_append, List.length_replicate]
    rw [hmapped]
    exact hspec


end Elixir.Localize.Utils.DecimalLawsTest
