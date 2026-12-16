module

public import Elixir.Localize.Collation.NumericLawsTest

@[expose] public section

/-!
Lemmas for `runs_compare_by_value/4` in the group "digit runs" of
`Localize.Collation.NumericLawsTest`. `strip_leading_zeros/1` is `stripM`
(`strip_eval`), and a run of at most 254 significant digits is one segment
(`segment_eval`, `digit_elements_eval`). On options whose strength is
primary, numeric and without a case level, `levels/2` is the wide primary
level alone (`options_decode`, `levels_eval`), so a run writes the lead's
two words, then 0 and the digit count, then 0 and each digit plus one
(`runWords`, `primary_words_eval`). Those words compare by count and then
digit by digit (`compareLex_runWords`), and a stripped run's value compares
the same way, since it lies in `[10 ^ (n - 1), 10 ^ n)` when it has `n > 1`
digits (`val_lower`, `val_bounds`, `val_compare_runs`). The rest evaluates
the law's helpers on the decoded arguments (`runs_compare_holds`).
-/

open Lynx

namespace Elixir.Localize.Collation.NumericLawsTest

def intList : List Int → Term
  | [] => .nil
  | word :: words => .cons (.integer word) (intList words)

def termList : List Term → Term
  | [] => .nil
  | t :: ts => .cons t (termList ts)

/-- The element `numeric_weight/1` builds. -/
def numW (weight : Int) : Term :=
  .tuple #[.integer 0, .integer 0, .integer 0, .atom "false", .integer 0, .integer weight, .integer 0, .integer 0]

def stripM : List Int → List Int
  | [0] => [0]
  | 0 :: rest => stripM rest
  | digits => digits

theorem stripM_ne (d : Int) (ds : List Int) (h : d ≠ 0) : stripM (d :: ds) = d :: ds := by
  unfold stripM
  split <;> simp_all

open Elixir.Localize.Collation.Numeric in
theorem strip_eval (digits : List Int) :
    «strip_leading_zeros/1» (intList digits) = .ok (intList (stripM digits)) := by
  induction digits with
  | nil => rw [«strip_leading_zeros/1».eq_def]; simp [intList, stripM]
  | cons d ds ih =>
    by_cases z : d = 0
    · subst z
      cases ds with
      | nil => rw [«strip_leading_zeros/1».eq_def]; simp [intList, stripM]
      | cons e es =>
        rw [«strip_leading_zeros/1».eq_def]
        simp only [intList] at ih ⊢
        simp [ih, stripM]
    · rw [«strip_leading_zeros/1».eq_def]
      simp [intList, z, stripM_ne d ds z]

theorem numeric_weight_eval (x : Int) :
    Elixir.Localize.Collation.Element.«numeric_weight/1» (.integer x) = .ok (numW x) := rfl

def digitWeights (digits : List Int) : Term := termList (digits.map fun d => numW (d + 1))

