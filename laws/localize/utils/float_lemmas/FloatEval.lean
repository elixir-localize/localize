module

public import Elixir.Localize.Utils.FloatLawsTest
public import FloatMath
public import Lynx
import Lynx.Runner.Elab

@[expose] public section

/-!
What the translated `Localize.Utils.Float` computes, in the terms of `FloatMath`.
`valid_any` says `valid?/2` accepts a candidate only when it is a positive
coefficient and a place meeting the specification (`validB`), whatever the
candidate is. `search_spec` says the search from a place with no coefficient
inside above it returns such a decimal, by induction down to the place where a
coefficient is inside, and `interval_eval` reads the interval of a float's
fields. `exact_eval` and `spec_lower_gap_eval` decode a float in the law's
specification with `floatSegment_fields`.
-/

open Lynx
open Localize.FloatMath

set_option linter.unusedSimpArgs false

namespace Elixir.Localize.Utils.FloatLawsTest

def boolAtom (b : Bool) : Term := if b then .atom "true" else .atom "false"

def ordAtom : Ordering → Term
  | .lt => .atom "lt"
  | .eq => .atom "eq"
  | .gt => .atom "gt"

theorem isGE_decide (a b : Int) : (compare a b).isGE = decide (b ≤ a) := by
  by_cases h : a < b
  · rw [Int.compare_eq_lt.mpr h]; simp; omega
  · by_cases h2 : a = b
    · subst h2; rw [Int.compare_eq_eq.mpr rfl]; simp
    · rw [Int.compare_eq_gt.mpr (by omega)]; simp; omega

theorem sq_pow (b : Int) (n : Nat) : (b * b) ^ n = b ^ (2 * n) := by
  induction n with
  | zero => simp
  | succ n ih => rw [Int.pow_succ, ih, show 2 * (n + 1) = 2 * n + 1 + 1 by omega, Int.pow_succ, Int.pow_succ, Int.mul_assoc]

