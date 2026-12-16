module

public import Elixir.Localize.Utils.DigitsLawsTest

@[expose] public section

/-!
Lemmas for `output_tuple_reads_back/4` in the group "output tuple" of
`Localize.Utils.DigitsLawsTest`. `characters/1` and the law's
`uncharacters/1` add and subtract `?0` digit by digit, so the integer and
fraction read back (`uncharacters_characters`). `integer_digits_canonical`
reads `Integer.digits/1` on the exponent's magnitude as digits that spell
it with no leading zero. `spell`, `digits_counted` and `integers_of` repeat
those in `coef_exponent_lemmas` and `grouping_lemmas`, which belong to
another test module's group or to another group of this one.
-/

open Lynx

namespace Elixir.Localize.Utils.DigitsLawsTest

/-- The number digits spell, read after `value`. -/
def spell : List Int → Int → Int
  | [], value => value
  | digit :: digits, value => spell digits (value * 10 + digit)

theorem spell_shift (digits : List Int) (value : Int) :
    spell digits value = value * 10 ^ digits.length + spell digits 0 := by
  induction digits generalizing value with
  | nil => simp [spell]
  | cons digit digits ih =>
    simp only [spell, List.length_cons]
    rw [ih (value * 10 + digit), ih (0 * 10 + digit)]
    simp [Int.pow_succ', Int.add_mul, Int.mul_assoc]
    omega

theorem spell_append (front back : List Int) (value : Int) :
    spell (front ++ back) value = spell back (spell front value) := by
  induction front generalizing value with
  | nil => rfl
  | cons digit digits ih => exact ih _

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

/-- A term `integers?/1` accepts is a list of integers. -/
theorem integers_of : ∀ (term : Term), «integers?/1» term = .ok Term.true →
    ∃ values : List Int, term = Term.list (values.map .integer)
  | .nil, _ => ⟨[], rfl⟩
  | .cons head tail, h => by
    simp only [«integers?/1», Term.true, Lynx.Except.andAlso_eq_true] at h
    obtain ⟨hi, rest⟩ := h
    obtain ⟨n, rfl⟩ : ∃ n, head = .integer n := by
      cases head <;> simp [Erlang.erlang.«is_integer/1», Term.false] at hi ⊢
    obtain ⟨values, rfl⟩ := integers_of tail (by simpa [Term.true] using rest)
    exact ⟨n :: values, rfl⟩
  | .integer _, h | .float _, h | .atom _, h | .reference _, h | .function _ _ _ _ _, h
  | .pid _, h | .tuple _, h | .map _, h | .bitstring _ _ _, h => by simp [«integers?/1»] at h

/-- `characters/1` adds `?0` to every digit. -/
theorem characters_eval : ∀ l : List Int,
    Elixir.Localize.Utils.Digits.«characters/1» (Term.list (l.map .integer)) =
      .ok (Term.list ((l.map (· + 48)).map .integer))
  | [] => by rw [Elixir.Localize.Utils.Digits.«characters/1».eq_def]; rfl
  | d :: l => by
    rw [Elixir.Localize.Utils.Digits.«characters/1».eq_def]
    simp [characters_eval l]

/-- `uncharacters/1` subtracts `?0` from every character. -/
theorem uncharacters_eval : ∀ l : List Int,
    «uncharacters/1» (Term.list (l.map .integer)) = .ok (Term.list ((l.map (· - 48)).map .integer))
  | [] => by rw [«uncharacters/1».eq_def]; rfl
  | d :: l => by
    rw [«uncharacters/1».eq_def]
    simp [uncharacters_eval l]

/-- Adding then subtracting `?0` gives each digit back. -/
theorem round_trip (l : List Int) : (l.map (· + 48)).map (· - 48) = l := by
  induction l with
  | nil => rfl
  | cons d l ih => simp at ih ⊢; exact ih

/-- `uncharacters/1` reads back what `characters/1` writes. -/
theorem uncharacters_characters (l : List Int) :
    «uncharacters/1» (Term.list (List.map (Term.integer ∘ fun x => x + 48) l)) = .ok (Term.list (l.map .integer)) := by
  have h := uncharacters_eval (l.map (· + 48))
  rw [round_trip] at h
  simpa using h

/-- `undigits/2` is `spell`. -/
theorem undigits_eval : ∀ (l : List Int) (v : Int),
    «undigits/2» (Term.list (l.map .integer)) (.integer v) = .ok (.integer (spell l v))
  | [], v => by rw [«undigits/2».eq_def]; rfl
  | d :: l, v => by
    rw [«undigits/2».eq_def]
    simp [undigits_eval l, spell]

/-- `digits?/1` accepts a list of digits. -/
theorem digits_eval : ∀ (l : List Int), (∀ d ∈ l, 0 ≤ d ∧ d ≤ 9) →
    «digits?/1» (Term.list (l.map .integer)) = .ok Term.true
  | [], _ => by rw [«digits?/1».eq_def]; rfl
  | d :: l, h => by
    have hd := h d (by simp)
    have hge : (compare d 0).isGE = true := by
      rcases Int.lt_or_le d 0 with lt | le
      · omega
      · rcases Int.lt_or_eq_of_le le with lt | eq
        · rw [Int.compare_eq_gt.mpr lt]; rfl
        · rw [Int.compare_eq_eq.mpr eq.symm]; rfl
    have hle : (compare d 9).isLE = true := by
      rcases Int.lt_or_eq_of_le hd.2 with lt | eq
      · rw [Int.compare_eq_lt.mpr lt]; rfl
      · rw [Int.compare_eq_eq.mpr eq]; rfl
    rw [«digits?/1».eq_def]
    simp [digits_eval l (fun x m => h x (by simp [m])), Erlang.erlang.«is_integer/1», Erlang.erlang.«>=/2»,
      Erlang.erlang.«=</2», hge, hle, Lynx.Except.andAlso, Term.true]

/-- `Integer.digits/1` writes a natural number as digits that spell it, with no leading zero. -/
theorem integer_digits_canonical (n : Nat) : ∃ D : List Int,
    Elixir.Integer.«digits/1» (.integer n) = .ok (Term.list (D.map .integer)) ∧
    spell D 0 = n ∧ (∀ d ∈ D, 0 ≤ d ∧ d ≤ 9) ∧
    «no_leading_zero?/1» (Term.list (D.map .integer)) = .ok Term.true := by
  by_cases zero : n = 0
  · subst zero
    refine ⟨[0], ?_, rfl, by simp, ?_⟩
    · simp [Elixir.Integer.«digits/1», Elixir.Integer.«digits/2»]
    · simp [«no_leading_zero?/1», Term.true]
  · obtain ⟨front, hf, hs, hb, -, hl⟩ := digits_counted n []
    refine ⟨front, ?_, hs, hb, ?_⟩
    · simp only [List.append_nil, List.map_nil] at hf
      simp [Elixir.Integer.«digits/1», Elixir.Integer.«digits/2», hf]
      split
      · rename_i heq; simp at heq; omega
      · rfl
    · rcases front with _ | ⟨d, rest⟩
      · simp [spell] at hs; omega
      · have hlo := hl (by omega)
        have hd : d ≠ 0 := by
          intro h0
          subst h0
          have hi := (spell_bounds rest (fun x m => hb x (by simp [m]))).2
          simp [spell] at hs
          rw [hs] at hi
          simp at hlo
          have hc := Int.ofNat_le.mpr hlo
          push_cast at hc
          omega
        rcases rest with _ | ⟨e, more⟩ <;> simp [«no_leading_zero?/1», Erlang.erlang.«/=/2», hd, Term.true]

/-- The law's `ensures`. -/
theorem output_tuple_holds (I F : List Int) (sign : Term) (e : Int) :
    «output_tuple_reads_back:ensures/4» (Term.list (I.map .integer)) (Term.list (F.map .integer)) sign (.integer e) =
      .ok Term.true := by
  obtain ⟨D, hd, hs, hb, hz⟩ := integer_digits_canonical e.natAbs
  have hdig := digits_eval D hb
  have hu := undigits_eval D 0
  rw [hs] at hu
  have habs : Erlang.erlang.«abs/1» (.integer e) = .ok (.integer (e.natAbs : Int)) := by
    simp [Erlang.erlang.«abs/1»]
  rcases Int.lt_or_le e 0 with neg | nonneg
  · have hlt : compare e 0 = .lt := Int.compare_eq_lt.mpr neg
    have hv : -(e.natAbs : Int) = e := by omega
    simp [«output_tuple_reads_back:ensures/4», Elixir.Localize.Utils.Digits.«output_tuple/1», habs, hd,
      characters_eval, «read_back?/5», uncharacters_characters, «exponent_sign/1», hu, hdig, hz,
      Erlang.erlang.«>=/2», hlt, Erlang.erlang.«==/2», Lynx.Except.andAlso, Term.true, hv]
  · have hge : (compare e 0).isGE = true := by
      rcases Int.lt_or_eq_of_le nonneg with lt | eq
      · rw [Int.compare_eq_gt.mpr lt]; rfl
      · rw [Int.compare_eq_eq.mpr eq.symm]; rfl
    have hv : (e.natAbs : Int) = e := by omega
    rw [hv] at hd hu habs
    simp [«output_tuple_reads_back:ensures/4», Elixir.Localize.Utils.Digits.«output_tuple/1», habs, hd,
      characters_eval, «read_back?/5», uncharacters_characters, «exponent_sign/1», hu, hdig, hz,
      Erlang.erlang.«>=/2», hge, Erlang.erlang.«==/2», Lynx.Except.andAlso, Term.true]

end Elixir.Localize.Utils.DigitsLawsTest
