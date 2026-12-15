module

public import Elixir.Localize.Utils.DigitsLawsTest

@[expose] public section

/-!
Lemmas for the group "digit list zeros" of `Localize.Utils.DigitsLawsTest`.
`dropZ` and `countLead` model `remove_trailing_zeros/1` and
`count_leading_zeros/2` on a list of integers, so the laws' checks
evaluate on them by induction on the list. An integer is a power of ten
times an integer that does not end in a zero (`decompose`), and
`strip_trailing_zeros/1` and `count_trailing_zeros/2` find those two by
induction on the power.
-/

open Lynx
open Elixir.Localize.Utils.Digits

namespace Elixir.Localize.Utils.DigitsLawsTest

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

/-- A zero in a digit list or a charlist: 0 or `?0`. -/
def isZero (d : Int) : Prop := d = 0 ∨ d = 48

instance (d : Int) : Decidable (isZero d) := by unfold isZero; infer_instance

/-- A list with its trailing zeros dropped, as `remove_trailing_zeros/1` builds it. -/
def dropZ : List Int → List Int
  | [] => []
  | d :: ds => if dropZ ds = [] ∧ isZero d then [] else d :: dropZ ds

theorem remove_list (l : List Int) :
    «remove_trailing_zeros/1» (Term.list (l.map .integer)) = .ok (Term.list ((dropZ l).map .integer)) := by
  induction l with
  | nil =>
    rw [«remove_trailing_zeros/1».eq_def]
    simp [Term.list, Term.getMapKeys, dropZ]
  | cons d ds ih =>
    rw [«remove_trailing_zeros/1».eq_def]
    simp only [List.map_cons, Term.list] at ih ⊢
    simp [Term.getMapKeys, ih, dropZ]
    cases h : dropZ ds with
    | nil =>
      by_cases z0 : d = 0
      · simp [«prepend_digit/2», Lynx.Except.orElse, Erlang.erlang.«==/2», z0, isZero, Term.list]
      · by_cases z48 : d = 48
        · simp [«prepend_digit/2», Lynx.Except.orElse, Erlang.erlang.«==/2», z48, isZero,
            Term.list]
        · simp [«prepend_digit/2», Lynx.Except.orElse, Erlang.erlang.«==/2», z0, z48, isZero,
            Term.list]
    | cons k ks =>
      simp [«prepend_digit/2», Term.list]


/-- The list is empty or its last element is not a zero. -/
def endsNZ : List Int → Prop
  | [] => True
  | [d] => ¬ isZero d
  | _ :: ds => endsNZ ds

theorem dropZ_split (l : List Int) : ∃ s, l = dropZ l ++ s ∧ ∀ x ∈ s, isZero x := by
  induction l with
  | nil => exact ⟨[], rfl, by simp⟩
  | cons d ds ih =>
    obtain ⟨s, hl, hs⟩ := ih
    by_cases c : dropZ ds = [] ∧ isZero d
    · refine ⟨d :: ds, by simp [dropZ, c], ?_⟩
      rw [c.1] at hl; simp at hl; subst hl
      intro x hx; simp at hx; rcases hx with rfl | hx
      · exact c.2
      · exact hs x hx
    · exact ⟨s, by simp [dropZ, c]; exact hl, hs⟩

theorem dropZ_ends (l : List Int) : endsNZ (dropZ l) := by
  induction l with
  | nil => simp [dropZ, endsNZ]
  | cons d ds ih =>
    by_cases c : dropZ ds = [] ∧ isZero d
    · simp [dropZ, c, endsNZ]
    · simp only [dropZ, c, ite_false]
      cases h : dropZ ds with
      | nil => simp [h] at c; simp [endsNZ, c]
      | cons k ks => rw [h] at ih; simpa [endsNZ] using ih

theorem zero_eval (d : Int) :
    «zero?/1» (.integer d) = .ok (if isZero d then .atom "true" else .atom "false") := by
  by_cases z0 : d = 0
  · simp [«zero?/1», Lynx.Except.orElse, Erlang.erlang.«==/2», z0, isZero]
  · by_cases z48 : d = 48
    · simp [«zero?/1», Lynx.Except.orElse, Erlang.erlang.«==/2», z48, isZero]
    · simp [«zero?/1», Lynx.Except.orElse, Erlang.erlang.«==/2», z0, z48, isZero]

