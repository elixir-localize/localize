module

public import DigitsLemmas

@[expose] public section

/-!
Lemmas for `integer_digit_count/1` and `decimal_digit_count/3` in the group
"digit tuple to integer" of `Localize.Utils.DigitsLawsTest`. `digits_counted`
extends `digits_spell` with the length of the digits `Integer.digits/3`
writes: a positive integer `m` gets `L` digits with `10^(L-1) <= m < 10^L`,
so `to_digits/1` on an integer other than zero names that many
(`to_digits_counted`). On a `Decimal`, `strip_without` shows that
`strip_trailing_zeros/2` leaves the coefficient `without_zeros/1` gives, so
`to_digits/1` counts its digits (`to_digits_decimal_counted`), and the
place it reports is the magnitude the law's `magnitude?/3` states, with
the exponent's sign deciding whether the coefficient or the bounds are
scaled (`magnitude_holds`).
-/

open Lynx
open Elixir.Localize.Utils.Digits

namespace Elixir.Localize.Utils.DigitsLawsTest

/-- `Integer.digits/3` puts the digits of `n` in front of `acc`, as many as `n` has. -/
theorem digits_counted (n : Nat) : ∀ (acc : List Int), ∃ front : List Int,
    Elixir.Integer.«digits/3» (.integer n) (.integer 10) (Term.list (acc.map .integer)) =
      .ok (Term.list ((front ++ acc).map .integer)) ∧
    spell front 0 = n ∧ (∀ d ∈ front, 0 ≤ d ∧ d ≤ 9) ∧ (n = 0 → front = []) ∧
    (0 < n → 10 ^ (front.length - 1) ≤ n) := by
  induction n using Nat.strongRecOn with
  | ind n ih =>
    intro acc
    by_cases zero : n = 0
    · subst zero
      refine ⟨[], ?_, rfl, by simp, fun _ => rfl, by omega⟩
      rw [Elixir.Integer.«digits/3».eq_def]; simp
    · obtain ⟨front, hf, hs, hb, hz, hl⟩ := ih (n / 10) (by omega) ((n % 10 : Nat) :: acc)
      refine ⟨front ++ [((n % 10 : Nat) : Int)], ?_, ?_, ?_, by omega, ?_⟩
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
      · intro _
        by_cases small : n / 10 = 0
        · rw [hz small]; simp; omega
        · have h := hl (by omega)
          have hpos : 0 < front.length := by
            rcases front with _ | _
            · simp [spell] at hs; omega
            · simp
          simp only [List.length_append, List.length_singleton, Nat.add_sub_cancel]
          rw [show front.length = front.length - 1 + 1 by omega, Nat.pow_succ]
          omega


/-- The digits `Integer.digits/1` gives a positive integer, as many as it has. -/
theorem integer_digits_counted (m : Nat) (h : m ≠ 0) : ∃ digits : List Int,
    «integer_digits/1» (.integer m) = .ok (Term.list (digits.map .integer)) ∧
    spell digits 0 = m ∧ 1 ≤ digits.length ∧ 10 ^ (digits.length - 1) ≤ m ∧ m < 10 ^ digits.length := by
  obtain ⟨front, hf, hs, hb, -, hl⟩ := digits_counted m []
  have hpos : 1 ≤ front.length := by
    rcases front with _ | _
    · simp [spell] at hs; omega
    · simp
  have hi := (spell_bounds front hb).2
  rw [hs] at hi
  refine ⟨front, ?_, hs, hpos, hl (by omega), by exact_mod_cast hi⟩
  simp only [List.append_nil, List.map_nil] at hf
  simp [«integer_digits/1», Elixir.Integer.«digits/1», Elixir.Integer.«digits/2», hf]
  split
  · rename_i heq; simp at heq; omega
  · rfl

