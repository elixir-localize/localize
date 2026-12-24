module

public import Elixir.Localize.Utils.MathLawsTest

@[expose] public section

/-!
Lemmas for the "continued fraction" laws of `Localize.Utils.MathLawsTest`.
`expand_spec` carries the invariant of the expansion of n ⁄ d: the last two
convergents p ⁄ q and p0 ⁄ q0 have determinant ±1 and n ⁄ d is
(p · whole + p0 · rest) ⁄ (q · whole + q0 · rest), so the convergent's error
times q · (q · whole + q0 · rest) is d · rest. `coprime_holds` runs Euclid's
algorithm from a Bézout identity, which every candidate ratio has with the
last convergent, and `semi_spec` and `chosen_done` show each choice is no
farther from n ⁄ d than that convergent.
-/

set_option linter.unusedSimpArgs false

open Lynx
open Elixir.Localize.Utils.Math

namespace Elixir.Localize.Utils.MathLawsTest

/-- `ratCompare` on two integers is equal exactly when they are. -/
theorem rat_eq (a b : Int) : Term.Compare.ratCompare a b = .eq ↔ a = b := by
  simp only [Term.Compare.ratCompare, compareOfLessAndEq]
  by_cases h : a < b
  · have hq : (a : Rat) < b := by exact_mod_cast h
    simp [hq]; omega
  · have hq : ¬ (a : Rat) < b := by intro q; exact h (by exact_mod_cast q)
    by_cases h2 : a = b
    · subst h2; simp
    · have hq2 : ¬ (a : Rat) = b := by intro q; exact h2 (by exact_mod_cast q)
      simp [hq, hq2, h2]

def B (b : Prop) [Decidable b] : Term := if b then .atom "true" else .atom "false"

theorem lt_eval (a b : Int) : Erlang.erlang.«</2» (.integer a) (.integer b) = .ok (B (a < b)) := by
  by_cases h : a < b
  · simp [Erlang.erlang.«</2», B, h, Int.compare_eq_lt.mpr h]
  · have : compare a b ≠ .lt := by rw [Ne, Int.compare_eq_lt]; exact h
    simp [Erlang.erlang.«</2», B, h, this]

theorem gt_eval (a b : Int) : Erlang.erlang.«>/2» (.integer a) (.integer b) = .ok (B (b < a)) := by
  by_cases h : b < a
  · simp [Erlang.erlang.«>/2», B, h, Int.compare_eq_gt.mpr h]
  · have : compare a b ≠ .gt := by rw [Ne, Int.compare_eq_gt]; omega
    simp [Erlang.erlang.«>/2», B, h, this]

theorem le_eval (a b : Int) : Erlang.erlang.«=</2» (.integer a) (.integer b) = .ok (B (a ≤ b)) := by
  by_cases h : a ≤ b
  · have : (compare a b).isLE = true := by
      by_cases e : a = b
      · subst e; rw [Int.compare_eq_eq.mpr rfl]; rfl
      · rw [Int.compare_eq_lt.mpr (by omega)]; rfl
    simp [Erlang.erlang.«=</2», B, h, this]
  · have : compare a b = .gt := Int.compare_eq_gt.mpr (by omega)
    simp [Erlang.erlang.«=</2», B, h, this]

theorem ge_eval (a b : Int) : Erlang.erlang.«>=/2» (.integer a) (.integer b) = .ok (B (b ≤ a)) := by
  by_cases h : b ≤ a
  · have : (compare a b).isGE = true := by
      by_cases e : a = b
      · subst e; rw [Int.compare_eq_eq.mpr rfl]; rfl
      · rw [Int.compare_eq_gt.mpr (by omega)]; rfl
    simp [Erlang.erlang.«>=/2», B, h, this]
  · have : compare a b = .lt := Int.compare_eq_lt.mpr (by omega)
    simp [Erlang.erlang.«>=/2», B, h, this]

theorem eq_eval (a b : Int) : Erlang.erlang.«==/2» (.integer a) (.integer b) = .ok (B (a = b)) := by
  by_cases h : a = b
  · subst h; simp [B, Erlang.erlang.«==/2_self»]
  · simp [Erlang.erlang.«==/2», B, h, Term.fuel, Term.equal, Term.compare, Term.nesting,
      Term.Compare.compareStep, rat_eq]

theorem unit_of_mul (x a : Int) (h : x * a = 1) : a.natAbs = 1 := by
  have := congrArg Int.natAbs h
  rw [Int.natAbs_mul] at this
  exact Nat.eq_one_of_mul_eq_one_left this

/-- Euclid's algorithm ends in a unit for two integers with a Bézout identity. -/
theorem coprime_holds (n : Nat) : ∀ (a b x y : Int), b.natAbs = n → x * a + y * b = 1 →
    «coprime?/2» (.integer a) (.integer b) = .ok (.atom "true") := by
  induction n using Nat.strongRecOn with
  | _ n ih =>
    intro a b x y hn h
    rw [«coprime?/2».eq_def]
    by_cases b0 : b = 0
    · subst b0
      have hu := unit_of_mul x a (by simpa using h)
      simp [Erlang.erlang.«abs/1», hu, eq_eval, B]
    · have hb : Term.integer b ≠ Term.integer 0 := by intro e; injection e; omega
      have hlt : (a.tmod b).natAbs < n := by
        rw [Int.natAbs_tmod, ← hn]; exact Nat.mod_lt _ (by omega)
      have key : (x * a.tdiv b + y) * b + x * a.tmod b = 1 := by
        have := Int.mul_tdiv_add_tmod a b
        rw [← h, ← this]; grind
      have step := ih _ hlt b (a.tmod b) (x * a.tdiv b + y) x rfl key
      split
      · rename_i heq; exact absurd heq hb
      · simp [Erlang.erlang.«rem/2», b0, step]