open Elixir.Localize.Collation.Numeric in
theorem segment_eval (digits : List Int) (left : Int) (h : (digits.length : Int) ≤ left) :
    «segment_digits/2» (intList digits) (.integer left) =
      .ok (.tuple #[digitWeights digits, .integer digits.length, .nil]) := by
  induction digits generalizing left with
  | nil => rw [«segment_digits/2».eq_def]; simp [intList, digitWeights, termList]
  | cons d ds ih =>
    simp only [List.length_cons] at h
    rw [«segment_digits/2».eq_def]
    have pos : 0 < left := by omega
    simp [intList, Erlang.erlang.«>/2», Int.compare_eq_gt.mpr pos, ih (left - 1) (by omega),
      numeric_weight_eval, digitWeights, termList]

/-- The run's elements, when its significant digits fit one segment. -/
def runElements (lead : Term) (digits : List Int) : Term :=
  .cons lead (.cons (numW (stripM digits).length) (digitWeights (stripM digits)))

open Elixir.Localize.Collation.Numeric in
theorem digit_elements_eval (digits : List Int) (lead : Term) (h : (stripM digits).length ≤ 254) :
    «digit_elements/2» (intList digits) lead = .ok (runElements lead digits) := by
  rw [«digit_elements/2».eq_def]
  simp [strip_eval, segment_eval (stripM digits) 254 (by omega), numeric_weight_eval, runElements]

def pair (element : Term) : Term := .tuple #[element, .integer 0]

theorem processed_eval (elements : List Term) :
    «processed/1» (termList elements) = .ok (termList (elements.map pair)) := by
  induction elements with
  | nil => rw [«processed/1».eq_def]; simp [termList]
  | cons e es ih =>
    rw [«processed/1».eq_def]
    simp [termList, ih, pair]

open Elixir.Localize.Collation.SortKey in
theorem weights_words (weights : List Int) (pos : ∀ x ∈ weights, 0 < x) :
    «primary_words/2» (termList (weights.map fun x => pair (numW x))) (.atom "true") =
      .ok (intList (weights.flatMap fun x => [0, x])) := by
  induction weights with
  | nil => rw [«primary_words/2».eq_def]; simp [termList, intList]
  | cons x xs ih =>
    have hx : 0 < x := pos x (by simp)
    have ih' := ih (fun y m => pos y (by simp [m]))
    rw [List.map_cons, termList]
    generalize termList (xs.map fun x => pair (numW x)) = rest at ih' ⊢
    rw [«primary_words/2».eq_def]
    simp [pair, numW, ih', «weight_words/4», Erlang.erlang.«element/2»,
      Elixir.Localize.Collation.Element.«subweights/1», Elixir.Localize.Collation.Element.«primary/1»,
      Erlang.erlang.«>/2», Int.compare_eq_gt.mpr hx, intList]

/-- The element `numeric_lead/1` builds for a first digit primary `p`. -/
def leadT (p : Int) : Term :=
  .tuple #[.integer (p - 1), .integer 32, .integer 2, .atom "false", .integer 0, .integer 65535,
    .integer 65535, .integer 65535]

theorem numeric_lead_eval (p : Int) :
    Elixir.Localize.Collation.Element.«numeric_lead/1» (.integer p) = .ok (leadT p) := by
  simp [Elixir.Localize.Collation.Element.«numeric_lead/1», leadT]

open Elixir.Localize.Collation.SortKey in
theorem lead_words (p : Int) (weights : List Int) (pos : ∀ x ∈ weights, 0 < x) :
    «primary_words/2» (termList (pair (leadT p) :: weights.map fun x => pair (numW x))) (.atom "true") =
      .ok (intList ((p - 1) :: 65535 :: weights.flatMap fun x => [0, x])) := by
  have tail := weights_words weights pos
  rw [termList]
  generalize termList (weights.map fun x => pair (numW x)) = rest at tail ⊢
  rw [«primary_words/2».eq_def]
  simp [pair, leadT, tail, «weight_words/4», Erlang.erlang.«element/2»,
    Elixir.Localize.Collation.Element.«subweights/1», Elixir.Localize.Collation.Element.«primary/1»,
    Erlang.erlang.«>/2», Int.compare_eq_gt, intList]

/-- The value a map's entries hold for a key, as `getMapKeys` looks it up. -/
def look (entries : List (Term × Term)) (key : Term) : Option Term :=
  (entries.find? fun entry =>
    decide (Term.compareExact (Term.fuel key entry.1) key entry.1 = .eq)).map Prod.snd

open Elixir.Localize.Collation.SortKey in
theorem levels_eval (entries : List (Term × Term))
    (struct : look entries (.atom "__struct__") = some (.atom "Elixir.Localize.Collation.Options"))
    (strength : look entries (.atom "strength") = some (.atom "primary"))
    (numeric : look entries (.atom "numeric") = some (.atom "true"))
    (caseLevel : look entries (.atom "case_level") = some (.atom "false")) (elements : Term) :
    «levels/2» elements (.map entries) =
      («primary_words/2» elements (.atom "true") >>= fun words => .ok (.cons words .nil)) := by
  simp only [look] at struct strength numeric caseLevel
  simp [«levels/2», «wide?/1», Term.getMapKeys, struct, strength, numeric, caseLevel]