theorem zeros_eval (s : List Int) (hs : ∀ x ∈ s, isZero x) :
    «zeros?/1» (Term.list (s.map .integer)) = .ok (.atom "true") := by
  induction s with
  | nil => simp [«zeros?/1», Term.list]
  | cons d ds ih =>
    simp only [List.map_cons, Term.list] at ih ⊢
    have hd : isZero d := hs d (by simp)
    simp [«zeros?/1», zero_eval, hd, ih (fun x hx => hs x (by simp [hx])), Lynx.Except.andAlso]

theorem split_eval (k s : List Int) (hs : ∀ x ∈ s, isZero x) :
    «trailing_split?/2» (Term.list ((k ++ s).map .integer)) (Term.list (k.map .integer)) = .ok (.atom "true") := by
  induction k with
  | nil => simp [«trailing_split?/2», Term.list, zeros_eval s hs]
  | cons d ds ih =>
    simp only [List.cons_append, List.map_cons, Term.list] at ih ⊢
    rw [«trailing_split?/2».eq_def]
    simp only [ih]
    simp [Lynx.Except.andAlso, Erlang.erlang.«==/2»]

theorem ends_eval (k : List Int) (h : endsNZ k) :
    «ends_in_non_zero?/1» (Term.list (k.map .integer)) = .ok (.atom "true") := by
  induction k with
  | nil => simp [«ends_in_non_zero?/1», Term.list]
  | cons d ds ih =>
    cases ds with
    | nil =>
      simp [endsNZ] at h
      simp [«ends_in_non_zero?/1», Term.list, zero_eval, h, Erlang.erlang.«not/1»]
    | cons e es =>
      simp only [List.map_cons, Term.list] at ih ⊢
      simp [«ends_in_non_zero?/1», ih (by simpa [endsNZ] using h)]

theorem length_eval (l : List Int) :
    Erlang.erlang.«length/1» (Term.list (l.map .integer)) = .ok (.integer l.length) := by
  simp

theorem length_cons (d : Int) (ds : List Int) :
    Erlang.erlang.«length/1» (.cons (.integer d) (Term.list (ds.map .integer))) = .ok (.integer (ds.length + 1)) := by
  have := length_eval (d :: ds)
  simpa [Term.list] using this

theorem length_nil : Erlang.erlang.«length/1» Term.nil = .ok (.integer 0) := by
  simpa [Term.list] using length_eval []

theorem trailing_count_list (l : List Int) :
    «number_of_trailing_zeros/1» (Term.list (l.map .integer)) =
      .ok (.integer (l.length - (dropZ l).length)) := by
  have hr := remove_list l
  cases l with
  | nil =>
    simp [Term.list, dropZ] at hr
    rw [«number_of_trailing_zeros/1».eq_def]
    simp [Term.list, dropZ, Erlang.erlang.«is_list/1», hr, length_nil]
  | cons d ds =>
    simp only [List.map_cons, Term.list] at hr ⊢
    rw [«number_of_trailing_zeros/1».eq_def]
    simp [Erlang.erlang.«is_list/1», hr, length_cons]

theorem trailing_dropped (l : List Int) :
    «trailing_zeros_dropped:ensures/1» (Term.list (l.map .integer)) = .ok (.atom "true") := by
  obtain ⟨s, hl, hs⟩ := dropZ_split l
  have split := split_eval (dropZ l) s hs
  rw [← hl] at split
  simp [«trailing_zeros_dropped:ensures/1», remove_list, trailing_count_list, split, ends_eval _ (dropZ_ends l),
    Lynx.Except.andAlso, Erlang.erlang.«==/2»]

/-- The number of zeros a list starts with. -/
def countLead : List Int → Nat
  | [] => 0
  | d :: ds => if isZero d then countLead ds + 1 else 0