def limT : Option Int → Term
  | none => .atom "nil"
  | some L => .integer L

def within (q : Int) : Option Int → Prop
  | none => True
  | some L => q ≤ L

def doneT (p q p0 q0 rest whole left : Int) : Term :=
  .tuple #[.atom "done", .integer p, .integer q, .integer p0, .integer q0, .integer rest, .integer whole,
    .integer left]

def limitedT (p q p0 q0 term rest whole : Int) : Term :=
  .tuple #[.atom "limited", .integer p, .integer q, .integer p0, .integer q0, .integer term, .integer rest,
    .integer whole]

/-- The state of the expansion of n ⁄ d: the last two convergents and the fraction left. -/
def Inv (n d rest whole p q p0 q0 : Int) : Prop :=
  0 < d ∧ 0 ≤ rest ∧ rest < whole ∧ 1 ≤ q ∧ 0 ≤ q0 ∧ q0 ≤ q ∧ (p * q0 - p0 * q = 1 ∨ p * q0 - p0 * q = -1) ∧
    n * (q * whole + q0 * rest) = d * (p * whole + p0 * rest)

def Good (n d en ed : Int) (lim : Option Int) (r : Term) : Prop :=
  (∃ p q p0 q0 rest whole left, r = doneT p q p0 q0 rest whole left ∧ Inv n d rest whole p q p0 q0 ∧
      within q lim ∧ (rest = 0 ∨ left < 1 ∨ rest * ed < en * whole)) ∨
    (∃ p q p0 q0 term rest whole L, lim = some L ∧ r = limitedT p q p0 q0 term rest whole ∧
      Inv n d rest whole p q p0 q0 ∧ 0 < rest ∧ term = whole / rest ∧ q ≤ L ∧ L < term * q + q0)

theorem integer_not_nil (L : Int) : Erlang.erlang.«==/2» (.integer L) (.atom "nil") = .ok (.atom "false") := by
  simp [Erlang.erlang.«==/2», Term.fuel, Term.equal, Term.compare, Term.Compare.compareStep, Term.nesting]