theorem options_decode (options : Term) (h : «primary_numeric?/1» options = .ok (.atom "true")) :
    ∃ entries, options = .map entries ∧
      look entries (.atom "__struct__") = some (.atom "Elixir.Localize.Collation.Options") ∧
      look entries (.atom "strength") = some (.atom "primary") ∧
      look entries (.atom "numeric") = some (.atom "true") ∧
      look entries (.atom "case_level") = some (.atom "false") := by
  cases options
  case map entries =>
    refine ⟨entries, rfl, ?_⟩
    simp only [«primary_numeric?/1», Term.getMapKeys] at h
    split at h
    · rename_i heq
      cases hS : look entries (.atom "__struct__") <;> cases hC : look entries (.atom "case_level") <;>
        cases hN : look entries (.atom "numeric") <;> cases hT : look entries (.atom "strength") <;>
        simp only [look] at hS hC hN hT <;> simp [hS, hC, hN, hT] at heq
      obtain ⟨rfl, rfl, rfl, rfl⟩ := heq
      simp
    · simp at h
  all_goals simp [«primary_numeric?/1», Term.getMapKeys] at h

theorem stripM_mem (digits : List Int) : ∀ x ∈ stripM digits, x ∈ digits := by
  induction digits with
  | nil => simp [stripM]
  | cons d ds ih =>
    by_cases z : d = 0
    · subst z
      cases ds with
      | nil => simp [stripM]
      | cons e es =>
        intro x m
        simp only [stripM] at m
        exact List.mem_cons_of_mem _ (ih x m)
    · rw [stripM_ne d ds z]
      exact fun x m => m

theorem stripM_ne_nil (digits : List Int) (h : digits ≠ []) : stripM digits ≠ [] := by
  induction digits with
  | nil => exact absurd rfl h
  | cons d ds ih =>
    by_cases z : d = 0
    · subst z
      cases ds with
      | nil => simp [stripM]
      | cons e es => simp only [stripM]; exact ih (by simp)
    · rw [stripM_ne d ds z]; simp

/-- The primary words of a run: the lead's, then the length and each digit plus one, each after a 0. -/
def runWords (p : Int) (digits : List Int) : List Int :=
  (p - 1) :: 65535 :: (((stripM digits).length : Int) :: (stripM digits).map (· + 1)).flatMap fun x => [0, x]

theorem primary_words_eval (digits : List Int) (p : Int) (entries : List (Term × Term))
    (struct : look entries (.atom "__struct__") = some (.atom "Elixir.Localize.Collation.Options"))
    (strength : look entries (.atom "strength") = some (.atom "primary"))
    (numeric : look entries (.atom "numeric") = some (.atom "true"))
    (caseLevel : look entries (.atom "case_level") = some (.atom "false"))
    (nonempty : digits ≠ []) (nonneg : ∀ d ∈ digits, 0 ≤ d) (fits : (stripM digits).length ≤ 254) :
    «primary_words/3» (intList digits) (.integer p) (.map entries) = .ok (intList (runWords p digits)) := by
  have pos : ∀ x ∈ ((stripM digits).length : Int) :: (stripM digits).map (· + 1), 0 < x := by
    intro x m
    simp only [List.mem_cons, List.mem_map] at m
    rcases m with rfl | ⟨d, md, rfl⟩
    · have := stripM_ne_nil digits nonempty
      have : 0 < (stripM digits).length := List.length_pos_iff.mpr this
      omega
    · have := nonneg d (stripM_mem digits d md)
      omega
  have elements : runElements (leadT p) digits =
      termList (leadT p :: (((stripM digits).length : Int) :: (stripM digits).map (· + 1)).map numW) := by
    simp [runElements, digitWeights, termList, Function.comp_def]
  have words := lead_words p _ pos
  simp only [«primary_words/3», numeric_lead_eval, digit_elements_eval digits (leadT p) fits, elements,
    processed_eval, levels_eval entries struct strength numeric caseLevel, Lynx.Except.ok_bind]
  simp [List.map_cons, List.map_map, Function.comp_def] at words ⊢
  simp [words, runWords]