/-- `Kernel.integer_pow/3` multiplies the accumulator by the base raised to the exponent, squaring the base and halving the exponent at each step. -/
theorem integer_pow_eval (e : Nat) : ∀ b a : Int,
    Elixir.Kernel.«integer_pow/3» (.integer b) (.integer a) (.integer e) =
      .ok (.integer (if e = 0 then 1 else a * b ^ e)) := by
  induction e using Nat.strongRecOn with
  | _ e ih =>
    intro b a
    rw [Elixir.Kernel.«integer_pow/3».eq_def]
    rcases Nat.lt_or_ge e 2 with small | big
    · rcases (by omega : e = 0 ∨ e = 1) with rfl | rfl
      · simp
      · simp only [Erlang.erlang.«*/2», Int.pow_one, Int.mul_comm]; simp
    · generalize hn : (e : Int) = n
      split
      · rename_i heq; simp at heq; omega
      · rename_i heq; simp at heq; omega
      · have ih2 := ih (e / 2) (by omega)
        have hhalf : (e : Int) >>> 1 = ((e / 2 : Nat) : Int) := by
          rw [Int.shiftRight_eq_div_pow]; omega
        subst hn
        have band_eval : Erlang.erlang.«band/2» (.integer (e : Int)) (.integer 1) = .ok (.integer ((e % 2 : Nat) : Int)) := by
          simp [Erlang.erlang.«band/2», Nat.and_one_is_mod]
        have bsr_eval : Erlang.erlang.«bsr/2» (.integer (e : Int)) (.integer 1) = .ok (.integer ((e / 2 : Nat) : Int)) := by
          simp only [Erlang.erlang.«bsr/2»]; rw [hhalf]
        have ih3 : ∀ b a : Int, Elixir.Kernel.«integer_pow/3» (.integer b) (.integer a) (.integer ((e : Int) / 2)) =
            .ok (.integer (a * b ^ (e / 2))) := by
          intro b a
          have := ih2 b a
          have nz : ¬ e / 2 = 0 := by omega
          simp only [nz, ↓reduceIte] at this
          simpa using this
        have ne : e ≠ 0 := by omega
        rcases Nat.mod_two_eq_zero_or_one e with ev | od
        · have hm : (e : Int) % 2 = 0 := by omega
          simp [band_eval, bsr_eval, Erlang.erlang.«==/2», hm, ih3, ne, sq_pow]
          congr 2; omega
        · have hm : ¬ (e : Int) % 2 = 0 := by omega
          simp [band_eval, bsr_eval, Erlang.erlang.«==/2», hm, ih3, ne, sq_pow]
          rw [Int.mul_assoc, ← Int.pow_succ', show 2 * (e / 2) + 1 = e by omega]

theorem pow_eval (b : Int) (k : Nat) :
    Elixir.Integer.«pow/2» (.integer b) (.integer k) = .ok (.integer (b ^ k)) := by
  have hpow := integer_pow_eval k b 1
  have hk : (if k = 0 then (1 : Int) else 1 * b ^ k) = b ^ k := by split <;> simp_all
  rw [hk] at hpow
  have hnlt : ¬ compare (k : Int) 0 = .lt := fun h => by have := Int.compare_eq_lt.mp h; omega
  have hge : (compare (k : Int) 0).isGE = true := by rw [isGE_decide]; simp
  simp [Elixir.Integer.«pow/2», Elixir.Kernel.«**/2», Lynx.Except.andAlso, Erlang.erlang.«is_integer/1»,
    Erlang.erlang.«>=/2», Erlang.erlang.«</2», hge, hnlt, hpow]

theorem pos_compare (n : Int) : (Erlang.erlang.«>/2» (.integer n) (.integer 0)) = .ok (boolAtom (decide (0 < n))) := by
  by_cases h : 0 < n
  · have : compare n 0 = .gt := Int.compare_eq_gt.mpr h
    simp [Erlang.erlang.«>/2», boolAtom, h, this]
  · have : compare n 0 ≠ .gt := fun e => h (Int.compare_eq_gt.mp e)
    simp [Erlang.erlang.«>/2», boolAtom, h, this]

theorem code_power_eval (b n : Int) :
    Elixir.Localize.Utils.Float.«power/2» (.integer b) (.integer n) = .ok (.integer (pw b n)) := by
  unfold Elixir.Localize.Utils.Float.«power/2»
  by_cases h : 0 < n
  · obtain ⟨m, rfl⟩ := Int.eq_ofNat_of_zero_le (Int.le_of_lt h)
    simp only [pos_compare, boolAtom, h, decide_true, ↓reduceIte, Lynx.Except.guard_eq]
    rw [pw_of_pos b _ h, pow_eval]; simp
  · simp only [pos_compare, boolAtom, h, decide_false, Bool.false_eq_true, ↓reduceIte, Lynx.Except.guard_eq]
    rw [pw_nonpos b n (by omega)]; rfl

theorem spec_ten_eval (n : Int) : «ten_to/1» (.integer n) = .ok (.integer (pw 10 n)) := by
  unfold «ten_to/1»
  by_cases h : 0 < n
  · obtain ⟨m, rfl⟩ := Int.eq_ofNat_of_zero_le (Int.le_of_lt h)
    simp only [pos_compare, boolAtom, h, decide_true, ↓reduceIte, Lynx.Except.guard_eq]
    rw [pw_of_pos 10 _ h, pow_eval]; simp
  · simp only [pos_compare, boolAtom, h, decide_false, Bool.false_eq_true, ↓reduceIte, Lynx.Except.guard_eq]
    rw [pw_nonpos 10 n (by omega)]; rfl

theorem spec_two_eval (n : Int) : «two_to/1» (.integer n) = .ok (.integer (pw 2 n)) := by
  unfold «two_to/1»
  by_cases h : 0 < n
  · obtain ⟨m, rfl⟩ := Int.eq_ofNat_of_zero_le (Int.le_of_lt h)
    simp only [pos_compare, boolAtom, h, decide_true, ↓reduceIte, Lynx.Except.guard_eq]
    rw [pw_of_pos 2 _ h, pow_eval]; simp
  · simp only [pos_compare, boolAtom, h, decide_false, Bool.false_eq_true, ↓reduceIte, Lynx.Except.guard_eq]
    rw [pw_nonpos 2 n (by omega)]; rfl

def scaleTerm (k q : Int) : Term := .tuple ⟨[.integer (Nq k q), .integer (Dq k q)]⟩

theorem scale_eval (k q : Int) :
    Elixir.Localize.Utils.Float.«scale/2» (.integer k) (.integer q) = .ok (scaleTerm k q) := by
  simp [Elixir.Localize.Utils.Float.«scale/2», code_power_eval, Erlang.erlang.«-/1», Erlang.erlang.«*/2»,
    scaleTerm, Nq, Dq]

theorem order_atom (x y : Int) :
    (do
      let g ← Erlang.erlang.«>/2» (.integer x) (.integer y)
      match g with
      | Lynx.Term.atom "true" => pure (Lynx.Term.atom "gt")
      | Lynx.Term.atom "false" => do
        let g1 ← Erlang.erlang.«</2» (.integer x) (.integer y)
        match g1 with
        | Lynx.Term.atom "true" => pure (Lynx.Term.atom "lt")
        | Lynx.Term.atom "false" => pure (Lynx.Term.atom "eq")
        | u => Except.error (Lynx.Exception.error (Lynx.Term.tuple #[Lynx.Term.atom "case_clause", u]))
      | u => Except.error (Lynx.Exception.error (Lynx.Term.tuple #[Lynx.Term.atom "case_clause", u])) :
      Except Exception Term) = .ok (ordAtom (compare x y)) := by
  rcases Int.lt_trichotomy x y with h | h | h
  · have c1 : compare x y = .lt := Int.compare_eq_lt.mpr h
    simp [Erlang.erlang.«>/2», Erlang.erlang.«</2», c1, ordAtom]
  · subst h
    simp [Erlang.erlang.«>/2», Erlang.erlang.«</2», ordAtom]
  · have c1 : compare x y = .gt := Int.compare_eq_gt.mpr h
    simp [Erlang.erlang.«>/2», Erlang.erlang.«</2», c1, ordAtom]

theorem compare_eval (x b k q : Int) :
    Elixir.Localize.Utils.Float.«compare/3» (.integer x) (.integer b) (scaleTerm k q) =
      .ok (ordAtom (compare (x * Nq k q) (b * Dq k q))) := by
  simp only [Elixir.Localize.Utils.Float.«compare/3», scaleTerm, Erlang.erlang.«*/2»]
  exact order_atom _ _

theorem order_eval (x q b k : Int) :
    «order/4» (.integer x) (.integer q) (.integer b) (.integer k) =
      .ok (ordAtom (compare (x * Nq k q) (b * Dq k q))) := by
  simp only [«order/4», spec_ten_eval, spec_two_eval, Erlang.erlang.«*/2», Erlang.erlang.«-/1»,
    Except.bind, bind, pure, Except.pure]
  rw [Nq, Dq, Int.mul_assoc, Int.mul_assoc]
  exact order_atom _ _

theorem andAlso_bool (a b : Bool) (badbool : Bool) :
    Lynx.Except.andAlso (.ok (boolAtom a)) (.ok (boolAtom b)) badbool = .ok (boolAtom (a && b)) := by
  cases a <;> cases b <;> rfl

theorem andAlso_bool_left (a : Bool) (r : Except Exception Term) (badbool : Bool) :
    Lynx.Except.andAlso (.ok (boolAtom a)) r badbool = if a then r else .ok (boolAtom false) := by
  cases a <;> rfl

theorem orElse_bool (a b : Bool) (badbool : Bool) :
    Lynx.Except.orElse (.ok (boolAtom a)) (.ok (boolAtom b)) badbool = .ok (boolAtom (a || b)) := by
  cases a <;> cases b <;> rfl

theorem not_bool (a : Bool) : Erlang.erlang.«not/1» (boolAtom a) = .ok (boolAtom (!a)) := by
  cases a <;> rfl

theorem above_eval (o : Ordering) (incl : Bool) :
    Elixir.Localize.Utils.Float.«above?/2» (ordAtom o) (boolAtom incl) = .ok (boolAtom (above o incl)) := by
  cases o <;> cases incl <;> rfl

theorem below_eval (o : Ordering) (incl : Bool) :
    Elixir.Localize.Utils.Float.«below?/2» (ordAtom o) (boolAtom incl) = .ok (boolAtom (below o incl)) := by
  cases o <;> cases incl <;> rfl

def ivTerm (s k L H : Int) (incl : Bool) : Term :=
  .tuple ⟨[.integer s, .integer k, .integer L, .integer H, boolAtom incl]⟩

def insB (N D L H : Int) (incl : Bool) (c : Int) : Bool :=
  above (compare (c * N) (L * D)) incl && below (compare (c * N) (H * D)) incl

theorem insB_iff (N D L H : Int) (incl : Bool) (c : Int) :
    insB N D L H incl c = true ↔ Ins N D L H incl c := by
  unfold insB Ins
  rw [Bool.and_eq_true, above_iff, below_iff]

theorem inside_eval (s k L H : Int) (incl : Bool) (c k' q : Int) :
    Elixir.Localize.Utils.Float.«inside?/3» (ivTerm s k L H incl) (.integer c) (scaleTerm k' q) =
      .ok (boolAtom (insB (Nq k' q) (Dq k' q) L H incl c)) := by
  simp only [Elixir.Localize.Utils.Float.«inside?/3», ivTerm, compare_eval, above_eval, below_eval,
    Except.bind, bind, pure, Except.pure, andAlso_bool, insB]

def prefB (o target : Ordering) (c : Int) : Bool := o == target || (o == .eq && c.tmod 2 == 0)

theorem preferred_eval (o target : Ordering) (c : Int) :
    Elixir.Localize.Utils.Float.«preferred?/3» (ordAtom o) (ordAtom target) (.integer c) =
      .ok (boolAtom (prefB o target c)) := by
  cases o <;> cases target <;>
    simp [Elixir.Localize.Utils.Float.«preferred?/3», ordAtom, prefB, boolAtom, Erlang.erlang.«=:=/2»,
      Erlang.erlang.«rem/2», Erlang.erlang.«==/2»] <;> split <;> simp_all

theorem guard_bool (b : Bool) (body next : Unit → Except Exception Term) :
    Lynx.Except.guard (Except.ok (Lynx.Term.isMember (boolAtom b) [Lynx.Term.atom "false", Lynx.Term.atom "nil"]))
      body next = if b then next () else body () := by
  cases b <;> simp [boolAtom, Lynx.Term.isMember, Lynx.Except.guard_eq, Lynx.Term.equal, Term.compare]

def aboveB (N D s L H : Int) (incl : Bool) (c : Int) : Bool :=
  !insB N D L H incl (c + 1) || prefB (compare ((2 * c + 1) * N) (8 * s * D)) .gt c

def belowB (N D s L H : Int) (incl : Bool) (c : Int) : Bool :=
  !insB N D L H incl (c - 1) || prefB (compare ((2 * c - 1) * N) (8 * s * D)) .lt c

theorem nearest_above_eval (s k L H : Int) (incl : Bool) (c k' q : Int) :
    Elixir.Localize.Utils.Float.«nearest_above?/3» (ivTerm s k L H incl) (.integer c) (scaleTerm k' q) =
      .ok (boolAtom (aboveB (Nq k' q) (Dq k' q) s L H incl c)) := by
  have h := inside_eval s k L H incl (c + 1) k' q
  unfold ivTerm at h
  simp only [Elixir.Localize.Utils.Float.«nearest_above?/3», ivTerm, Erlang.erlang.«+/2», Erlang.erlang.«*/2»,
    Except.bind, bind, pure, Except.pure, h]
  rw [guard_bool]
  unfold aboveB
  cases hb : insB (Nq k' q) (Dq k' q) L H incl (c + 1)
  · simp [boolAtom]
  · simp only [↓reduceIte, Bool.not_true, Bool.false_or]
    rw [compare_eval]
    exact preferred_eval _ .gt c

theorem nearest_below_eval (s k L H : Int) (incl : Bool) (c k' q : Int) :
    Elixir.Localize.Utils.Float.«nearest_below?/3» (ivTerm s k L H incl) (.integer c) (scaleTerm k' q) =
      .ok (boolAtom (belowB (Nq k' q) (Dq k' q) s L H incl c)) := by
  have h := inside_eval s k L H incl (c - 1) k' q
  unfold ivTerm at h
  simp only [Elixir.Localize.Utils.Float.«nearest_below?/3», ivTerm, Erlang.erlang.«-/2», Erlang.erlang.«*/2»,
    Except.bind, bind, pure, Except.pure, h]
  rw [guard_bool]
  unfold belowB
  cases hb : insB (Nq k' q) (Dq k' q) L H incl (c - 1)
  · simp [boolAtom]
  · simp only [↓reduceIte, Bool.not_true, Bool.false_or]
    rw [compare_eval]
    exact preferred_eval _ .lt c

def validB (s k L H : Int) (incl : Bool) (c q : Int) : Bool :=
  insB (Nq k q) (Dq k q) L H incl c && !insB (Nq k (q + 1)) (Dq k (q + 1)) L H incl (c.tdiv 10) &&
    !insB (Nq k (q + 1)) (Dq k (q + 1)) L H incl (c.tdiv 10 + 1) &&
    aboveB (Nq k q) (Dq k q) s L H incl c && belowB (Nq k q) (Dq k q) s L H incl c

theorem valid_eval (s k L H : Int) (incl : Bool) (c q : Int) (hc : 0 < c) :
    Elixir.Localize.Utils.Float.«valid?/2» (ivTerm s k L H incl) (.tuple #[.integer c, .integer q]) =
      .ok (boolAtom (validB s k L H incl c q)) := by
  have i1 := inside_eval s k L H incl c k q
  have i2 := inside_eval s k L H incl (c.tdiv 10) k (q + 1)
  have i3 := inside_eval s k L H incl (c.tdiv 10 + 1) k (q + 1)
  have na := nearest_above_eval s k L H incl c k q
  have nb := nearest_below_eval s k L H incl c k q
  unfold ivTerm at i1 i2 i3 na nb
  have hgt : Erlang.erlang.«>/2» (.integer c) (.integer 0) = .ok (.atom "true") := by
    rw [pos_compare]; simp [boolAtom, hc]
  simp only [Elixir.Localize.Utils.Float.«valid?/2», ivTerm, Erlang.erlang.«is_integer/1», hgt,
    Lynx.Except.andAlso_true, Lynx.Except.guard_eq, scale_eval, Erlang.erlang.«+/2», Erlang.erlang.«div/2»,
    Except.bind, bind, pure, Except.pure, i1, i2, i3, na, nb, not_bool]
  simp only [show (10 : Int) ≠ 0 by decide, ↓reduceIte, i2, i3, Lynx.Term.true, Lynx.Except.andAlso_true,
    Lynx.Except.tryWith, not_bool, andAlso_bool]
  simp only [validB]

theorem is_integer_bool (t : Term) : ∃ b, Erlang.erlang.«is_integer/1» t = .ok (boolAtom b) ∧
    (b = true → ∃ n, t = .integer n) := by
  cases t <;> simp [Erlang.erlang.«is_integer/1», boolAtom]

theorem valid_any (s k L H : Int) (incl : Bool) (t : Term) :
    ∃ b, Elixir.Localize.Utils.Float.«valid?/2» (ivTerm s k L H incl) t = .ok (boolAtom b) ∧
      (b = true → ∃ c q, t = .tuple ⟨[.integer c, .integer q]⟩ ∧ 0 < c ∧ validB s k L H incl c q = true) := by
  by_cases shape : ∃ c q, t = .tuple ⟨[.integer c, .integer q]⟩ ∧ 0 < c
  · obtain ⟨c, q, rfl, hc⟩ := shape
    exact ⟨_, valid_eval s k L H incl c q hc, fun h => ⟨c, q, rfl, hc, h⟩⟩
  · refine ⟨false, ?_, by simp⟩
    cases t
    case tuple arr =>
      obtain ⟨l⟩ := arr
      match l with
      | [x, y] =>
        cases x
        case integer c =>
          cases y
          case integer q =>
            have hc : ¬ 0 < c := fun h => shape ⟨c, q, rfl, h⟩
            have hgt : Erlang.erlang.«>/2» (.integer c) (.integer 0) = .ok (.atom "false") := by
              rw [pos_compare]; simp [boolAtom, hc]
            simp [Elixir.Localize.Utils.Float.«valid?/2», ivTerm, boolAtom, Erlang.erlang.«is_integer/1», hgt,
              Lynx.Except.tryWith]
          all_goals simp [Elixir.Localize.Utils.Float.«valid?/2», ivTerm, boolAtom, Erlang.erlang.«is_integer/1»,
              Lynx.Except.tryWith]
        all_goals simp [Elixir.Localize.Utils.Float.«valid?/2», ivTerm, boolAtom, Erlang.erlang.«is_integer/1»,
            Lynx.Except.tryWith]
      | [] => simp [Elixir.Localize.Utils.Float.«valid?/2», ivTerm, boolAtom]
      | [_] => simp [Elixir.Localize.Utils.Float.«valid?/2», ivTerm, boolAtom]
      | _ :: _ :: _ :: _ => simp [Elixir.Localize.Utils.Float.«valid?/2», ivTerm, boolAtom]
    all_goals simp [Elixir.Localize.Utils.Float.«valid?/2», ivTerm, boolAtom]

theorem lowest_eval (a n : Int) (incl : Bool) (hn : n ≠ 0) :
    Elixir.Localize.Utils.Float.«lowest/3» (.integer a) (.integer n) (boolAtom incl) =
      .ok (.integer (lowest a n incl)) := by
  cases incl <;> simp [Elixir.Localize.Utils.Float.«lowest/3», boolAtom, lowest, Erlang.erlang.«div/2»,
    Erlang.erlang.«+/2», Erlang.erlang.«-/2», hn]

theorem highest_eval (b n : Int) (incl : Bool) (hn : n ≠ 0) :
    Elixir.Localize.Utils.Float.«highest/3» (.integer b) (.integer n) (boolAtom incl) =
      .ok (.integer (highest b n incl)) := by
  cases incl <;> simp [Elixir.Localize.Utils.Float.«highest/3», boolAtom, highest, Erlang.erlang.«div/2»,
    Erlang.erlang.«-/2», hn]

theorem lt_eval (x y : Int) : Erlang.erlang.«</2» (.integer x) (.integer y) = .ok (boolAtom (decide (x < y))) := by
  by_cases h : x < y
  · have : compare x y = .lt := Int.compare_eq_lt.mpr h
    simp [Erlang.erlang.«</2», boolAtom, h, this]
  · have : compare x y ≠ .lt := fun e => h (Int.compare_eq_lt.mp e)
    simp [Erlang.erlang.«</2», boolAtom, h, this]

theorem gt_eval (x y : Int) : Erlang.erlang.«>/2» (.integer x) (.integer y) = .ok (boolAtom (decide (y < x))) := by
  by_cases h : y < x
  · have : compare x y = .gt := Int.compare_eq_gt.mpr h
    simp [Erlang.erlang.«>/2», boolAtom, h, this]
  · have : compare x y ≠ .gt := fun e => h (Int.compare_eq_gt.mp e)
    simp [Erlang.erlang.«>/2», boolAtom, h, this]

theorem rounded_eval (w n : Int) (hn : n ≠ 0) :
    Elixir.Localize.Utils.Float.«rounded/2» (.integer w) (.integer n) = .ok (.integer (rounded w n)) := by
  simp only [Elixir.Localize.Utils.Float.«rounded/2», Erlang.erlang.«div/2», Erlang.erlang.«rem/2», hn,
    ↓reduceIte, Erlang.erlang.«*/2», Except.bind, bind, pure, Except.pure, lt_eval, gt_eval, rounded]
  by_cases h1 : 2 * w.tmod n < n
  · simp [boolAtom, h1]
  · by_cases h2 : n < 2 * w.tmod n
    · simp [boolAtom, h1, h2, Erlang.erlang.«+/2»]
    · by_cases h3 : (w.tdiv n).tmod 2 = 0
      · simp [boolAtom, h1, h2, h3, Erlang.erlang.«==/2», Erlang.erlang.«rem/2»]
      · simp [boolAtom, h1, h2, h3, Erlang.erlang.«==/2», Erlang.erlang.«rem/2», Erlang.erlang.«+/2»]

theorem closest_eval (s k L H : Int) (incl : Bool) (q : Int) :
    Elixir.Localize.Utils.Float.«closest/2» (ivTerm s k L H incl) (.integer q) =
      .ok (.integer (clamp (rounded (4 * s * Dq k q) (Nq k q)) (lowest (L * Dq k q) (Nq k q) incl)
        (highest (H * Dq k q) (Nq k q) incl))) := by
  have hn : Nq k q ≠ 0 := Int.ne_of_gt (Nq_pos k q)
  simp only [Elixir.Localize.Utils.Float.«closest/2», ivTerm, scale_eval, scaleTerm, Erlang.erlang.«*/2»,
    Except.bind, bind, pure, Except.pure, lowest_eval _ _ _ hn, highest_eval _ _ _ hn, rounded_eval _ _ hn,
    lt_eval, gt_eval, clamp]
  by_cases h1 : rounded (4 * s * Dq k q) (Nq k q) < lowest (L * Dq k q) (Nq k q) incl
  · simp [boolAtom, h1]
  · by_cases h2 : highest (H * Dq k q) (Nq k q) incl < rounded (4 * s * Dq k q) (Nq k q)
    · simp [boolAtom, h1, h2]
    · simp [boolAtom, h1, h2]

theorem prefB_of_Pref {o t : Ordering} {c : Int} (hc : 0 < c) (h : Pref o t c) : prefB o t c = true := by
  unfold Pref at h; unfold prefB
  rw [Int.tmod_eq_emod_of_nonneg (by omega)]
  rcases h with h | ⟨h1, h2⟩
  · simp [h]
  · simp [h1, h2]

theorem validB_of_Valid {s k L H : Int} {incl : Bool} {c q : Int}
    (h : Valid (Nq k q) (Dq k q) (Nq k (q + 1)) (Dq k (q + 1)) s L H incl c) :
    validB s k L H incl c q = true := by
  obtain ⟨hc, hin, h1, h2, ha, hb⟩ := h
  have hdiv : c.tdiv 10 = c / 10 := Int.tdiv_eq_ediv_of_nonneg (by omega)
  unfold validB aboveB belowB
  rw [hdiv]
  have e1 : insB (Nq k q) (Dq k q) L H incl c = true := (insB_iff _ _ _ _ _ _).mpr hin
  have e2 : insB (Nq k (q + 1)) (Dq k (q + 1)) L H incl (c / 10) = false := by
    cases e : insB (Nq k (q + 1)) (Dq k (q + 1)) L H incl (c / 10)
    · rfl
    · exact absurd ((insB_iff _ _ _ _ _ _).mp e) h1
  have e3 : insB (Nq k (q + 1)) (Dq k (q + 1)) L H incl (c / 10 + 1) = false := by
    cases e : insB (Nq k (q + 1)) (Dq k (q + 1)) L H incl (c / 10 + 1)
    · rfl
    · exact absurd ((insB_iff _ _ _ _ _ _).mp e) h2
  have e4 : (!insB (Nq k q) (Dq k q) L H incl (c + 1) ||
      prefB (compare ((2 * c + 1) * Nq k q) (8 * s * Dq k q)) .gt c) = true := by
    cases e : insB (Nq k q) (Dq k q) L H incl (c + 1)
    · rfl
    · simp only [Bool.not_true, Bool.false_or]
      exact prefB_of_Pref hc (ha ((insB_iff _ _ _ _ _ _).mp e))
  have e5 : (!insB (Nq k q) (Dq k q) L H incl (c - 1) ||
      prefB (compare ((2 * c - 1) * Nq k q) (8 * s * Dq k q)) .lt c) = true := by
    cases e : insB (Nq k q) (Dq k q) L H incl (c - 1)
    · rfl
    · simp only [Bool.not_true, Bool.false_or]
      exact prefB_of_Pref hc (hb ((insB_iff _ _ _ _ _ _).mp e))
  rw [e1, e2, e3, e4, e5]; rfl

theorem top_eval (s k L H : Int) (incl : Bool) :
    Elixir.Localize.Utils.Float.«top/1» (ivTerm s k L H incl) = .ok (.integer (topPlace k)) := by
  unfold Elixir.Localize.Utils.Float.«top/1» ivTerm topPlace
  by_cases hk : 0 ≤ k
  · have : Erlang.erlang.«>=/2» (.integer k) (.integer 0) = .ok (.atom "true") := by
      simp [Erlang.erlang.«>=/2», isGE_decide, hk]
    simp [this, hk, Erlang.erlang.«+/2», Erlang.erlang.«div/2»]
  · have : Erlang.erlang.«>=/2» (.integer k) (.integer 0) = .ok (.atom "false") := by
      simp [Erlang.erlang.«>=/2», isGE_decide, hk]
    simp [this, hk]

def closestC (s k L H : Int) (incl : Bool) (q : Int) : Int :=
  clamp (rounded (4 * s * Dq k q) (Nq k q)) (lowest (L * Dq k q) (Nq k q) incl) (highest (H * Dq k q) (Nq k q) incl)

theorem search_step (s k L H : Int) (incl : Bool) (q : Int) :
    ∃ b, Elixir.Localize.Utils.Float.«valid?/2» (ivTerm s k L H incl)
        (.tuple #[.integer (closestC s k L H incl q), .integer q]) = .ok (boolAtom b) ∧
      (b = true → 0 < closestC s k L H incl q ∧ validB s k L H incl (closestC s k L H incl q) q = true) ∧
      Elixir.Localize.Utils.Float.«search/2» (ivTerm s k L H incl) (.integer q) =
        if b then .ok (.tuple #[.integer (closestC s k L H incl q), .integer q])
        else Elixir.Localize.Utils.Float.«search/2» (ivTerm s k L H incl) (.integer (q - 1)) := by
  obtain ⟨b, hb, hv⟩ := valid_any s k L H incl (.tuple #[.integer (closestC s k L H incl q), .integer q])
  refine ⟨b, hb, ?_, ?_⟩
  · intro bt
    obtain ⟨c, q', he, cpos, cv⟩ := hv bt
    have he' : (#[Term.integer (closestC s k L H incl q), Term.integer q] : Array Term) =
        ⟨[.integer c, .integer q']⟩ := Term.tuple.inj he
    have h2 : [Term.integer (closestC s k L H incl q), Term.integer q] = [.integer c, .integer q'] :=
      congrArg Array.toList he'
    simp only [List.cons.injEq, Term.integer.injEq, and_true] at h2
    obtain ⟨rfl, rfl⟩ := h2
    exact ⟨cpos, cv⟩
  · unfold closestC at hb ⊢
    rw [Elixir.Localize.Utils.Float.«search/2».eq_def]
    simp only [closest_eval, Except.bind, bind, pure, Except.pure, hb, guard_bool, Erlang.erlang.«-/2»]

/-- From a place with no coefficient inside at the place above it, at or
above the bottom place, the search returns a coefficient the check accepts. -/
theorem search_spec (s k L H : Int) (incl : Bool) (hs : 0 ≤ s) (hL : 0 < L) (hH : 1 ≤ H)
    (bottom : ∃ c, Ins (Nq k (bottomPlace k)) (Dq k (bottomPlace k)) L H incl c) :
    ∀ n : Nat, ∀ q : Int, q = bottomPlace k + n →
      (∀ c, ¬ Ins (Nq k (q + 1)) (Dq k (q + 1)) L H incl c) →
      ∃ c q', Elixir.Localize.Utils.Float.«search/2» (ivTerm s k L H incl) (.integer q) =
          .ok (.tuple #[.integer c, .integer q']) ∧ 0 < c ∧ validB s k L H incl c q' = true := by
  have accepts : ∀ q, (∃ c, Ins (Nq k q) (Dq k q) L H incl c) →
      (∀ c, ¬ Ins (Nq k (q + 1)) (Dq k (q + 1)) L H incl c) →
      0 < closestC s k L H incl q ∧ validB s k L H incl (closestC s k L H incl q) q = true := by
    intro q has none
    have v := closest_valid incl (Nq_pos k q) (Dq_pos k q) hL hH hs has none
    exact ⟨v.1, validB_of_Valid v⟩
  intro n
  induction n with
  | zero =>
    intro q hq none
    simp only [Int.natCast_zero, Int.add_zero] at hq
    subst hq
    obtain ⟨b, hb, hv, step⟩ := search_step s k L H incl (bottomPlace k)
    obtain ⟨cpos, cvalid⟩ := accepts _ bottom none
    rw [valid_eval s k L H incl _ _ cpos, cvalid] at hb
    have : b = true := by
      cases b
      · simp [boolAtom] at hb
      · rfl
    subst this
    exact ⟨_, _, by rw [step]; rfl, cpos, cvalid⟩
  | succ n ih =>
    intro q hq none
    obtain ⟨b, hb, hv, step⟩ := search_step s k L H incl q
    cases b
    · have none' : ∀ c, ¬ Ins (Nq k (q - 1 + 1)) (Dq k (q - 1 + 1)) L H incl c := by
        rw [Int.sub_add_cancel]
        intro c hcin
        obtain ⟨cpos, cvalid⟩ := accepts q ⟨c, hcin⟩ none
        rw [valid_eval s k L H incl _ _ cpos, cvalid] at hb
        simp [boolAtom] at hb
      rw [step]
      exact ih (q - 1) (by omega) none'
    · obtain ⟨cpos, cvalid⟩ := hv rfl
      exact ⟨_, _, by rw [step]; rfl, cpos, cvalid⟩

def sigOf (x f : Int) : Int := if x = 0 then f else 4503599627370496 + f
def kOf (x : Int) : Int := if x = 0 then -1076 else x - 1077
def gOf (x f : Int) : Int := if f = 0 ∧ 1 < x then 1 else 2
def evenOf (f : Int) : Bool := decide (f.tmod 2 = 0)

theorem ite_bool (p : Prop) [Decidable p] :
    (if p then Term.atom "true" else Term.atom "false") = boolAtom (decide p) := by
  by_cases h : p <;> simp [h, boolAtom]

theorem lower_gap_eval (x f : Int) :
    Elixir.Localize.Utils.Float.«lower_gap/2» (.integer x) (.integer f) = .ok (.integer (gOf x f)) := by
  unfold Elixir.Localize.Utils.Float.«lower_gap/2» gOf
  by_cases hf : f = 0
  · subst hf
    simp only [gt_eval]
    by_cases hx : 1 < x
    · simp [boolAtom, hx, Lynx.Except.guard_eq, Lynx.Term.isMember]
    · simp [boolAtom, hx, Lynx.Except.guard_eq, Lynx.Term.isMember]
  · simp [hf]

theorem interval_eval (x f : Int) :
    Elixir.Localize.Utils.Float.«interval/2» (.integer x) (.integer f) =
      .ok (ivTerm (sigOf x f) (kOf x) (4 * sigOf x f - gOf x f) (4 * sigOf x f + 2) (evenOf f)) := by
  unfold Elixir.Localize.Utils.Float.«interval/2»
  by_cases hx : x = 0
  · subst hx
    simp [ivTerm, sigOf, kOf, gOf, evenOf, Erlang.erlang.«*/2», Erlang.erlang.«-/2», Erlang.erlang.«+/2»,
      Erlang.erlang.«rem/2», Erlang.erlang.«==/2», ite_bool]
  · simp [ivTerm, sigOf, kOf, evenOf, hx, Erlang.erlang.«*/2», Erlang.erlang.«-/2», Erlang.erlang.«+/2»,
      Erlang.erlang.«rem/2», Erlang.erlang.«==/2», ite_bool, lower_gap_eval]

def lastOf (x : Int) : Int := if x = 0 then -1074 else x - 1075
def signBit (v : Term.FiniteFloat) : Int := if v.negative then 1 else 0

theorem exact_eval (v : Term.FiniteFloat) :
    «exact/1» (.float v) = .ok (.tuple #[.integer (1 - 2 * signBit v), .integer (sigOf v.exponent.val v.fraction.val),
      .integer (lastOf v.exponent.val)]) := by
  obtain ⟨encoded, built, sign, exponent, fraction⟩ := Lynx.Term.Bitstring.floatSegment_fields v
  have empty : Lynx.Term.Bitstring.matchEnd (Lynx.Term.Bitstring.ofBits []) = true := rfl
  by_cases hx : (v.exponent.val : Int) = 0
  · simp [«exact/1», built, sign, exponent, fraction, empty, «significand/2», «last_place/1»,
      Erlang.erlang.«*/2», Erlang.erlang.«-/2», sigOf, lastOf, signBit, hx]
  · have hx' : v.exponent.val ≠ 0 := by omega
    simp [«exact/1», built, sign, exponent, fraction, empty, «significand/2», «last_place/1»,
      Erlang.erlang.«*/2», Erlang.erlang.«-/2», Erlang.erlang.«+/2», sigOf, lastOf, signBit, hx, hx']

theorem spec_lower_gap_eval (v : Term.FiniteFloat) :
    «lower_gap/1» (.float v) = .ok (.integer (gOf v.exponent.val v.fraction.val)) := by
  obtain ⟨encoded, built, sign, exponent, fraction⟩ := Lynx.Term.Bitstring.floatSegment_fields v
  have empty : Lynx.Term.Bitstring.matchEnd (Lynx.Term.Bitstring.ofBits []) = true := rfl
  by_cases hf : v.fraction.val = 0 <;> by_cases hx : (1 : Int) < v.exponent.val
  · have hx' : compare (v.exponent.val : Int) 1 = .gt := Int.compare_eq_gt.mpr hx
    simp [«lower_gap/1», built, sign, exponent, fraction, empty, Erlang.erlang.«==/2», Erlang.erlang.«>/2»,
      gOf, hf, hx, hx']
  · have hx' : compare (v.exponent.val : Int) 1 ≠ .gt := fun e => hx (Int.compare_eq_gt.mp e)
    simp [«lower_gap/1», built, sign, exponent, fraction, empty, Erlang.erlang.«==/2», Erlang.erlang.«>/2»,
      gOf, hf, hx, hx']
  · simp [«lower_gap/1», built, sign, exponent, fraction, empty, Erlang.erlang.«==/2», gOf, hf]
  · simp [«lower_gap/1», built, sign, exponent, fraction, empty, Erlang.erlang.«==/2», gOf, hf]

end Elixir.Localize.Utils.FloatLawsTest