theorem expand_spec (n d en ed : Int) (lim : Option Int) (k : Nat) :
    ∀ left rest whole p q p0 q0 : Int, left.toNat = k → Inv n d rest whole p q p0 q0 → within q lim →
      ∃ r, «expand/6» (.integer rest) (.integer whole) (.tuple #[.integer p, .integer q, .integer p0, .integer q0])
        (.integer left) (.tuple #[.integer en, .integer ed]) (limT lim) = .ok r ∧ Good n d en ed lim r := by
  induction k with
  | zero =>
    intro left rest whole p q p0 q0 hk inv hw
    refine ⟨doneT p q p0 q0 rest whole left, ?_, Or.inl ⟨p, q, p0, q0, rest, whole, left, rfl, inv, hw, by omega⟩⟩
    rw [«expand/6».eq_def]
    have l1 : left < 1 := by omega
    by_cases r0 : rest = 0
    · simp [eq_eval, lt_eval, B, r0, l1, Lynx.Except.orElse, doneT]
    · simp [eq_eval, lt_eval, B, r0, l1, Lynx.Except.orElse, doneT]
  | succ k ih =>
    intro left rest whole p q p0 q0 hk inv hw
    obtain ⟨hd, r0, rw', q1, q00, q0q, det, ident⟩ := inv
    have l1 : ¬ left < 1 := by omega
    by_cases stop : rest = 0 ∨ rest * ed < en * whole
    · refine ⟨doneT p q p0 q0 rest whole left, ?_,
        Or.inl ⟨p, q, p0, q0, rest, whole, left, rfl, ⟨hd, r0, rw', q1, q00, q0q, det, ident⟩, hw, by omega⟩⟩
      rw [«expand/6».eq_def]
      rcases stop with st | st
      · simp [eq_eval, lt_eval, B, st, Lynx.Except.orElse, doneT]
      · by_cases z : rest = 0
        · simp [eq_eval, lt_eval, B, z, Lynx.Except.orElse, doneT]
        · simp [eq_eval, lt_eval, B, z, l1, st, Lynx.Except.orElse, doneT, Erlang.erlang.«*/2»]
    · have rp : 0 < rest := by omega
      have st2 : ¬ rest * ed < en * whole := by omega
      have z : ¬ rest = 0 := by omega
      have hw0 : 0 ≤ whole := by omega
      have hdiv : whole.tdiv rest = whole / rest := Int.tdiv_eq_ediv_of_nonneg hw0
      have hmod : whole.tmod rest = whole % rest := Int.tmod_eq_emod_of_nonneg hw0
      have split' := Int.mul_ediv_add_emod whole rest
      have m0 := Int.emod_nonneg whole (show rest ≠ 0 by omega)
      have m1 := Int.emod_lt_of_pos whole rp
      have t1 : 1 ≤ whole / rest := by
        have := Int.ediv_le_ediv (show 0 < rest by omega) (show rest ≤ whole by omega)
        rwa [Int.ediv_self (by omega)] at this
      generalize hT : whole / rest = T at *
      generalize hR : whole % rest = R at *
      have inv' : Inv n d R rest (T * p + p0) (T * q + q0) p q := by
        refine ⟨hd, m0, m1, ?_, by omega, ?_, ?_, ?_⟩
        · have : q ≤ T * q := by
            have := Int.mul_le_mul_of_nonneg_right t1 (show 0 ≤ q by omega); omega
          omega
        · have : q ≤ T * q := by
            have := Int.mul_le_mul_of_nonneg_right t1 (show 0 ≤ q by omega); omega
          omega
        · rcases det with h | h
          · right; grind
          · left; grind
        · rw [← split'] at ident; grind
      rw [«expand/6».eq_def]
      cases lim with
      | none =>
        obtain ⟨r, hr, hg⟩ := ih (left - 1) R rest (T * p + p0) (T * q + q0) p q (by omega) inv' trivial
        refine ⟨r, ?_, hg⟩
        simp [eq_eval, lt_eval, B, z, l1, st2, Lynx.Except.orElse, Erlang.erlang.«*/2», Erlang.erlang.«div/2»,
          Erlang.erlang.«rem/2», Erlang.erlang.«+/2», Erlang.erlang.«-/2», hdiv, hmod, hT, hR, limT]
        simp only [limT] at hr
        exact hr
      | some Lm =>
        by_cases over : Lm < T * q + q0
        · refine ⟨limitedT p q p0 q0 T rest whole, ?_,
            Or.inr ⟨p, q, p0, q0, T, rest, whole, Lm, rfl, rfl, ⟨hd, r0, rw', q1, q00, q0q, det, ident⟩, rp,
              hT.symm, hw, over⟩⟩
          have ne : Term.integer Lm ≠ Term.atom "nil" := by intro e; cases e
          simp [eq_eval, lt_eval, gt_eval, B, z, l1, st2, Lynx.Except.orElse, Erlang.erlang.«*/2», Erlang.erlang.«div/2»,
            Erlang.erlang.«+/2», hdiv, hT, limT, over, limitedT, integer_not_nil]
        · obtain ⟨r, hr, hg⟩ := ih (left - 1) R rest (T * p + p0) (T * q + q0) p q (by omega) inv'
            (show T * q + q0 ≤ Lm by omega)
          refine ⟨r, ?_, hg⟩
          simp [eq_eval, lt_eval, gt_eval, B, z, l1, st2, Lynx.Except.orElse, Erlang.erlang.«*/2», Erlang.erlang.«div/2»,
            Erlang.erlang.«rem/2», Erlang.erlang.«+/2», Erlang.erlang.«-/2», hdiv, hmod, hT, hR, limT, over,
            integer_not_nil]
          simp only [limT] at hr
          exact hr

theorem floor_parts_eval (n d : Int) (hd : 0 < d) :
    «floor_parts/2» (.integer n) (.integer d) = .ok (.tuple #[.integer (n / d), .integer (n % d)]) := by
  have hdef := Int.mul_tdiv_add_tmod n d
  have lo := Int.lt_tmod_of_pos n hd
  have hi := Int.tmod_lt_of_pos n hd
  have dnz : d ≠ 0 := by omega
  by_cases neg : n.tmod d < 0
  · have u := (Int.ediv_emod_unique (a := n) (r := n.tmod d + d) (q := n.tdiv d - 1) hd).mpr
      ⟨by rw [Int.mul_sub, Int.mul_one]; omega, by omega, by omega⟩
    simp [«floor_parts/2», Erlang.erlang.«div/2», Erlang.erlang.«rem/2», dnz, lt_eval, B, neg,
      Erlang.erlang.«-/2», Erlang.erlang.«+/2», u.1, u.2]
  · have u := (Int.ediv_emod_unique (a := n) (r := n.tmod d) (q := n.tdiv d) hd).mpr ⟨by omega, by omega, by omega⟩
    simp [«floor_parts/2», Erlang.erlang.«div/2», Erlang.erlang.«rem/2», dnz, lt_eval, B, neg, u.1, u.2]

theorem expansion_spec (n d it en ed : Int) (lim : Option Int) (hd : 0 < d) (hl : within 1 lim) :
    ∃ r, «expansion/4» (.tuple #[.integer n, .integer d]) (.integer it) (.tuple #[.integer en, .integer ed])
      (limT lim) = .ok r ∧ Good n d en ed lim r := by
  have inv : Inv n d (n % d) d (n / d) 1 1 0 := by
    have := Int.mul_ediv_add_emod n d
    refine ⟨hd, Int.emod_nonneg n (by omega), Int.emod_lt_of_pos n hd, by omega, by omega, by omega,
      Or.inr (by omega), by grind⟩
  obtain ⟨r, hr, hg⟩ := expand_spec n d en ed lim (it - 1).toNat (it - 1) (n % d) d (n / d) 1 1 0 rfl inv hl
  refine ⟨r, ?_, hg⟩
  simp [«expansion/4», floor_parts_eval n d hd, Erlang.erlang.«-/2»]
  exact hr

theorem natAbs_of_mul (x S c : Int) (hS : 0 < S) (hc : 0 ≤ c) (h : x * S = c ∨ x * S = -c) :
    (x.natAbs : Int) * S = c := by
  rcases h with h | h
  · have : 0 ≤ x := by
      by_cases neg : x < 0
      · have := Int.mul_neg_of_neg_of_pos neg hS; omega
      · omega
    rw [Int.natAbs_of_nonneg this, h]
  · have : x ≤ 0 := by
      by_cases pos : 0 < x
      · have := Int.mul_pos pos hS; omega
      · omega
    rw [Int.ofNat_natAbs_of_nonpos this, Int.neg_mul, h, Int.neg_neg]

theorem unit_det (x : Int) (h : x = 1 ∨ x = -1) : x.natAbs = 1 := by
  rcases h with rfl | rfl <;> rfl

theorem state_holds (n d rest whole p q p0 q0 : Int) (inv : Inv n d rest whole p q p0 q0) :
    «convergent_state?/3» (.tuple #[.integer p, .integer q, .integer p0, .integer q0, .integer rest, .integer whole])
      (.integer n) (.integer d) = .ok (.atom "true") := by
  obtain ⟨hd, r0, rw', q1, q00, q0q, det, ident⟩ := inv
  have hS : 0 < q * whole + q0 * rest := by
    have : q ≤ q * whole := by
      have := Int.mul_le_mul_of_nonneg_left (show 1 ≤ whole by omega) (show 0 ≤ q by omega); omega
    have : 0 ≤ q0 * rest := Int.mul_nonneg q00 r0
    omega
  have key : (n * q - p * d) * (q * whole + q0 * rest) = d * rest ∨
      (n * q - p * d) * (q * whole + q0 * rest) = -(d * rest) := by
    rcases det with h | h
    · right; grind
    · left; grind
  have e1 := natAbs_of_mul _ _ _ hS (Int.mul_nonneg (by omega) r0) key
  have e2 := unit_det _ det
  simp [«convergent_state?/3», ge_eval, lt_eval, eq_eval, B, Erlang.erlang.«*/2», Erlang.erlang.«-/2»,
    Erlang.erlang.«+/2», Erlang.erlang.«abs/1», Lynx.Except.andAlso, q1, q00, r0, rw', e1, e2]

theorem within_holds (q : Int) (lim : Option Int) (h : within q lim) :
    «within?/2» (.integer q) (limT lim) = .ok (.atom "true") := by
  cases lim with
  | none => simp [«within?/2», limT]
  | some L => simp [within] at h; simp [«within?/2», limT, le_eval, B, h]

theorem bounded_holds (n d en ed : Int) (lim : Option Int) (r : Term) (g : Good n d en ed lim r) :
    «expansion_bounded?/6» r (.integer n) (.integer d) (.integer en) (.integer ed) (limT lim) =
      .ok (.atom "true") := by
  rcases g with ⟨p, q, p0, q0, rest, whole, left, rfl, inv, hw, stop⟩ |
    ⟨p, q, p0, q0, term, rest, whole, Lm, rfl, rfl, inv, rp, ht, hq, over⟩
  · have hs := state_holds n d rest whole p q p0 q0 inv
    have hw' := within_holds q lim hw
    simp only [«expansion_bounded?/6», doneT, hs, hw']
    rcases stop with st | st | st
    · simp [eq_eval, B, st, Lynx.Except.andAlso, Lynx.Except.orElse]
    · by_cases z : rest = 0
      · simp [eq_eval, B, z, Lynx.Except.andAlso, Lynx.Except.orElse]
      · simp [eq_eval, lt_eval, B, z, st, Lynx.Except.andAlso, Lynx.Except.orElse]
    · by_cases z : rest = 0
      · simp [eq_eval, B, z, Lynx.Except.andAlso, Lynx.Except.orElse]
      · by_cases l1 : left < 1
        · simp [eq_eval, lt_eval, B, z, l1, Lynx.Except.andAlso, Lynx.Except.orElse]
        · simp [eq_eval, lt_eval, B, z, l1, st, Lynx.Except.andAlso, Lynx.Except.orElse, Erlang.erlang.«*/2»]
  · subst ht
    have hs := state_holds n d rest whole p q p0 q0 inv
    have hw0 : 0 ≤ whole := by obtain ⟨_, r0, rw', _⟩ := inv; omega
    have hdiv : whole.tdiv rest = whole / rest := Int.tdiv_eq_ediv_of_nonneg hw0
    have rz : rest ≠ 0 := by omega
    simp [«expansion_bounded?/6», limitedT, hs, gt_eval, le_eval, eq_eval, B, rp, hq, over, hdiv, rz,
      Erlang.erlang.«div/2», Erlang.erlang.«is_integer/1», Erlang.erlang.«*/2», Erlang.erlang.«+/2»,
      Lynx.Except.andAlso, limT]

theorem integer_of (t : Term) (h : Erlang.erlang.«is_integer/1» t = .ok Lynx.Term.true) : ∃ n, t = .integer n := by
  cases t <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false, Lynx.Term.true] at h ⊢

theorem positive_of (n : Int) (h : Erlang.erlang.«>/2» (.integer n) (.integer 0) = .ok Lynx.Term.true) : 0 < n := by
  rw [gt_eval] at h; by_cases p : 0 < n
  · exact p
  · simp [B, p, Lynx.Term.true] at h

/-- A limit that is `nil` or a positive integer. -/
theorem limit_of (t : Term)
    (h : Lynx.Except.orElse (Erlang.erlang.«==/2» t (.atom "nil"))
      (Lynx.Except.andAlso (Erlang.erlang.«is_integer/1» t) (Erlang.erlang.«>/2» t (.integer 0))) = .ok Lynx.Term.true) :
    ∃ o, t = limT o ∧ within 1 o := by
  by_cases e : t = .atom "nil"
  · exact ⟨none, by simp [e, limT], trivial⟩
  · cases t with
    | integer L =>
      have hne := integer_not_nil L
      simp only [hne, Lynx.Except.orElse, Lynx.Except.andAlso, Erlang.erlang.«is_integer/1»] at h
      have hp := positive_of L (by simpa using h)
      exact ⟨some L, rfl, show 1 ≤ L by omega⟩
    | atom a =>
      have ne : a ≠ "nil" := fun h' => e (by rw [h'])
      simp [Erlang.erlang.«==/2», Term.fuel, Term.equal, Term.compare, Term.Compare.compareStep, Term.nesting,
        Lynx.Except.orElse, Lynx.Except.andAlso, Erlang.erlang.«is_integer/1», Term.compare_atoms, ne] at h
    | _ =>
      simp [Erlang.erlang.«==/2», Term.fuel, Term.equal, Term.compare, Term.Compare.compareStep, Term.nesting,
        Lynx.Except.orElse, Lynx.Except.andAlso, Erlang.erlang.«is_integer/1»] at h

theorem expansion_law (numerator denominator iterations epsilon_numerator epsilon_denominator limit : Term)
    (requires : «expansion_bounded:requires/6» numerator denominator iterations epsilon_numerator epsilon_denominator
      limit = .ok Lynx.Term.true) :
    «expansion_bounded:ensures/6» numerator denominator iterations epsilon_numerator epsilon_denominator limit =
      .ok Lynx.Term.true := by
  simp only [«expansion_bounded:requires/6», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
  obtain ⟨⟨⟨⟨⟨⟨⟨⟨hn, hd⟩, dpos⟩, hi⟩, ipos⟩, hen⟩, hed⟩, edpos⟩, hlim⟩ := requires
  obtain ⟨n, rfl⟩ := integer_of _ hn
  obtain ⟨d, rfl⟩ := integer_of _ hd
  obtain ⟨it, rfl⟩ := integer_of _ hi
  obtain ⟨en, rfl⟩ := integer_of _ hen
  obtain ⟨ed, rfl⟩ := integer_of _ hed
  obtain ⟨o, rfl, ho⟩ := limit_of _ hlim
  obtain ⟨r, hr, hg⟩ := expansion_spec n d it en ed o (positive_of d dpos) ho
  simp [«expansion_bounded:ensures/6», hr, bounded_holds n d en ed o r hg, Lynx.Term.true]

/-- The distance of `P ⁄ Q` from `n ⁄ d`, times `d · Q`. -/
def err (n d P Q : Int) : Int := ((n * Q - P * d).natAbs : Int)

theorem no_farther_eval (P Q bp bq n d : Int) :
    «no_farther?/3» (.tuple #[.integer P, .integer Q]) (.tuple #[.integer bp, .integer bq])
      (.tuple #[.integer n, .integer d]) = .ok (B (err n d P Q * bq ≤ err n d bp bq * Q)) := by
  simp [«no_farther?/3», Erlang.erlang.«*/2», Erlang.erlang.«-/2», Erlang.erlang.«abs/1», le_eval, err, B]
  rfl

/-- A candidate ratio: a positive denominator within the limit, and coprime to its numerator by Bézout. -/
def Pre (lim : Option Int) (P Q : Int) : Prop := 1 ≤ Q ∧ (∃ x y, x * P + y * Q = 1) ∧ within Q lim

/-- A ratio no farther from `n ⁄ d` than `p ⁄ q`. -/
def Fine (n d p q : Int) (lim : Option Int) (P Q : Int) : Prop := Pre lim P Q ∧ err n d P Q * q ≤ err n d p q * Q

theorem fine_trans (a b c q Q bq : Int) (hq : 0 ≤ q) (hQ : 0 ≤ Q) (hbq : 1 ≤ bq)
    (h1 : a * bq ≤ b * Q) (h2 : b * q ≤ c * bq) : a * q ≤ c * Q := by
  have e1 := Int.mul_le_mul_of_nonneg_right h1 hq
  have e2 := Int.mul_le_mul_of_nonneg_right h2 hQ
  have e3 : (a * q) * bq ≤ (c * Q) * bq := by grind
  exact Int.le_of_mul_le_mul_right e3 (by omega)

theorem semi_spec (n d p q p0 q0 most : Int) (lim : Option Int) (hq : 1 ≤ q)
    (cand : ∀ k, 1 ≤ k → k ≤ most → Pre lim (k * p + p0) (k * q + q0)) (m : Nat) :
    ∀ k bp bq, (most - k + 1).toNat = m → 1 ≤ k → Fine n d p q lim bp bq →
      ∃ P Q, «nearest_semi_convergent/5» (.integer k) (.integer most)
        (.tuple #[.integer p, .integer q, .integer p0, .integer q0]) (.tuple #[.integer n, .integer d])
        (.tuple #[.integer bp, .integer bq]) = .ok (.tuple #[.integer P, .integer Q]) ∧ Fine n d p q lim P Q := by
  induction m with
  | zero =>
    intro k bp bq hm hk fine
    refine ⟨bp, bq, ?_, fine⟩
    rw [«nearest_semi_convergent/5».eq_def]
    have : ¬ k ≤ most := by omega
    simp [le_eval, B, this]
  | succ m ih =>
    intro k bp bq hm hk fine
    have hkm : k ≤ most := by omega
    rw [«nearest_semi_convergent/5».eq_def]
    simp [le_eval, B, hkm, Erlang.erlang.«*/2», Erlang.erlang.«+/2», no_farther_eval]
    obtain ⟨pre, near⟩ := fine
    obtain ⟨pc, _, _⟩ := cand k hk hkm
    by_cases h : err n d (k * p + p0) (k * q + q0) * bq ≤ err n d bp bq * (k * q + q0)
    · have h' : ¬ err n d bp bq * (k * q + q0) < err n d (k * p + p0) (k * q + q0) * bq := by omega
      have fine' : Fine n d p q lim (k * p + p0) (k * q + q0) :=
        ⟨cand k hk hkm, fine_trans _ _ _ _ _ _ (by omega) (by omega) pre.1 h near⟩
      obtain ⟨P, Q, hr, hf⟩ := ih (k + 1) _ _ (by omega) (by omega) fine'
      refine ⟨P, Q, ?_, hf⟩
      simp [h, h', Term.compareExact, Term.fuel, Term.nesting]
      exact hr
    · have h' : err n d bp bq * (k * q + q0) < err n d (k * p + p0) (k * q + q0) * bq := by omega
      obtain ⟨P, Q, hr, hf⟩ := ih (k + 1) _ _ (by omega) (by omega) ⟨pre, near⟩
      refine ⟨P, Q, ?_, hf⟩
      simp [h']
      exact hr

theorem bezout_of_det (p q p0 q0 : Int) (det : p * q0 - p0 * q = 1 ∨ p * q0 - p0 * q = -1) :
    ∃ x y, x * p + y * q = 1 := by
  rcases det with h | h
  · exact ⟨q0, -p0, by grind⟩
  · exact ⟨-q0, p0, by grind⟩

theorem bezout_of_candidate (p q p0 q0 k : Int) (det : p * q0 - p0 * q = 1 ∨ p * q0 - p0 * q = -1) :
    ∃ x y, x * (k * p + p0) + y * (k * q + q0) = 1 := by
  rcases det with h | h
  · exact ⟨-q, p, by grind⟩
  · exact ⟨q, -p, by grind⟩

theorem convergent_fine (n d p q p0 q0 rest whole : Int) (lim : Option Int) (inv : Inv n d rest whole p q p0 q0)
    (hw : within q lim) : Fine n d p q lim p q := by
  obtain ⟨_, _, _, q1, _, _, det, _⟩ := inv
  exact ⟨⟨q1, bezout_of_det p q p0 q0 det, hw⟩, Int.le_refl _⟩

theorem chosen_done (n d p q p0 q0 rest whole left : Int) (lim : Option Int) (inv : Inv n d rest whole p q p0 q0)
    (hw : within q lim) :
    ∃ P Q, «chosen_ratio/3» (doneT p q p0 q0 rest whole left) (.tuple #[.integer n, .integer d]) (limT lim) =
      .ok (.tuple #[.integer P, .integer Q]) ∧ Fine n d p q lim P Q := by
  have conv := convergent_fine n d p q p0 q0 rest whole lim inv hw
  obtain ⟨hd, r0, rw', q1, q00, q0q, det, ident⟩ := inv
  by_cases bracket : 0 < rest ∧ left < 1
  · have pre : 1 ≤ q + q0 ∧ ∃ x y, x * (p + p0) + y * (q + q0) = 1 := by
      obtain ⟨x, y, h⟩ := bezout_of_candidate p q p0 q0 1 det
      exact ⟨by omega, x, y, by simpa using h⟩
    by_cases hl : within (q + q0) lim
    · by_cases nr : err n d (p + p0) (q + q0) * q < err n d p q * (q + q0)
      · refine ⟨p + p0, q + q0, ?_, ⟨⟨pre.1, pre.2, hl⟩, by omega⟩⟩
        have nle : ¬ err n d p q * (q + q0) ≤ err n d (p + p0) (q + q0) * q := by omega
        cases lim with
        | none =>
          simp [«chosen_ratio/3», doneT, gt_eval, lt_eval, B, bracket, Lynx.Except.andAlso, Erlang.erlang.«+/2»,
            «within_limit?/2», limT, «nearer?/3», no_farther_eval, nle, Erlang.erlang.«not/1», Term.compareExact,
            Term.fuel, Term.nesting, Lynx.Term.false, Lynx.Term.true, Term.Compare.compareStep]
        | some Lm =>
          simp only [within] at hl
          simp [«chosen_ratio/3», doneT, gt_eval, lt_eval, le_eval, B, bracket, hl, Lynx.Except.andAlso,
            Erlang.erlang.«+/2», «within_limit?/2», limT, «nearer?/3», no_farther_eval, nle, Erlang.erlang.«not/1»,
            Term.compareExact, Term.fuel, Term.nesting, Lynx.Term.false, Lynx.Term.true, Term.Compare.compareStep]
      · refine ⟨p, q, ?_, conv⟩
        have le : err n d p q * (q + q0) ≤ err n d (p + p0) (q + q0) * q := by omega
        cases lim with
        | none =>
          simp [«chosen_ratio/3», doneT, gt_eval, lt_eval, B, bracket, Lynx.Except.andAlso, Erlang.erlang.«+/2»,
            «within_limit?/2», limT, «nearer?/3», no_farther_eval, le, Erlang.erlang.«not/1», Term.compareExact,
            Term.fuel, Term.nesting, Lynx.Term.false, Lynx.Term.true, Term.Compare.compareStep]
        | some Lm =>
          simp only [within] at hl
          simp [«chosen_ratio/3», doneT, gt_eval, lt_eval, le_eval, B, bracket, hl, Lynx.Except.andAlso,
            Erlang.erlang.«+/2», «within_limit?/2», limT, «nearer?/3», no_farther_eval, le, Erlang.erlang.«not/1»,
            Term.compareExact, Term.fuel, Term.nesting, Lynx.Term.false, Lynx.Term.true, Term.Compare.compareStep]
    · refine ⟨p, q, ?_, conv⟩
      cases lim with
      | none => exact absurd trivial hl
      | some Lm =>
        simp only [within] at hl
        simp [«chosen_ratio/3», doneT, gt_eval, lt_eval, le_eval, B, bracket, hl, Lynx.Except.andAlso,
          Erlang.erlang.«+/2», «within_limit?/2», limT, Term.compareExact, Term.fuel, Term.nesting, Lynx.Term.false,
          Lynx.Term.true, Term.Compare.compareStep]
  · refine ⟨p, q, ?_, conv⟩
    by_cases rp : 0 < rest
    · have l1 : ¬ left < 1 := fun h => bracket ⟨rp, h⟩
      simp [«chosen_ratio/3», doneT, gt_eval, lt_eval, B, rp, l1, Lynx.Except.andAlso]
    · simp [«chosen_ratio/3», doneT, gt_eval, lt_eval, B, rp, Lynx.Except.andAlso]

theorem min_eval (a b : Int) : Erlang.erlang.«min/2» (.integer a) (.integer b) = .ok (.integer (min a b)) := by
  by_cases h : a ≤ b
  · have : (compare a b).isLE = true := by
      by_cases e : a = b
      · subst e; rw [Int.compare_eq_eq.mpr rfl]; rfl
      · rw [Int.compare_eq_lt.mpr (by omega)]; rfl
    simp [Erlang.erlang.«min/2», this, Int.min_eq_left h]
  · have : compare a b = .gt := Int.compare_eq_gt.mpr (by omega)
    simp [Erlang.erlang.«min/2», this, Int.min_eq_right (show b ≤ a by omega)]

theorem chosen_limited (n d p q p0 q0 term rest whole Lm : Int) (inv : Inv n d rest whole p q p0 q0) (hq : q ≤ Lm) :
    ∃ P Q, «chosen_ratio/3» (limitedT p q p0 q0 term rest whole) (.tuple #[.integer n, .integer d])
      (limT (some Lm)) = .ok (.tuple #[.integer P, .integer Q]) ∧ Fine n d p q (some Lm) P Q := by
  have conv := convergent_fine n d p q p0 q0 rest whole (some Lm) inv hq
  obtain ⟨hd, r0, rw', q1, q00, q0q, det, ident⟩ := inv
  have span : 0 ≤ Lm - q0 := by omega
  have hdiv : (Lm - q0).tdiv q = (Lm - q0) / q := Int.tdiv_eq_ediv_of_nonneg span
  have qnz : q ≠ 0 := by omega
  generalize hmost : min ((Lm - q0) / q) (term - 1) = most
  have cand : ∀ k, 1 ≤ k → k ≤ most → Pre (some Lm) (k * p + p0) (k * q + q0) := by
    intro k k1 km
    have kd : k ≤ (Lm - q0) / q := by omega
    have kq : k * q ≤ Lm - q0 := (Int.le_ediv_iff_mul_le (by omega)).mp kd
    have : q ≤ k * q := by
      have := Int.mul_le_mul_of_nonneg_right k1 (show 0 ≤ q by omega); omega
    exact ⟨by omega, bezout_of_candidate p q p0 q0 k det, show k * q + q0 ≤ Lm by omega⟩
  obtain ⟨P, Q, hr, hf⟩ := semi_spec n d p q p0 q0 most (some Lm) q1 cand (most - 1 + 1).toNat 1 p q rfl
    (Int.le_refl 1) conv
  refine ⟨P, Q, ?_, hf⟩
  simp [«chosen_ratio/3», limitedT, limT, Erlang.erlang.«-/2», Erlang.erlang.«div/2», qnz, hdiv, min_eval, hmost]
  exact hr

/-- What the law asks of a chosen ratio once the tolerance test has failed. -/
theorem chosen_holds (r : Term) (n d it en ed P Q : Int) (o : Option Int) (pre : Pre o P Q)
    (stop : ¬ (it < 1 ∨ ((n.natAbs : Int) * ed < en * d)))
    (near : «no_farther_than_convergent?/4» (.tuple #[.integer P, .integer Q]) r (.integer n) (.integer d) =
      .ok (.atom "true")) :
    «ratio_chosen?/8» (.tuple #[.integer P, .integer Q]) r (.integer n) (.integer d) (.integer it) (.integer en)
      (.integer ed) (limT o) = .ok (.atom "true") := by
  obtain ⟨q1, ⟨x, y, bez⟩, hw⟩ := pre
  have cop := coprime_holds Q.natAbs P Q x y rfl bez
  have hw' := within_holds Q o hw
  have i1 : ¬ it < 1 := by omega
  have i2 : ¬ ((n.natAbs : Int) * ed < en * d) := by omega
  simp [«ratio_chosen?/8», ge_eval, B, q1, cop, hw', Lynx.Except.andAlso, Lynx.Except.orElse, eq_eval, lt_eval, i1, i2,
    Erlang.erlang.«abs/1», Erlang.erlang.«*/2», near]
  by_cases p0 : P = 0 <;> by_cases q0 : Q = 1 <;> simp [p0, q0]

theorem near_done (P Q p q p0 q0 rest whole left n d : Int) (o : Option Int) (h : Fine n d p q o P Q) :
    «no_farther_than_convergent?/4» (.tuple #[.integer P, .integer Q]) (doneT p q p0 q0 rest whole left)
      (.integer n) (.integer d) = .ok (.atom "true") := by
  have := h.2
  simp only [err] at this
  simp [«no_farther_than_convergent?/4», doneT, Erlang.erlang.«*/2», Erlang.erlang.«-/2», Erlang.erlang.«abs/1»,
    le_eval, B, this]

theorem near_limited (P Q p q p0 q0 term rest whole n d : Int) (o : Option Int) (h : Fine n d p q o P Q) :
    «no_farther_than_convergent?/4» (.tuple #[.integer P, .integer Q]) (limitedT p q p0 q0 term rest whole)
      (.integer n) (.integer d) = .ok (.atom "true") := by
  have := h.2
  simp only [err] at this
  simp [«no_farther_than_convergent?/4», limitedT, Erlang.erlang.«*/2», Erlang.erlang.«-/2», Erlang.erlang.«abs/1»,
    le_eval, B, this]

theorem ratio_law (numerator denominator iterations epsilon_numerator epsilon_denominator limit : Term)
    (requires : «ratio_chosen:requires/6» numerator denominator iterations epsilon_numerator epsilon_denominator
      limit = .ok Lynx.Term.true) :
    «ratio_chosen:ensures/6» numerator denominator iterations epsilon_numerator epsilon_denominator limit =
      .ok Lynx.Term.true := by
  simp only [«ratio_chosen:requires/6», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
  obtain ⟨⟨⟨⟨⟨⟨⟨hn, hd⟩, dpos⟩, hi⟩, hen⟩, hed⟩, edpos⟩, hlim⟩ := requires
  obtain ⟨n, rfl⟩ := integer_of _ hn
  obtain ⟨d, rfl⟩ := integer_of _ hd
  obtain ⟨it, rfl⟩ := integer_of _ hi
  obtain ⟨en, rfl⟩ := integer_of _ hen
  obtain ⟨ed, rfl⟩ := integer_of _ hed
  obtain ⟨o, rfl, ho⟩ := limit_of _ hlim
  obtain ⟨r, hr, hg⟩ := expansion_spec n d it en ed o (positive_of d dpos) ho
  by_cases stop : it < 1 ∨ ((n.natAbs : Int) * ed < en * d)
  · have cop := coprime_holds 1 0 1 0 1 rfl (by decide)
    have hw' := within_holds 1 o ho
    have ratio : «rational_ratio/4» (.tuple #[.integer n, .integer d]) (.integer it)
        (.tuple #[.integer en, .integer ed]) (limT o) = .ok (.tuple #[.integer 0, .integer 1]) := by
      rcases stop with st | st
      · simp [«rational_ratio/4», lt_eval, B, st, Lynx.Except.orElse]
      · by_cases i1 : it < 1
        · simp [«rational_ratio/4», lt_eval, B, i1, Lynx.Except.orElse]
        · simp [«rational_ratio/4», lt_eval, B, i1, st, Lynx.Except.orElse, Erlang.erlang.«abs/1»,
            Erlang.erlang.«*/2»]
    simp [«ratio_chosen:ensures/6», ratio, hr, «ratio_chosen?/8», ge_eval, B, cop, hw', Lynx.Except.andAlso,
      Lynx.Except.orElse, eq_eval, Lynx.Term.true]
    rcases stop with st | st
    · simp [lt_eval, B, st]
    · by_cases i1 : it < 1
      · simp [lt_eval, B, i1]
      · simp [lt_eval, B, i1, st, Erlang.erlang.«abs/1», Erlang.erlang.«*/2»]
  · have i1 : ¬ it < 1 := by omega
    have i2 : ¬ ((n.natAbs : Int) * ed < en * d) := by omega
    have pass : «rational_ratio/4» (.tuple #[.integer n, .integer d]) (.integer it)
        (.tuple #[.integer en, .integer ed]) (limT o) = «chosen_ratio/3» r (.tuple #[.integer n, .integer d]) (limT o) := by
      simp [«rational_ratio/4», lt_eval, B, i1, i2, Lynx.Except.orElse, Erlang.erlang.«abs/1», Erlang.erlang.«*/2», hr]
    rcases hg with ⟨p, q, p0, q0, rest, whole, left, rfl, inv, hw, _⟩ |
      ⟨p, q, p0, q0, term, rest, whole, Lm, rfl, rfl, inv, _, _, hq, _⟩
    · obtain ⟨P, Q, hc, hf⟩ := chosen_done n d p q p0 q0 rest whole left o inv hw
      have hold := chosen_holds _ n d it en ed P Q o hf.1 stop (near_done P Q p q p0 q0 rest whole left n d o hf)
      simp [«ratio_chosen:ensures/6», pass, hc, hr, hold, Lynx.Term.true]
    · obtain ⟨P, Q, hc, hf⟩ := chosen_limited n d p q p0 q0 term rest whole Lm inv hq
      have hold := chosen_holds _ n d it en ed P Q (some Lm) hf.1 stop
        (near_limited P Q p q p0 q0 term rest whole n d _ hf)
      simp [«ratio_chosen:ensures/6», pass, hc, hr, hold, Lynx.Term.true]

end Elixir.Localize.Utils.MathLawsTest