theorem compareLex_pairs (xs ys : List Int) :
    List.compareLex Ord.compare (xs.flatMap fun x => [0, x]) (ys.flatMap fun x => [0, x]) =
      List.compareLex Ord.compare xs ys := by
  induction xs generalizing ys with
  | nil => cases ys <;> simp [List.compareLex_nil_nil, List.compareLex_nil_cons]
  | cons x xs ih =>
    cases ys with
    | nil => simp [List.compareLex_cons_nil]
    | cons y ys => simp [List.compareLex_cons_cons, ih, Ordering.then]

theorem compareLex_succ (xs ys : List Int) :
    List.compareLex Ord.compare (xs.map (· + 1)) (ys.map (· + 1)) = List.compareLex Ord.compare xs ys := by
  induction xs generalizing ys with
  | nil => cases ys <;> simp [List.compareLex_nil_nil, List.compareLex_nil_cons]
  | cons x xs ih =>
    cases ys with
    | nil => simp [List.compareLex_cons_nil]
    | cons y ys =>
      simp only [List.map_cons, List.compareLex_cons_cons, ih]
      congr 1
      simp only [compare, compareOfLessAndEq]
      by_cases h : x < y
      · simp [h, show x + 1 < y + 1 by omega]
      · by_cases e : x = y
        · simp [e]
        · simp [h, e, show ¬ x + 1 < y + 1 by omega, show x + 1 ≠ y + 1 by omega]

theorem compareLex_runWords (p : Int) (left right : List Int) :
    List.compareLex Ord.compare (runWords p left) (runWords p right) =
      (Ord.compare ((stripM left).length : Int) (stripM right).length).then
        (List.compareLex Ord.compare (stripM left) (stripM right)) := by
  simp only [runWords, List.flatMap_cons, List.cons_append, List.nil_append, List.compareLex_cons_cons]
  rw [compareLex_pairs, compareLex_succ, Int.compare_eq_eq.mpr rfl, Int.compare_eq_eq.mpr rfl,
    Int.compare_eq_eq.mpr rfl]
  rfl

def val (digits : List Int) : Int := digits.foldl (fun value digit => value * 10 + digit) 0

theorem val_fold (digits : List Int) (init : Int) :
    digits.foldl (fun value digit => value * 10 + digit) init = init * 10 ^ digits.length + val digits := by
  induction digits generalizing init with
  | nil => simp [val]
  | cons d ds ih =>
    simp only [List.foldl_cons, List.length_cons, val]
    rw [ih, ih (0 * 10 + d)]
    simp [Int.pow_succ, Int.add_mul, Int.mul_assoc]
    rw [Int.mul_comm 10]
    omega

theorem val_cons (d : Int) (ds : List Int) : val (d :: ds) = d * 10 ^ ds.length + val ds := by
  simp only [val, List.foldl_cons]
  rw [val_fold]
  simp [val]

theorem val_bounds (digits : List Int) (h : ∀ d ∈ digits, 0 ≤ d ∧ d ≤ 9) :
    0 ≤ val digits ∧ val digits < 10 ^ digits.length := by
  induction digits with
  | nil => simp [val]
  | cons d ds ih =>
    obtain ⟨lo, hi⟩ := ih (fun x m => h x (by simp [m]))
    have hd := h d (by simp)
    rw [val_cons, List.length_cons, Int.pow_succ]
    have pos : 0 ≤ (10 : Int) ^ ds.length := Int.pow_nonneg (by decide)
    have m1 : d * 10 ^ ds.length ≤ 9 * 10 ^ ds.length := Int.mul_le_mul_of_nonneg_right hd.2 pos
    have m2 : 0 ≤ d * 10 ^ ds.length := Int.mul_nonneg hd.1 pos
    constructor <;> omega