theorem count_leading_eval (l : List Int) (c : Int) :
    «count_leading_zeros/2» (Term.list (l.map .integer)) (.integer c) = .ok (.integer (c + countLead l)) := by
  induction l generalizing c with
  | nil => rw [«count_leading_zeros/2».eq_def]; simp [Term.list, countLead]
  | cons d ds ih =>
    simp only [List.map_cons, Term.list] at ih ⊢
    rw [«count_leading_zeros/2».eq_def]
    by_cases z : isZero d
    · have z' : d = 0 ∨ d = 48 := z
      rcases z' with rfl | rfl
      · simp [Lynx.Except.orElse, Erlang.erlang.«==/2», ih, countLead, isZero]; omega
      · simp [Lynx.Except.orElse, Erlang.erlang.«==/2», ih, countLead, isZero]; omega
    · have z' : d ≠ 0 ∧ d ≠ 48 := by simp [isZero] at z; exact z
      simp [Lynx.Except.orElse, Erlang.erlang.«==/2», countLead, z, z'.1, z'.2]

theorem leading_split_eval (l : List Int) :
    «leading_split?/2» (Term.list (l.map .integer)) (.integer (countLead l)) = .ok (.atom "true") := by
  induction l with
  | nil => simp [«leading_split?/2», Term.list, countLead, Erlang.erlang.«==/2»]
  | cons d ds ih =>
    simp only [List.map_cons, Term.list] at ih ⊢
    by_cases z : isZero d
    · have pos : compare ((countLead ds : Int) + 1) 0 = .gt := Int.compare_eq_gt.mpr (by omega)
      simp [«leading_split?/2», countLead, z, pos, Erlang.erlang.«>/2», zero_eval,
        Lynx.Except.andAlso, ih]
    · simp [«leading_split?/2», countLead, z, Erlang.erlang.«>/2», zero_eval,
        Lynx.Except.andAlso, Erlang.erlang.«==/2», Erlang.erlang.«not/1»]

theorem leading_count_list (l : List Int) :
    «number_of_leading_zeros/1» (Term.list (l.map .integer)) = .ok (.integer (countLead l)) := by
  have hc := count_leading_eval l 0
  cases l with
  | nil =>
    simp [Term.list] at hc
    rw [«number_of_leading_zeros/1».eq_def]
    simp [Term.getMapKeys, Erlang.erlang.«is_number/1», Erlang.erlang.«is_list/1», hc]
  | cons d ds =>
    simp only [List.map_cons, Term.list] at hc ⊢
    rw [«number_of_leading_zeros/1».eq_def]
    simp [Term.getMapKeys, Erlang.erlang.«is_number/1», Erlang.erlang.«is_list/1», hc]

/-- Every non-zero integer is a power of ten times an integer that does not end in a zero. -/
theorem decompose : ∀ (a : Nat) (n : Int), n.natAbs = a → n ≠ 0 → ∃ m : Int, ∃ k : Nat, n = m * 10 ^ k ∧ m.tmod 10 ≠ 0 := by
  intro a
  induction a using Nat.strongRecOn with
  | _ a ih =>
    intro n hn nz
    by_cases t : n.tmod 10 = 0
    · have hq : n = n.tdiv 10 * 10 := by have := Int.tdiv_mul_add_tmod n 10; omega
      have qz : n.tdiv 10 ≠ 0 := by intro h; rw [h] at hq; omega
      have smaller : (n.tdiv 10).natAbs < a := by
        rw [← hn]; have : n.natAbs = (n.tdiv 10).natAbs * 10 := by
          conv => lhs; rw [hq]
          rw [Int.natAbs_mul]; rfl
        omega
      obtain ⟨m, k, hm, mt⟩ := ih _ smaller (n.tdiv 10) rfl qz
      refine ⟨m, k + 1, ?_, mt⟩
      rw [hq, hm, Int.pow_succ, Int.mul_assoc]
    · exact ⟨n, 0, by simp, t⟩

theorem tmod_ten_mul (m : Int) (k : Nat) : (m * 10 ^ (k + 1)).tmod 10 = 0 := by
  rw [Int.pow_succ, ← Int.mul_assoc]; exact Int.mul_tmod_left _ 10

theorem tdiv_ten_mul (m : Int) (k : Nat) : (m * 10 ^ (k + 1)).tdiv 10 = m * 10 ^ k := by
  rw [Int.pow_succ, ← Int.mul_assoc]; exact Int.mul_tdiv_cancel _ (by decide)