/-- `to_digits/1` on an integer other than zero: its digits, as many as it has, and its sign. -/
theorem to_digits_counted (n : Int) (zero : n ≠ 0) : ∃ (digits : List Int) (sign : Int),
    «to_digits/1» (.integer n) =
      .ok (.tuple #[Term.list (digits.map .integer), .integer digits.length, .integer sign]) ∧
    1 ≤ digits.length ∧ 10 ^ (digits.length - 1) ≤ n.natAbs ∧ n.natAbs < 10 ^ digits.length := by
  by_cases positive : 0 ≤ n
  · obtain ⟨m, hm⟩ : ∃ m : Nat, n = m := ⟨n.toNat, by omega⟩
    obtain ⟨digits, hd, -, h1, lo, hi⟩ := integer_digits_counted m (by omega)
    have hn : n.natAbs = m := by omega
    rw [← hm] at hd
    refine ⟨digits, 1, ?_, h1, by rw [hn]; exact lo, by rw [hn]; exact hi⟩
    rw [«to_digits/1».eq_def]
    simp [integer_ne_float_zero _ zero, zero, Term.getMapKeys, hd, positive]
  · obtain ⟨m, hm⟩ : ∃ m : Nat, -n = m := ⟨(-n).toNat, by omega⟩
    obtain ⟨digits, hd, -, h1, lo, hi⟩ := integer_digits_counted m (by omega)
    have habs : Erlang.erlang.«abs/1» (.integer n) = .ok (.integer m) := by
      simp [Erlang.erlang.«abs/1»]; omega
    have hn : n.natAbs = m := by omega
    refine ⟨digits, -1, ?_, h1, by rw [hn]; exact lo, by rw [hn]; exact hi⟩
    rw [«to_digits/1».eq_def]
    simp [integer_ne_float_zero n zero, zero, Term.getMapKeys, positive, habs, hd]

theorem isLE_decide (a b : Int) : (compare a b).isLE = decide (a ≤ b) := by
  by_cases h : a < b
  · rw [Int.compare_eq_lt.mpr h]; simp; omega
  · by_cases h2 : a = b
    · subst h2; rw [Int.compare_eq_eq.mpr rfl]; simp
    · rw [Int.compare_eq_gt.mpr (by omega)]; simp; omega

/-- `counted?/2` holds of a positive number and its digit count. -/
theorem counted_eval (m d : Nat) (hm : 0 < m) (hd : 1 ≤ d) (lo : 10 ^ (d - 1) ≤ m) (hi : m < 10 ^ d) :
    «counted?/2» (.integer m) (.integer d) = .ok Term.true := by
  have h1 : «ten_to/1» (.integer ((d : Int) - 1)) = .ok (.integer ((10 : Int) ^ (d - 1))) := by
    rw [show (d : Int) - 1 = ((d - 1 : Nat) : Int) by omega, ten_to_power]
  have h2 := ten_to_power d
  have lo' : ((10 : Int) ^ (d - 1)) ≤ m := by exact_mod_cast lo
  have hi' : (m : Int) < 10 ^ d := by exact_mod_cast hi
  have hne : (m : Int) ≠ 0 := by omega
  generalize hM : (m : Int) = M at lo' hi' hne
  unfold «counted?/2»
  split
  · rename_i heq; simp at heq; omega
  · have hle : (compare ((10 : Int) ^ (d - 1)) M).isLE = true := by rw [isLE_decide]; simpa using lo'
    have hlt : compare M ((10 : Int) ^ d) = Ordering.lt := Int.compare_eq_lt.mpr hi'
    have hd' : (1 : Int) ≤ d := by omega
    simp [h1, h2, Erlang.erlang.«>=/2», Erlang.erlang.«=</2», Erlang.erlang.«</2», isGE_decide, hle, hlt, hd',
      Lynx.Except.andAlso, Term.true]


set_option linter.unusedSimpArgs false in
/-- `number_of_digits/1` on a digit tuple is the length of its digits. -/
theorem count_tuple (digits : List Term) (place sign : Int) :
    «number_of_digits/1» (.tuple #[Term.list digits, .integer place, .integer sign]) =
      .ok (.integer digits.length) := by
  rw [«number_of_digits/1».eq_def]
  cases digits <;> simp [Term.list, Except.tryWith, Term.getMapKeys, Erlang.erlang.«is_number/1», Erlang.erlang.«is_list/1», Erlang.erlang.«is_integer/1»,
    Erlang.erlang.«length/1», Lynx.Except.guard, Lynx.Except.andAlso, Term.true, Term.false]

set_option linter.unusedSimpArgs false in
/-- `number_of_integer_digits/1` on a digit tuple is its place, or none at or before the point. -/
theorem integer_count_tuple (digits : List Term) (place sign : Int) :
    «number_of_integer_digits/1» (.tuple #[Term.list digits, .integer place, .integer sign]) =
      .ok (.integer (if place ≤ 0 then 0 else place)) := by
  rw [«number_of_integer_digits/1».eq_def]
  by_cases h : place ≤ 0
  · cases digits <;> simp [Term.list, Except.tryWith, Term.getMapKeys, Erlang.erlang.«is_number/1», Erlang.erlang.«is_list/1», Erlang.erlang.«is_integer/1»,
      Erlang.erlang.«=</2», isLE_decide, h, Lynx.Except.guard, Lynx.Except.andAlso, Term.true, Term.false]
  · cases digits <;> simp [Term.list, Except.tryWith, Term.getMapKeys, Erlang.erlang.«is_number/1», Erlang.erlang.«is_list/1», Erlang.erlang.«is_integer/1»,
      Erlang.erlang.«=</2», isLE_decide, h, Lynx.Except.guard, Lynx.Except.andAlso, Term.true, Term.false]


/-- Both counts of an integer read its `to_digits/1` tuple. -/
theorem integer_counts (n : Int) (r : Term) (h : «to_digits/1» (.integer n) = .ok r) :
    «number_of_digits/1» (.integer n) = «number_of_digits/1» r ∧
    «number_of_integer_digits/1» (.integer n) = «number_of_integer_digits/1» r := by
  constructor
  · rw [«number_of_digits/1».eq_def]; simp [Term.getMapKeys, Erlang.erlang.«is_number/1», h]
  · rw [«number_of_integer_digits/1».eq_def]; simp [Term.getMapKeys, Erlang.erlang.«is_number/1», h]

theorem to_digits_zero :
    «to_digits/1» (.integer 0) = .ok (.tuple #[Term.list [.integer 0], .integer 1, .integer 1]) := by
  rw [«to_digits/1».eq_def]; simp [Erlang.erlang.«==/2»]

/-- The law's `ensures` for an integer. -/
theorem integer_count_holds (n : Int) : «integer_digit_count:ensures/1» (.integer n) = .ok Term.true := by
  by_cases zero : n = 0
  · subst zero
    obtain ⟨hd, hi⟩ := integer_counts 0 _ to_digits_zero
    have c1 := count_tuple [.integer 0] 1 1
    have c2 := integer_count_tuple [.integer 0] 1 1
    simp only [List.length_singleton] at c1 c2
    rw [c1] at hd
    rw [c2] at hi
    simp [«integer_digit_count:ensures/1», Erlang.erlang.«abs/1», hd, hi,
      «counted?/2», Erlang.erlang.«==/2», Lynx.Except.andAlso, Term.true]
  · obtain ⟨digits, sign, ht, h1, lo, hi⟩ := to_digits_counted n zero
    obtain ⟨hd, hn⟩ := integer_counts n _ ht
    have habs : Erlang.erlang.«abs/1» (.integer n) = .ok (.integer (n.natAbs : Int)) := by
      simp [Erlang.erlang.«abs/1»]
    have hc := counted_eval n.natAbs digits.length (by omega) h1 lo hi
    have hp : ¬ ((digits.length : Int) ≤ 0) := by omega
    have hne : digits ≠ [] := by intro h; simp [h] at h1
    simp [«integer_digit_count:ensures/1», habs, hd, hn, count_tuple, integer_count_tuple, hc, hne,
      Erlang.erlang.«==/2», Lynx.Except.andAlso, Term.true]


/-- `strip_trailing_zeros/2` and the law's `without_zeros/1` remove the same zeros. -/
theorem strip_without (coef : Nat) (positive : 0 < coef) : ∀ (exp : Int), ∃ (stripped zeros : Nat),
    Elixir.Localize.Utils.Decimal.«strip_trailing_zeros/2» (.integer coef) (.integer exp) =
      .ok (.tuple #[.integer stripped, .integer (exp + zeros)]) ∧
    «without_zeros/1» (.integer coef) = .ok (.integer stripped) ∧
    coef = stripped * 10 ^ zeros ∧ 0 < stripped := by
  induction coef using Nat.strongRecOn with
  | ind coef ih =>
    intro exp
    have hgt : compare (coef : Int) 0 = Ordering.gt := Int.compare_eq_gt.mpr (by omega)
    by_cases divisible : coef % 10 = 0
    · obtain ⟨stripped, zeros, hs, hw, hc, hp⟩ := ih (coef / 10) (by omega) (by omega) (exp + 1)
      have hmod : ((coef : Int)).tmod 10 = 0 := by
        rw [Int.tmod_eq_emod_of_nonneg (by omega)]; omega
      have hdiv : (coef : Int) / 10 = ((coef / 10 : Nat) : Int) := by omega
      have hdiv' : ((coef : Int)).tdiv 10 = ((coef / 10 : Nat) : Int) := by
        rw [Int.tdiv_eq_ediv_of_nonneg (by omega)]; omega
      refine ⟨stripped, zeros + 1, ?_, ?_, ?_, hp⟩
      · rw [Elixir.Localize.Utils.Decimal.«strip_trailing_zeros/2».eq_def]
        have hexp : exp + ((zeros : Int) + 1) = exp + 1 + zeros := by omega
        simp [hmod, Erlang.erlang.«rem/2»]
        rw [hdiv, hexp]
        exact hs
      · rw [«without_zeros/1».eq_def]
        simp [hmod, hgt, Erlang.erlang.«rem/2», Erlang.erlang.«div/2», Erlang.erlang.«>/2», Erlang.erlang.«==/2»,
          Lynx.Except.andAlso, Term.true, hdiv']
        rw [hdiv]; exact hw
      · rw [Nat.pow_succ]; have := Nat.div_add_mod coef 10; rw [divisible] at this
        rw [← Nat.mul_assoc, ← hc]; omega
    · have hmod : ((coef : Int)).tmod 10 ≠ 0 := by
        rw [Int.tmod_eq_emod_of_nonneg (by omega)]; omega
      refine ⟨coef, 0, ?_, ?_, by simp, positive⟩
      · rw [Elixir.Localize.Utils.Decimal.«strip_trailing_zeros/2».eq_def]
        simp [hmod, Erlang.erlang.«rem/2»]
      · rw [«without_zeros/1».eq_def]
        simp [hmod, hgt, Erlang.erlang.«rem/2», Erlang.erlang.«>/2», Erlang.erlang.«==/2»,
          Lynx.Except.andAlso, Term.true]


/-- `to_digits/1` on a positive integer: its digits, as many as it has, and sign 1. -/
theorem to_digits_positive_counted (m : Nat) (positive : 0 < m) : ∃ digits : List Int,
    «to_digits/1» (.integer m) =
      .ok (.tuple #[Term.list (digits.map .integer), .integer digits.length, .integer 1]) ∧
    1 ≤ digits.length ∧ 10 ^ (digits.length - 1) ≤ m ∧ m < 10 ^ digits.length := by
  obtain ⟨digits, hd, -, h1, lo, hi⟩ := integer_digits_counted m (by omega)
  refine ⟨digits, ?_, h1, lo, hi⟩
  have hm : (m : Int) ≠ 0 := by omega
  have hnn : (0 : Int) ≤ m := by omega
  generalize hn : (m : Int) = n at hm hnn hd
  rw [«to_digits/1».eq_def]
  simp [integer_ne_float_zero n hm, hm, Term.getMapKeys, hd, hnn]

/-- `reduce/1` strips the zeros `without_zeros/1` strips. -/
theorem reduce_without (sign : Int) (coef : Nat) (exp : Int) (positive : 0 < coef) :
    ∃ (stripped zeros : Nat), Elixir.Localize.Utils.Decimal.«reduce/1» (decimalMap sign coef exp) =
      .ok (decimalMap sign stripped (exp + zeros)) ∧ «without_zeros/1» (.integer coef) = .ok (.integer stripped) ∧
      coef = stripped * 10 ^ zeros ∧ 0 < stripped := by
  obtain ⟨stripped, zeros, hs, hw, hc, hp⟩ := strip_without coef positive exp
  refine ⟨stripped, zeros, ?_, hw, hc, hp⟩
  have hne : (coef : Int) ≠ 0 := by omega
  rw [Elixir.Localize.Utils.Decimal.«reduce/1».eq_def]
  simp [decimalMap, Term.getMapKeys, hs]
  split
  · rename_i heq; simp at heq; omega
  · simp [Erlang.maps.«update/3», Term.mapLookup, Term.mapPut]
    done

/-- `to_digits/1` on a positive `Decimal`: the digits of its coefficient without zeros, as many as that has. -/
theorem to_digits_decimal_counted (sign : Int) (coef : Nat) (exp : Int) (positive : 0 < coef) :
    ∃ (digits : List Int) (stripped zeros : Nat),
      «to_digits/1» (decimalMap sign coef exp) =
        .ok (.tuple #[Term.list (digits.map .integer), .integer (digits.length + (exp + zeros)), .integer sign]) ∧
      «without_zeros/1» (.integer coef) = .ok (.integer stripped) ∧
      coef = stripped * 10 ^ zeros ∧ 1 ≤ digits.length ∧
      10 ^ (digits.length - 1) ≤ stripped ∧ stripped < 10 ^ digits.length := by
  obtain ⟨stripped, zeros, hr, hw, hc, hp⟩ := reduce_without sign coef exp positive
  obtain ⟨digits, hd, h1, lo, hi⟩ := to_digits_positive_counted stripped hp
  refine ⟨digits, stripped, zeros, ?_, hw, hc, h1, lo, hi⟩
  rw [«to_digits/1».eq_def]
  simp only [decimalMap] at hr ⊢
  simp [map_ne_float, Term.getMapKeys, hr, hd]
  done


/-- `scaled?/3` with no integer digits: the value is below one. -/
theorem scaled_zero (v : Int) (down : Nat) (h : v < 10 ^ down) :
    «scaled?/3» (.integer v) (.integer down) (.integer 0) = .ok Term.true := by
  have hlt : compare v ((10 : Int) ^ down) = Ordering.lt := Int.compare_eq_lt.mpr h
  simp [«scaled?/3», ten_to_power, Erlang.erlang.«</2», hlt, Term.true]

/-- `scaled?/3` with `count` integer digits. -/
theorem scaled_pos (v : Int) (down count : Nat) (hc : 1 ≤ count)
    (lo : 10 ^ (count - 1 + down) ≤ v) (hi : v < 10 ^ (count + down)) :
    «scaled?/3» (.integer v) (.integer down) (.integer count) = .ok Term.true := by
  have h1 : «ten_to/1» (.integer ((count : Int) - 1 + down)) = .ok (.integer ((10 : Int) ^ (count - 1 + down))) := by
    rw [show (count : Int) - 1 + down = ((count - 1 + down : Nat) : Int) by omega, ten_to_power]
  have h2 : «ten_to/1» (.integer ((count : Int) + down)) = .ok (.integer ((10 : Int) ^ (count + down))) := by
    rw [show (count : Int) + down = ((count + down : Nat) : Int) by omega, ten_to_power]
  have hle : (compare ((10 : Int) ^ (count - 1 + down)) v).isLE = true := by rw [isLE_decide]; simpa using lo
  have hlt : compare v ((10 : Int) ^ (count + down)) = Ordering.lt := Int.compare_eq_lt.mpr hi
  have hc' : (1 : Int) ≤ count := by omega
  have hz : (count : Int) ≠ 0 := by omega
  unfold «scaled?/3»
  split
  · rename_i heq; simp at heq; omega
  · simp [h1, h2, Erlang.erlang.«>=/2», Erlang.erlang.«=</2», Erlang.erlang.«</2», isGE_decide, hle, hlt, hc',
      Lynx.Except.andAlso, Term.true]


/-- `magnitude?/3` of a non-zero coefficient at a non-negative exponent scales it up. -/
theorem magnitude_up (c : Int) (hc : c ≠ 0) (e : Nat) (count : Term) :
    «magnitude?/3» (.integer c) (.integer e) count = «scaled?/3» (.integer (c * 10 ^ e)) (.integer 0) count := by
  unfold «magnitude?/3»
  split
  · rename_i heq; simp at heq; omega
  · simp [Erlang.erlang.«>=/2», isGE_decide, ten_to_power, Term.true]

/-- `magnitude?/3` of a non-zero coefficient at a negative exponent scales the bounds instead. -/
theorem magnitude_down (c : Int) (hc : c ≠ 0) (exp : Int) (negative : exp < 0) (count : Term) :
    «magnitude?/3» (.integer c) (.integer exp) count = «scaled?/3» (.integer c) (.integer (-exp)) count := by
  have hng : ¬ (0 ≤ exp) := by omega
  unfold «magnitude?/3»
  split
  · rename_i heq; simp at heq; omega
  · simp [Erlang.erlang.«>=/2», isGE_decide, hng, Erlang.erlang.«-/1», Term.false]

theorem pow_lo (S L k : Nat) (lo : 10 ^ (L - 1) ≤ S) : 10 ^ (L - 1 + k) ≤ S * 10 ^ k := by
  rw [Nat.pow_add]; exact Nat.mul_le_mul_right _ lo

theorem pow_hi (S L k : Nat) (hi : S < 10 ^ L) : S * 10 ^ k < 10 ^ (L + k) := by
  rw [Nat.pow_add]; exact Nat.mul_lt_mul_of_pos_right hi (Nat.pow_pos (by decide))


/-- `magnitude?/3` holds of a positive coefficient and the place its stripped digits end at. -/
theorem magnitude_holds (S z L : Nat) (exp : Int) (h1 : 1 ≤ L) (lo : 10 ^ (L - 1) ≤ S) (hi : S < 10 ^ L)
    (positive : 0 < S) :
    «magnitude?/3» (.integer ((S * 10 ^ z : Nat) : Int)) (.integer exp)
      (.integer (if (L : Int) + (exp + z) ≤ 0 then 0 else (L : Int) + (exp + z))) = .ok Term.true := by
  have hc : ((S * 10 ^ z : Nat) : Int) ≠ 0 := by
    have : 0 < S * 10 ^ z := Nat.mul_pos positive (Nat.pow_pos (by decide))
    omega
  by_cases up : 0 ≤ exp
  · obtain ⟨e, rfl⟩ : ∃ e : Nat, exp = e := ⟨exp.toNat, by omega⟩
    rw [magnitude_up _ hc]
    have hp : ¬ ((L : Int) + (e + z) ≤ 0) := by omega
    simp only [hp, ↓reduceIte]
    rw [show (L : Int) + (e + z) = ((L + (e + z) : Nat) : Int) by omega]
    apply scaled_pos _ 0 _ (by omega)
    · have h := pow_lo S L (z + e) lo
      rw [show L + (e + z) - 1 + 0 = L - 1 + (z + e) by omega]
      have : ((S * 10 ^ z : Nat) : Int) * 10 ^ e = ((S * 10 ^ (z + e) : Nat) : Int) := by
        rw [Nat.pow_add]; push_cast; rw [Int.mul_assoc]
      rw [this]; exact_mod_cast h
    · have h := pow_hi S L (z + e) hi
      rw [show L + (e + z) + 0 = L + (z + e) by omega]
      have : ((S * 10 ^ z : Nat) : Int) * 10 ^ e = ((S * 10 ^ (z + e) : Nat) : Int) := by
        rw [Nat.pow_add]; push_cast; rw [Int.mul_assoc]
      rw [this]; exact_mod_cast h
  · obtain ⟨d, hd⟩ : ∃ d : Nat, -exp = d := ⟨(-exp).toNat, by omega⟩
    rw [magnitude_down _ hc exp (by omega), hd]
    by_cases below : (L : Int) + (exp + z) ≤ 0
    · simp only [below, ↓reduceIte]
      apply scaled_zero
      have h := pow_hi S L z hi
      have hle : 10 ^ (L + z) ≤ 10 ^ d := Nat.pow_le_pow_right (by decide) (by omega)
      exact_mod_cast (Nat.lt_of_lt_of_le h hle)
    · simp only [below, ↓reduceIte]
      rw [show (L : Int) + (exp + z) = ((L + z - d : Nat) : Int) by omega]
      apply scaled_pos _ d _ (by omega)
      · rw [show L + z - d - 1 + d = L - 1 + z by omega]
        exact_mod_cast pow_lo S L z lo
      · rw [show L + z - d + d = L + z by omega]
        exact_mod_cast pow_hi S L z hi


/-- Both counts of a `Decimal` read its `to_digits/1` tuple. -/
theorem decimal_counts (sign coef exp : Int) (r : Term) (h : «to_digits/1» (decimalMap sign coef exp) = .ok r) :
    «number_of_digits/1» (decimalMap sign coef exp) = «number_of_digits/1» r ∧
    «number_of_integer_digits/1» (decimalMap sign coef exp) = «number_of_integer_digits/1» r := by
  simp only [decimalMap] at h ⊢
  constructor
  · rw [«number_of_digits/1».eq_def]; simp [Term.getMapKeys, h]
  · rw [«number_of_integer_digits/1».eq_def]; simp [Term.getMapKeys, h]

/-- The law's `ensures` for a `Decimal`. -/
theorem decimal_count_holds (sign : Int) (hs : sign = 1 ∨ sign = -1) (coef : Nat) (exp : Int) :
    «decimal_digit_count:ensures/3» (.integer sign) (.integer coef) (.integer exp) = .ok Term.true := by
  by_cases zero : coef = 0
  · subst zero
    obtain ⟨hd, hi⟩ := decimal_counts sign 0 exp _ (to_digits_decimal_zero sign exp)
    have c1 := count_tuple [.integer 0] 1 sign
    have c2 := integer_count_tuple [.integer 0] 1 sign
    simp only [List.length_singleton] at c1 c2
    rw [c1] at hd
    rw [c2] at hi
    have hw : «without_zeros/1» (.integer 0) = .ok (.integer 0) := by
      rw [«without_zeros/1».eq_def]
      simp [Erlang.erlang.«>/2», Lynx.Except.andAlso, Term.false]
    have hnew := decimal_new_integer sign hs 0 exp
    simp only [Int.natCast_zero] at hnew
    simp at hd hi
    simp [«decimal_digit_count:ensures/3», hnew, hd, hi, hw, «counted?/2»,
      «magnitude?/3», Erlang.erlang.«==/2», Lynx.Except.andAlso, Term.true]
  · obtain ⟨digits, S, z, ht, hw, hc, h1, lo, hi⟩ := to_digits_decimal_counted sign coef exp (by omega)
    obtain ⟨hd, hn⟩ := decimal_counts sign coef exp _ ht
    have hpos : 0 < S := by
      rcases Nat.eq_zero_or_pos S with h | h
      · subst h; simp at hc; omega
      · exact h
    have hcount := counted_eval S digits.length hpos h1 lo hi
    have hmag := magnitude_holds S z digits.length exp h1 lo hi hpos
    rw [← hc] at hmag
    simp [«decimal_digit_count:ensures/3», decimal_new_integer sign hs coef exp, hd, hn, hw, count_tuple,
      integer_count_tuple, hcount, Lynx.Except.andAlso, Term.true]
    exact hmag

end Elixir.Localize.Utils.DigitsLawsTest