def Digit (d : Int) : Prop := 0 ≤ d ∧ d ≤ 9

theorem val_compare_same (xs ys : List Int) (same : xs.length = ys.length)
    (hx : ∀ d ∈ xs, Digit d) (hy : ∀ d ∈ ys, Digit d) :
    Ord.compare (val xs) (val ys) = List.compareLex Ord.compare xs ys := by
  induction xs generalizing ys with
  | nil =>
    cases ys with
    | nil => simp [val, List.compareLex_nil_nil]
    | cons => simp at same
  | cons x xs ih =>
    cases ys with
    | nil => simp at same
    | cons y ys =>
      simp only [List.length_cons, Nat.add_right_cancel_iff] at same
      have hx' : ∀ d ∈ xs, Digit d := fun d m => hx d (by simp [m])
      have hy' : ∀ d ∈ ys, Digit d := fun d m => hy d (by simp [m])
      rw [List.compareLex_cons_cons, ← ih ys same hx' hy', val_cons, val_cons, ← same]
      obtain ⟨lx, ux⟩ := val_bounds xs hx'
      obtain ⟨ly, uy⟩ := val_bounds ys hy'
      rw [← same] at uy
      have dx := hx x (by simp)
      have dy := hy y (by simp)
      generalize val xs = vx at *
      generalize val ys = vy at *
      generalize (10 : Int) ^ xs.length = m at *
      have mpos : 0 ≤ m := by omega
      by_cases lt : x < y
      · have step := Int.mul_le_mul_of_nonneg_right (show x + 1 ≤ y by omega) mpos
        rw [Int.add_mul, Int.one_mul] at step
        rw [Int.compare_eq_lt.mpr lt, Int.compare_eq_lt.mpr (by omega)]
        rfl
      · by_cases gt : y < x
        · have step := Int.mul_le_mul_of_nonneg_right (show y + 1 ≤ x by omega) mpos
          rw [Int.add_mul, Int.one_mul] at step
          rw [Int.compare_eq_gt.mpr gt, Int.compare_eq_gt.mpr (by omega)]
          rfl
        · have e : x = y := by omega
          subst e
          rw [Int.compare_eq_eq.mpr rfl]
          simp only [compare, compareOfLessAndEq]
          by_cases a : vx < vy
          · simp [a, show x * m + vx < x * m + vy by omega]
          · by_cases b : vx = vy
            · simp [b]
            · simp [a, b, show ¬ x * m + vx < x * m + vy by omega]

theorem val_strip (digits : List Int) : val (stripM digits) = val digits := by
  induction digits with
  | nil => simp [stripM]
  | cons d ds ih =>
    by_cases z : d = 0
    · subst z
      cases ds with
      | nil => simp [stripM]
      | cons e es =>
        simp only [stripM]
        rw [ih, val_cons (0 : Int)]
        simp
    · rw [stripM_ne d ds z]

theorem stripM_lead (digits : List Int) : ∀ d rest, stripM digits = d :: rest → rest ≠ [] → d ≠ 0 := by
  induction digits with
  | nil => simp [stripM]
  | cons d0 ds ih =>
    intro d rest h r
    by_cases z : d0 = 0
    · subst z
      cases ds with
      | nil => simp [stripM] at h; exact absurd h.2 r
      | cons e es => simp only [stripM] at h; exact ih d rest h r
    · rw [stripM_ne d0 ds z] at h
      simp at h
      rw [← h.1]
      exact z