theorem strip_eval (m : Int) (mt : m.tmod 10 ≠ 0) :
    ∀ k : Nat, «strip_trailing_zeros/1» (.integer (m * 10 ^ k)) = .ok (.integer m) := by
  intro k
  induction k with
  | zero =>
    rw [«strip_trailing_zeros/1».eq_def]
    simp [Erlang.erlang.«rem/2», Erlang.erlang.«==/2», mt]
  | succ k ih =>
    rw [«strip_trailing_zeros/1».eq_def]
    simp [Erlang.erlang.«rem/2», Erlang.erlang.«==/2», tmod_ten_mul, Erlang.erlang.«div/2»,
      tdiv_ten_mul, ih]

theorem count_eval (m : Int) (mt : m.tmod 10 ≠ 0) :
    ∀ (k : Nat) (c : Int), «count_trailing_zeros/2» (.integer (m * 10 ^ k)) (.integer c) = .ok (.integer (c + k)) := by
  intro k
  induction k with
  | zero =>
    intro c
    rw [«count_trailing_zeros/2».eq_def]
    simp [Erlang.erlang.«rem/2», Erlang.erlang.«==/2», mt]
  | succ k ih =>
    intro c
    rw [«count_trailing_zeros/2».eq_def]
    simp [Erlang.erlang.«rem/2», Erlang.erlang.«==/2», tmod_ten_mul, Erlang.erlang.«div/2»,
      tdiv_ten_mul, ih]
    omega

theorem ten_to_power (k : Nat) : «ten_to/1» (.integer k) = .ok (.integer ((10 : Int) ^ k)) := by
  induction k with
  | zero => rw [«ten_to/1».eq_def]; simp [Erlang.erlang.«>/2»]
  | succ k ih =>
    have hgt : compare ((k : Int) + 1) 0 = Ordering.gt := Int.compare_eq_gt.mpr (by omega)
    rw [«ten_to/1».eq_def]
    simp [Erlang.erlang.«>/2», hgt, ih, Int.pow_succ']

theorem abs_tmod (m : Int) (mt : m.tmod 10 ≠ 0) : (m.natAbs : Int).tmod 10 ≠ 0 := by
  by_cases h : 0 ≤ m
  · rwa [Int.natAbs_of_nonneg h]
  · rw [Int.ofNat_natAbs_of_nonpos (by omega), Int.neg_tmod]; omega

theorem natAbs_shift (m : Int) (k : Nat) : (((m * 10 ^ k).natAbs : Nat) : Int) = (m.natAbs : Int) * 10 ^ k := by
  rw [Int.natAbs_mul, Int.natAbs_pow]
  simp [Int.natCast_mul, Int.natCast_pow]

theorem trailing_factor (n : Int) (nz : n ≠ 0) :
    «trailing_zeros_factor:ensures/1» (.integer n) = .ok (.atom "true") := by
  obtain ⟨m, k, rfl, mt⟩ := decompose _ n rfl nz
  have removed : «remove_trailing_zeros/1» (.integer (m * 10 ^ k)) = .ok (.integer m) := by
    rw [«remove_trailing_zeros/1».eq_def]
    split
    · rename_i heq; simp at heq; exact absurd heq nz
    · rename_i heq; simp at heq; subst heq; exact strip_eval m mt k
    · simp at *
    · simp at *
  have counted : «number_of_trailing_zeros/1» (.integer (m * 10 ^ k)) = .ok (.integer k) := by
    have c := count_eval (m.natAbs : Int) (abs_tmod m mt) k 0
    rw [«number_of_trailing_zeros/1».eq_def]
    split
    · rename_i heq; simp at heq; exact absurd heq nz
    · rename_i heq; simp at heq; subst heq
      simp only [Erlang.erlang.«abs/1», natAbs_shift]
      simpa using c
    · simp at *
  simp [«trailing_zeros_factor:ensures/1», removed, counted, «factored?/3», ten_to_power,
    Lynx.Except.andAlso, Erlang.erlang.«==/2», Erlang.erlang.«rem/2», Erlang.erlang.«/=/2», mt]

end Elixir.Localize.Utils.DigitsLawsTest