theorem pow_mono (a b : Nat) (h : a ≤ b) : (10 : Int) ^ a ≤ 10 ^ b := by
  have := Nat.pow_le_pow_right (show 10 > 0 by decide) h
  exact_mod_cast this

/-- A stripped run longer than one digit is at least `10 ^ (length - 1)`. -/
theorem val_lower (digits : List Int) (hd : ∀ d ∈ digits, Digit d)
    (long : 2 ≤ (stripM digits).length) :
    (10 : Int) ^ ((stripM digits).length - 1) ≤ val (stripM digits) := by
  have hs : ∀ d ∈ stripM digits, Digit d := fun d m => hd d (stripM_mem digits d m)
  cases hcase : stripM digits with
  | nil => rw [hcase] at long; simp at long
  | cons h rest =>
    rw [hcase] at long hs
    have r : rest ≠ [] := by intro e; subst e; simp at long
    have h0 := stripM_lead digits h rest hcase r
    have dh := hs h (by simp)
    have dr : ∀ d ∈ rest, Digit d := fun d m => hs d (by simp [m])
    obtain ⟨lo, _⟩ := val_bounds rest dr
    rw [val_cons]
    simp only [List.length_cons, Nat.add_sub_cancel]
    have pos : 0 ≤ (10 : Int) ^ rest.length := Int.pow_nonneg (by decide)
    have := Int.mul_le_mul_of_nonneg_right (show 1 ≤ h by unfold Digit at dh; omega) pos
    rw [Int.one_mul] at this
    omega

theorem val_compare_runs (a b : List Int) (na : a ≠ []) (nb : b ≠ []) (da : ∀ d ∈ a, Digit d)
    (db : ∀ d ∈ b, Digit d) :
    Ord.compare (val a) (val b) =
      (Ord.compare ((stripM a).length : Int) (stripM b).length).then
        (List.compareLex Ord.compare (stripM a) (stripM b)) := by
  rw [← val_strip a, ← val_strip b]
  have sa : ∀ d ∈ stripM a, Digit d := fun d m => da d (stripM_mem a d m)
  have sb : ∀ d ∈ stripM b, Digit d := fun d m => db d (stripM_mem b d m)
  obtain ⟨la, ua⟩ := val_bounds _ sa
  obtain ⟨lb, ub⟩ := val_bounds _ sb
  have pa := List.length_pos_iff.mpr (stripM_ne_nil a na)
  have pb := List.length_pos_iff.mpr (stripM_ne_nil b nb)
  by_cases lt : (stripM a).length < (stripM b).length
  · have lower := val_lower b db (by omega)
    have mono := pow_mono (stripM a).length ((stripM b).length - 1) (by omega)
    rw [Int.compare_eq_lt.mpr (show val (stripM a) < val (stripM b) by omega),
      Int.compare_eq_lt.mpr (by omega)]
    rfl
  · by_cases gt : (stripM b).length < (stripM a).length
    · have lower := val_lower a da (by omega)
      have mono := pow_mono (stripM b).length ((stripM a).length - 1) (by omega)
      rw [Int.compare_eq_gt.mpr (show val (stripM b) < val (stripM a) by omega),
        Int.compare_eq_gt.mpr (by omega)]
      rfl
    · have same : (stripM a).length = (stripM b).length := by omega
      rw [val_compare_same _ _ same sa sb, Int.compare_eq_eq.mpr (by omega)]
      rfl

theorem andAlso_true {x y : Except Exception Term} {badbool : Bool}
    (h : Lynx.Except.andAlso x y badbool = .ok (.atom "true")) :
    x = .ok (.atom "true") ∧ y = .ok (.atom "true") := by
  rw [Lynx.Except.andAlso_eq] at h
  cases x with
  | error => simp at h
  | ok v =>
    simp only [Lynx.Except.ok_bind] at h
    split at h <;> simp_all

theorem digit_decode (w : Term) (h : «digit?/1» w = .ok (.atom "true")) : ∃ x, w = .integer x ∧ Digit x := by
  simp only [«digit?/1»] at h
  obtain ⟨h1, h3⟩ := andAlso_true h
  obtain ⟨h1, h2⟩ := andAlso_true h1
  obtain ⟨x, rfl⟩ : ∃ x, w = .integer x := by
    cases w <;> simp [Erlang.erlang.«is_integer/1»] at h1
    exact ⟨_, rfl⟩
  refine ⟨x, rfl, ?_⟩
  simp [Erlang.erlang.«>=/2», Erlang.erlang.«=</2»] at h2 h3
  rw [Int.compare_eq_lt] at h2
  rw [Int.compare_eq_gt] at h3
  exact ⟨by omega, by omega⟩

theorem digits_decode (t : Term) (h : «digits?/1» t = .ok (.atom "true")) :
    ∃ l, t = intList l ∧ l ≠ [] ∧ ∀ d ∈ l, Digit d := by
  induction t
  case cons head tail _ ih =>
    rw [«digits?/1».eq_def] at h
    cases tail
    case nil =>
      obtain ⟨x, rfl, dx⟩ := digit_decode head h
      exact ⟨[x], rfl, by simp, by simpa using dx⟩
    all_goals first
      | (simp at h; done)
      | (obtain ⟨hd, ht⟩ := andAlso_true h
         obtain ⟨x, rfl, dx⟩ := digit_decode head hd
         obtain ⟨l, el, _, dl⟩ := ih ht
         refine ⟨x :: l, by simp [intList, el], by simp, ?_⟩
         intro d m
         simp only [List.mem_cons] at m
         rcases m with rfl | m
         · exact dx
         · exact dl d m)
  all_goals rw [«digits?/1».eq_def] at h; simp at h

theorem intList_eq (l : List Int) : intList l = Term.list (l.map .integer) := by
  induction l with
  | nil => rfl
  | cons d ds ih => simp [intList, ih]

theorem length_eval (l : List Int) :
    Erlang.erlang.«length/1» (intList l) = .ok (.integer l.length) := by
  rw [intList_eq]
  simp

theorem significant_eval (l : List Int) :
    «significant/1» (intList l) = .ok (.integer (stripM l).length) := by
  induction l with
  | nil => rw [«significant/1».eq_def]; simp [intList, stripM]; exact length_eval []
  | cons d ds ih =>
    by_cases z : d = 0
    · subst z
      cases ds with
      | nil => rw [«significant/1».eq_def]; simp [intList, stripM]; exact length_eval [0]
      | cons e es =>
        rw [«significant/1».eq_def]
        simp only [intList] at ih ⊢
        simp [ih, stripM]
    · rw [«significant/1».eq_def]
      simp [intList, z, stripM_ne d ds z]
      exact length_eval (d :: ds)

theorem value_eval (l : List Int) (v : Int) :
    «value/2» (intList l) (.integer v) = .ok (.integer (l.foldl (fun value digit => value * 10 + digit) v)) := by
  induction l generalizing v with
  | nil => rw [«value/2».eq_def]; simp [intList]
  | cons d ds ih =>
    rw [«value/2».eq_def]
    simp [intList, ih]

def orderAtom : Ordering → Term
  | .lt => .atom "lt"
  | .eq => .atom "eq"
  | .gt => .atom "gt"

theorem compare_values_eval (a b : Int) :
    «compare_values/2» (.integer a) (.integer b) = .ok (orderAtom (Ord.compare a b)) := by
  by_cases lt : a < b
  · simp [«compare_values/2», Erlang.erlang.«</2», Int.compare_eq_lt.mpr lt, orderAtom]
  · by_cases gt : b < a
    · simp [«compare_values/2», Erlang.erlang.«</2», Erlang.erlang.«>/2», Int.compare_eq_gt.mpr gt,
        orderAtom]
    · have e : a = b := by omega
      subst e
      simp [«compare_values/2», Erlang.erlang.«</2», Erlang.erlang.«>/2», orderAtom]

theorem compare_words_eval (l r : List Int) :
    «compare_words/2» (intList l) (intList r) = .ok (orderAtom (List.compareLex Ord.compare l r)) := by
  induction l generalizing r with
  | nil =>
    cases r <;> rw [«compare_words/2».eq_def] <;>
      simp [intList, orderAtom, List.compareLex_nil_nil, List.compareLex_nil_cons]
  | cons a l ih =>
    cases r with
    | nil =>
      rw [«compare_words/2».eq_def]
      simp [intList, orderAtom, List.compareLex_cons_nil]
    | cons b r =>
      rw [«compare_words/2».eq_def]
      simp only [intList]
      by_cases lt : a < b
      · simp [Erlang.erlang.«</2», Int.compare_eq_lt.mpr lt, List.compareLex_cons_cons,
          orderAtom, Ordering.then]
      · by_cases gt : b < a
        · simp [Erlang.erlang.«</2», Erlang.erlang.«>/2», Int.compare_eq_gt.mpr gt,
            List.compareLex_cons_cons, orderAtom, Ordering.then]
        · have e : a = b := by omega
          subst e
          simp [Erlang.erlang.«</2», Erlang.erlang.«>/2», List.compareLex_cons_cons, ih]

theorem order_same (o : Ordering) : Erlang.erlang.«==/2» (orderAtom o) (orderAtom o) = .ok Term.true := by
  cases o <;> rfl

/-- Two runs of at most 254 significant digits compare by primary words as their values compare. -/
theorem runs_compare_holds (left right first options : Term)
    (requires : «runs_compare_by_value:requires/4» left right first options = .ok Term.true) :
    «runs_compare_by_value:ensures/4» left right first options = .ok Term.true := by
  simp only [«runs_compare_by_value:requires/4», Term.true] at requires
  obtain ⟨h1, hopt⟩ := andAlso_true requires
  obtain ⟨h1, hpos⟩ := andAlso_true h1
  obtain ⟨h1, hint⟩ := andAlso_true h1
  obtain ⟨h1, hsr⟩ := andAlso_true h1
  obtain ⟨h1, hsl⟩ := andAlso_true h1
  obtain ⟨hl, hr⟩ := andAlso_true h1
  obtain ⟨l, rfl, nl, dl⟩ := digits_decode left hl
  obtain ⟨r, rfl, nr, dr⟩ := digits_decode right hr
  obtain ⟨p, rfl⟩ : ∃ p, first = .integer p := by
    cases first <;> simp [Erlang.erlang.«is_integer/1»] at hint
    exact ⟨_, rfl⟩
  obtain ⟨entries, rfl, struct, strength, numeric, caseLevel⟩ := options_decode options hopt
  simp [significant_eval, Erlang.erlang.«=</2»] at hsl hsr
  rw [Int.compare_eq_gt] at hsl hsr
  have fl : (stripM l).length ≤ 254 := by omega
  have fr : (stripM r).length ≤ 254 := by omega
  have nnl : ∀ d ∈ l, 0 ≤ d := fun d m => (dl d m).1
  have nnr : ∀ d ∈ r, 0 ≤ d := fun d m => (dr d m).1
  simp only [«runs_compare_by_value:ensures/4», primary_words_eval l p entries struct strength numeric caseLevel nl nnl fl,
    primary_words_eval r p entries struct strength numeric caseLevel nr nnr fr, Lynx.Except.ok_bind,
    compare_words_eval, value_eval, compare_values_eval]
  rw [compareLex_runWords, show l.foldl (fun value digit => value * 10 + digit) 0 = val l from rfl,
    show r.foldl (fun value digit => value * 10 + digit) 0 = val r from rfl,
    val_compare_runs l r nl nr dl dr]
  exact order_same _


end Elixir.Localize.Collation.NumericLawsTest
