module

public import Lynx
public import Elixir.Localize.Utils.DecimalLawsTest
import Lynx.Runner.Elab

@[expose] public section

/-!
The law `options_validated/13`: `Localize.Number.Format.Rounding.validated_options/2`
accepts exactly the options the rounding laws take, fills in the fraction bounds a
currency's digits give as ECMA-402 does, and returns fields every rounding law
accepts. Each check of the validator is the law's own predicate (`in_range_eq` and
the others, by definition), every check answers `true` or `false` (`IsBool`), and
the proof splits on the checks in the validator's order: the first that fails is
the error returned, and when none fails `fraction_facts` and `mode_valid` show the
filled-in fields are valid.
-/

open Lynx
set_option linter.unusedSimpArgs false

namespace Elixir.Localize.Utils.DecimalLawsTest

open Elixir.Localize.Number.Format

/-! ### The validator's checks are the law's -/

theorem in_range_eq : Rounding.«in_range?/3» = «bound?/3» := by
  funext a b c; rfl

theorem in_order_eq : Rounding.«in_order?/2» = «ordered?/2» := by
  funext a b; rfl

theorem digit_count_eq : Rounding.«digit_count?/1» = «places_given?/1» := by
  funext a; rfl

theorem ignores_eq : Rounding.«significant_ignores_fraction?/3» = «fraction_ignored?/3» := by
  funext a b c; rfl

theorem given_or_eq : Rounding.«given_or/2» = «given/2» := by
  funext a b; rfl

theorem increment_eq : Rounding.«valid_increment?/1» = «increment_given?/1» := by
  funext a; rfl

theorem default_mode_eq : Rounding.«default_mode/1» = «mode_or_default/1» := by
  funext a; rfl

theorem fraction_eq : Rounding.«currency_fraction/2» = «defaulted_fraction/2» := by
  funext a b; rfl

theorem valid_true (o v : Term) : Rounding.«valid/3» o v (.atom "true") = .ok (.atom "ok") := rfl

theorem valid_false (o v : Term) :
    Rounding.«valid/3» o v (.atom "false") = .ok (.tuple #[.atom "error", .tuple #[o, v]]) := rfl

/-! ### Every check answers `true` or `false` -/

def IsBool (r : Except Exception Term) : Prop := r = .ok (.atom "true") ∨ r = .ok (.atom "false")

theorem isBool_ite (p : Prop) [Decidable p] : IsBool (.ok (if p then Term.true else Term.false)) := by
  by_cases h : p <;> simp [IsBool, h, Term.true, Term.false]

theorem isBool_eq (a b : Term) : IsBool (Erlang.erlang.«==/2» a b) := by
  unfold Erlang.erlang.«==/2»; exact isBool_ite _

theorem isBool_le (a b : Term) : IsBool (Erlang.erlang.«=</2» a b) := by
  unfold Erlang.erlang.«=</2»; exact isBool_ite _

theorem isBool_ge (a b : Term) : IsBool (Erlang.erlang.«>=/2» a b) := by
  unfold Erlang.erlang.«>=/2»; exact isBool_ite _

theorem isBool_gt (a b : Term) : IsBool (Erlang.erlang.«>/2» a b) := by
  unfold Erlang.erlang.«>/2»; exact isBool_ite _

theorem isBool_int (a : Term) : IsBool (Erlang.erlang.«is_integer/1» a) := by
  cases a <;> simp [Erlang.erlang.«is_integer/1», IsBool, Term.true, Term.false]

theorem isBool_orElse {a b : Except Exception Term} (bb : Bool) (ha : IsBool a) (hb : IsBool b) :
    IsBool (Lynx.Except.orElse a b bb) := by
  rcases ha with rfl | rfl <;> simp [Lynx.Except.orElse, IsBool] <;> first | exact hb | simp [IsBool]

theorem isBool_andAlso {a b : Except Exception Term} (bb : Bool) (ha : IsBool a) (hb : IsBool b) :
    IsBool (Lynx.Except.andAlso a b bb) := by
  rcases ha with rfl | rfl <;> simp [Lynx.Except.andAlso, IsBool] <;> first | exact hb | simp [IsBool]

theorem isBool_member (v : Term) (l : List Term) : IsBool (.ok (Term.isMember v l)) := by
  induction l with
  | nil => simp [IsBool]
  | cons c rest ih => simp only [Term.isMember_cons]; split <;> simp_all [IsBool]

theorem member_cases (v : Term) (l : List Term) :
    Term.isMember v l = .atom "true" ∨ Term.isMember v l = .atom "false" := by
  rcases isBool_member v l with h | h <;> simp_all

theorem isBool_bound (v : Term) (lo hi : Int) : IsBool («bound?/3» v (.integer lo) (.integer hi)) := by
  unfold «bound?/3»
  exact isBool_orElse _ (isBool_eq _ _)
    (isBool_andAlso _ (isBool_andAlso _ (isBool_int _) (isBool_le _ _)) (isBool_le _ _))

theorem isBool_ordered (a b : Term) : IsBool («ordered?/2» a b) := by
  unfold «ordered?/2»
  exact isBool_orElse _ (isBool_orElse _ (isBool_eq _ _) (isBool_eq _ _)) (isBool_le _ _)

theorem isBool_places (a : Term) : IsBool («places_given?/1» a) := by
  unfold «places_given?/1»
  exact isBool_orElse _ (isBool_eq _ _) (isBool_andAlso _ (isBool_int _) (isBool_ge _ _))

theorem isBool_ignored (a b c : Term) : IsBool («fraction_ignored?/3» a b c) := by
  unfold «fraction_ignored?/3»
  rcases member_cases c [Term.atom "nil", Term.atom "auto"] with h | h <;>
    simp [h, Lynx.Except.andAlso, IsBool, bind, Except.bind, pure, Except.pure]
  rcases isBool_eq a (.atom "nil") with h1 | h1 <;> simp [h1, pure, Except.pure]
  unfold Erlang.erlang.«/=/2»; split <;> simp [Term.true, Term.false]

theorem isBool_fraction (a b c d e f : Term) :
    IsBool (Rounding.«fraction_order?/2» (.tuple #[a, b, c]) (.tuple #[d, e, f])) := by
  unfold Rounding.«fraction_order?/2»
  simp only [ignores_eq, given_or_eq, in_order_eq]
  apply isBool_orElse _ (isBool_ignored _ _ _)
  unfold «given/2»
  split <;> split <;> simp [bind, Except.bind, pure, Except.pure] <;> exact isBool_ordered _ _

theorem isBool_increment (v : Term) : IsBool («increment_given?/1» v) := by
  unfold «increment_given?/1»
  simp only []
  repeat' split
  all_goals first
    | (simp [IsBool, pure, Except.pure]; done)
    | exact isBool_ge _ _
    | exact isBool_andAlso _ (isBool_orElse _ (isBool_eq _ _) (isBool_eq _ _)) (isBool_int _)
    | exact isBool_andAlso _ (isBool_andAlso _ (isBool_andAlso _
        (isBool_andAlso _ (isBool_int _) (isBool_gt _ _)) (isBool_int _)) (isBool_le _ _)) (isBool_le _ _)

/-! ### Values the checks are made on -/

theorem isLE_decide (a b : Int) : (compare a b).isLE = decide (a ≤ b) := by
  by_cases h : a < b
  · rw [Int.compare_eq_lt.mpr h]; simp; omega
  · by_cases h2 : a = b
    · subst h2; rw [Int.compare_eq_eq.mpr rfl]; simp
    · rw [Int.compare_eq_gt.mpr (by omega)]; simp; omega

theorem bound_true (v : Term) (lo hi : Int) :
    «bound?/3» v (.integer lo) (.integer hi) = .ok (.atom "true") ↔
      (v = .atom "nil" ∨ ∃ n : Int, v = .integer n ∧ lo ≤ n ∧ n ≤ hi) := by
  cases v <;> simp [«bound?/3», Erlang.erlang.«==/2», Erlang.erlang.«=</2», Erlang.erlang.«is_integer/1»,
    Lynx.Except.orElse, Lynx.Except.andAlso, Term.true, Term.false, Term.compare, Term.equal,
    bind, Except.bind, pure, Except.pure]
  all_goals (repeat' split) <;> simp_all [isLE_decide] <;> omega

theorem ordered_integers (a b : Int) :
    «ordered?/2» (.integer a) (.integer b) = .ok (.atom "true") ↔ a ≤ b := by
  simp [«ordered?/2», Erlang.erlang.«==/2», Erlang.erlang.«=</2», Lynx.Except.orElse, Term.true,
    Term.false, Term.compare, Term.equal, bind, Except.bind, isLE_decide]

def givenValue (value both : Term) : Term :=
  match value with
  | .atom "nil" => both
  | other => other

theorem given_eq (value both : Term) : «given/2» value both = .ok (givenValue value both) := by
  unfold «given/2» givenValue; split <;> (try split) <;> simp_all [pure, Except.pure]

def defaultedMode (mode : Term) : Term :=
  match mode with
  | .atom "nil" => .atom "half_even"
  | other => other

theorem mode_eq (mode : Term) : «mode_or_default/1» mode = .ok (defaultedMode mode) := by
  unfold «mode_or_default/1» defaultedMode; split <;> (try split) <;> simp_all [pure, Except.pure]

theorem orElse_true_right {a : Except Exception Term} (bb : Bool) (ha : IsBool a) :
    Lynx.Except.orElse a (.ok (.atom "true")) bb = .ok (.atom "true") := by
  rcases ha with rfl | rfl <;> simp [Lynx.Except.orElse]

/-- The fraction bounds the validator fills in from a currency's digits are bounds the law accepts. -/
theorem fraction_facts (min_sd max_sd priority min_fd max_fd both_fd default : Term)
    (hd : default = .atom "nil" ∨ ∃ d : Int, default = .integer d ∧ 0 ≤ d ∧ d ≤ 6143)
    (h9 : «bound?/3» both_fd (.integer 0) (.integer 6176) = .ok (.atom "true"))
    (h10 : «bound?/3» min_fd (.integer 0) (.integer 6176) = .ok (.atom "true"))
    (h11 : «bound?/3» max_fd (.integer 0) (.integer 6176) = .ok (.atom "true"))
    (h13 : Rounding.«fraction_order?/2» (.tuple #[min_sd, max_sd, priority])
      (.tuple #[min_fd, max_fd, both_fd]) = .ok (.atom "true")) :
    ∃ minimum maximum both,
      «defaulted_fraction/2» (.tuple #[min_fd, max_fd, both_fd]) default =
          .ok (.tuple #[minimum, maximum, both]) ∧
        «bound?/3» minimum (.integer 0) (.integer 6176) = .ok (.atom "true") ∧
        «bound?/3» maximum (.integer 0) (.integer 6176) = .ok (.atom "true") ∧
        «bound?/3» both (.integer 0) (.integer 6176) = .ok (.atom "true") ∧
        Rounding.«fraction_order?/2» (.tuple #[min_sd, max_sd, priority])
          (.tuple #[minimum, maximum, both]) = .ok (.atom "true") := by
  rcases hd with rfl | ⟨d, rfl, hd0, hd1⟩
  · exact ⟨min_fd, max_fd, both_fd, by simp [«defaulted_fraction/2»], h10, h11, h9, h13⟩
  have b9 := (bound_true _ _ _).mp h9
  have b10 := (bound_true _ _ _).mp h10
  have b11 := (bound_true _ _ _).mp h11
  rcases b9 with rfl | ⟨c, rfl, hc0, hc1⟩ <;> rcases b10 with rfl | ⟨a, rfl, ha0, ha1⟩ <;>
    rcases b11 with rfl | ⟨b, rfl, hb0, hb1⟩
  case inl.inl.inl =>
    refine ⟨.atom "nil", .atom "nil", .integer d, by simp [«defaulted_fraction/2»], h10, h11,
      (bound_true _ _ _).mpr (.inr ⟨d, rfl, hd0, by omega⟩), ?_⟩
    unfold Rounding.«fraction_order?/2»
    simp only [ignores_eq, given_or_eq, in_order_eq, given_eq, givenValue, bind, Except.bind,
      (ordered_integers d d).mpr (Int.le_refl d)]
    exact orElse_true_right _ (isBool_ignored _ _ _)
  case inl.inl.inr =>
    refine ⟨.integer (min d b), .integer b, .atom "nil", by simp [«defaulted_fraction/2»],
      (bound_true _ _ _).mpr (.inr ⟨min d b, rfl, by omega, by omega⟩), h11, h9, ?_⟩
    unfold Rounding.«fraction_order?/2»
    simp only [ignores_eq, given_or_eq, in_order_eq, given_eq, givenValue, bind, Except.bind,
      (ordered_integers (min d b) b).mpr (by omega)]
    exact orElse_true_right _ (isBool_ignored _ _ _)
  case inl.inr.inl =>
    refine ⟨.integer a, .integer (max d a), .atom "nil", by simp [«defaulted_fraction/2»], h10,
      (bound_true _ _ _).mpr (.inr ⟨max d a, rfl, by omega, by omega⟩), h9, ?_⟩
    unfold Rounding.«fraction_order?/2»
    simp only [ignores_eq, given_or_eq, in_order_eq, given_eq, givenValue, bind, Except.bind,
      (ordered_integers a (max d a)).mpr (by omega)]
    exact orElse_true_right _ (isBool_ignored _ _ _)
  all_goals exact ⟨_, _, _, by simp [«defaulted_fraction/2»], h10, h11, h9, h13⟩

theorem member_atoms (v : Term) (names : List String)
    (h : Term.isMember v (names.map Term.atom) = .atom "true") : ∃ name ∈ names, v = .atom name := by
  induction names with
  | nil => simp at h
  | cons name rest ih =>
    simp only [List.map_cons, Term.isMember_cons] at h
    by_cases hc : Term.compareExact (Term.fuel v (.atom name)) v (.atom name) = .eq
    · exact ⟨name, by simp, (Term.compareExact_eq_atom v name).mp hc⟩
    · simp only [hc, ↓reduceIte] at h
      obtain ⟨other, hm, he⟩ := ih h
      exact ⟨other, by simp [hm], he⟩

/-- A rounding mode the validator accepts, or its default, is one the law names. -/
theorem mode_valid (mode : Term)
    (h1 : mode.isMember [Term.atom "nil", Term.atom "down", Term.atom "half_up", Term.atom "half_even",
      Term.atom "ceiling", Term.atom "floor", Term.atom "half_down", Term.atom "up"] = Term.atom "true") :
    «mode?/1» (defaultedMode mode) = .ok (.atom "true") := by
  obtain ⟨name, hn, rfl⟩ := member_atoms mode
    ["nil", "down", "half_up", "half_even", "ceiling", "floor", "half_down", "up"] h1
  simp only [List.mem_cons, List.not_mem_nil, or_false] at hn
  rcases hn with rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl <;>
    simp (config := {decide := true}) [defaultedMode, «mode?/1», Erlang.erlang.«==/2»,
      Lynx.Except.orElse, Term.true, Term.false, bind, Except.bind]

/-! ### The validator -/

theorem keys (a b c d e f g h i j k l : Term) :
    Lynx.Term.getMapKeys
            [Lynx.Term.atom "fractional_digits", Lynx.Term.atom "max_fractional_digits",
              Lynx.Term.atom "max_significant_digits", Lynx.Term.atom "maximum_integer_digits",
              Lynx.Term.atom "min_fractional_digits", Lynx.Term.atom "min_significant_digits",
              Lynx.Term.atom "minimum_integer_digits", Lynx.Term.atom "round_nearest",
              Lynx.Term.atom "rounding_mode", Lynx.Term.atom "rounding_priority",
              Lynx.Term.atom "sign_display", Lynx.Term.atom "trailing_zero_display"]
      (Lynx.Term.map
        [(Lynx.Term.atom "rounding_mode", a),
          (Lynx.Term.atom "min_significant_digits", b),
          (Lynx.Term.atom "max_significant_digits", c),
          (Lynx.Term.atom "minimum_integer_digits", d),
          (Lynx.Term.atom "maximum_integer_digits", e),
          (Lynx.Term.atom "sign_display", f),
          (Lynx.Term.atom "trailing_zero_display", g),
          (Lynx.Term.atom "rounding_priority", h),
          (Lynx.Term.atom "fractional_digits", i),
          (Lynx.Term.atom "min_fractional_digits", j),
          (Lynx.Term.atom "max_fractional_digits", k),
          (Lynx.Term.atom "round_nearest", l)]) = [i, k, c, e, j, b, d, l, a, h, f, g] := by
  simp (config := {decide := true}) [Lynx.Term.getMapKeys_map, Term.mapLookup, List.find?]

/-- The law's fraction check, written as the validator writes it. -/
theorem spec_fraction (a b c d e f : Term) :
    Lynx.Except.orElse («fraction_ignored?/3» a b c)
        (do
          let x ← «given/2» d f
          let y ← «given/2» e f
          «ordered?/2» x y) true =
      Rounding.«fraction_order?/2» (.tuple #[a, b, c]) (.tuple #[d, e, f]) := rfl

theorem validated_holds (mode min_sd max_sd min_int max_int sign_display trailing priority both_fd
    min_fd max_fd nearest default : Term)
    (hd : default = .atom "nil" ∨ ∃ d : Int, default = .integer d ∧ 0 ≤ d ∧ d ≤ 6143) :
    «options_validated:ensures/13» mode min_sd max_sd min_int max_int sign_display trailing priority
      both_fd min_fd max_fd nearest default = .ok Term.true := by
  unfold «options_validated:ensures/13»
  simp only [«given_options/2», bind, Except.bind, pure, Except.pure]
  unfold Rounding.«validated_options/2»
  simp only [keys, in_range_eq, in_order_eq, digit_count_eq, ignores_eq, given_or_eq, increment_eq,
    default_mode_eq, fraction_eq]
  unfold «validation_holds?/4» «valid_rounding_options?/2»
  simp only [spec_fraction]
  rcases member_cases mode [Term.atom "nil", Term.atom "down", Term.atom "half_up", Term.atom "half_even",
      Term.atom "ceiling", Term.atom "floor", Term.atom "half_down", Term.atom "up"] with h1 | h1
  rotate_left
  · simp [h1, valid_true, valid_false, given_eq, bind, Except.bind, pure, Except.pure,
      Lynx.Except.andAlso, Erlang.erlang.«not/1»]
  rcases isBool_bound min_sd 1 21 with h2 | h2
  rotate_left
  · simp [h1, h2, valid_true, valid_false, given_eq, bind, Except.bind, pure, Except.pure,
      Lynx.Except.andAlso, Erlang.erlang.«not/1»]
  rcases isBool_bound max_sd 1 21 with h3 | h3
  rotate_left
  · simp [h1, h2, h3, valid_true, valid_false, given_eq, bind, Except.bind, pure, Except.pure,
      Lynx.Except.andAlso, Erlang.erlang.«not/1»]
  rcases isBool_ordered min_sd max_sd with h4 | h4
  rotate_left
  · simp [h1, h2, h3, h4, valid_true, valid_false, given_eq, bind, Except.bind, pure, Except.pure,
      Lynx.Except.andAlso, Erlang.erlang.«not/1»]
  rcases isBool_bound min_int 1 21 with h5 | h5
  rotate_left
  · simp [h1, h2, h3, h4, h5, valid_true, valid_false, given_eq, bind, Except.bind, pure, Except.pure,
      Lynx.Except.andAlso, Erlang.erlang.«not/1»]
  rcases member_cases sign_display [Term.atom "nil", Term.atom "auto", Term.atom "always",
      Term.atom "except_zero", Term.atom "negative", Term.atom "never"] with h6 | h6
  rotate_left
  · simp [h1, h2, h3, h4, h5, h6, valid_true, valid_false, given_eq, bind, Except.bind, pure, Except.pure,
      Lynx.Except.andAlso, Erlang.erlang.«not/1»]
  rcases member_cases trailing [Term.atom "nil", Term.atom "auto", Term.atom "strip_if_integer"] with h7 | h7
  rotate_left
  · simp [h1, h2, h3, h4, h5, h6, h7, valid_true, valid_false, given_eq, bind, Except.bind, pure, Except.pure,
      Lynx.Except.andAlso, Erlang.erlang.«not/1»]
  rcases member_cases priority [Term.atom "nil", Term.atom "auto", Term.atom "more_precision",
      Term.atom "less_precision"] with h8 | h8
  rotate_left
  · simp [h1, h2, h3, h4, h5, h6, h7, h8, valid_true, valid_false, given_eq, bind, Except.bind, pure, Except.pure,
      Lynx.Except.andAlso, Erlang.erlang.«not/1»]
  rcases isBool_bound both_fd 0 6176 with h9 | h9
  rotate_left
  · simp [h1, h2, h3, h4, h5, h6, h7, h8, h9, valid_true, valid_false, given_eq, bind, Except.bind, pure, Except.pure,
      Lynx.Except.andAlso, Erlang.erlang.«not/1»]
  rcases isBool_bound min_fd 0 6176 with h10 | h10
  rotate_left
  · simp [h1, h2, h3, h4, h5, h6, h7, h8, h9, h10, valid_true, valid_false, given_eq, bind, Except.bind, pure, Except.pure,
      Lynx.Except.andAlso, Erlang.erlang.«not/1»]
  rcases isBool_bound max_fd 0 6176 with h11 | h11
  rotate_left
  · simp [h1, h2, h3, h4, h5, h6, h7, h8, h9, h10, h11, valid_true, valid_false, given_eq, bind, Except.bind, pure, Except.pure,
      Lynx.Except.andAlso, Erlang.erlang.«not/1»]
  rcases isBool_places max_int with h12 | h12
  rotate_left
  · simp [h1, h2, h3, h4, h5, h6, h7, h8, h9, h10, h11, h12, valid_true, valid_false, given_eq, bind, Except.bind, pure, Except.pure,
      Lynx.Except.andAlso, Erlang.erlang.«not/1»]
  rcases isBool_fraction min_sd max_sd priority min_fd max_fd both_fd with h13 | h13
  rotate_left
  · simp [h1, h2, h3, h4, h5, h6, h7, h8, h9, h10, h11, h12, h13, valid_true, valid_false, given_eq, bind, Except.bind, pure, Except.pure,
      Lynx.Except.andAlso, Erlang.erlang.«not/1»]
  rcases isBool_increment nearest with h14 | h14
  rotate_left
  · simp [h1, h2, h3, h4, h5, h6, h7, h8, h9, h10, h11, h12, h13, h14, valid_true, valid_false, given_eq, bind, Except.bind, pure, Except.pure,
      Lynx.Except.andAlso, Erlang.erlang.«not/1»]
  obtain ⟨minimum, maximum, both, hf, hb1, hb2, hb3, hfr⟩ :=
    fraction_facts min_sd max_sd priority min_fd max_fd both_fd default hd h9 h10 h11 h13
  have hm := mode_valid mode h1
  unfold «defaulted_fields/3» «rounding_fields?/1»
  simp only [keys, spec_fraction]
  simp [h1, h2, h3, h4, h5, h6, h7, h8, h9, h10, h11, h12, h13, h14, hf, hb1, hb2, hb3, hfr, hm,
    valid_true, given_eq, mode_eq, «given_options/2», keys, bind, Except.bind, pure, Except.pure,
    Lynx.Except.andAlso]

/-- `options_validated/13` itself: its `requires` is `bound?(default, 0, 6143)`. -/
theorem validated_law (mode min_sd max_sd min_int max_int sign_display trailing priority both_fd
    min_fd max_fd nearest default : Term)
    (requires : «options_validated:requires/13» mode min_sd max_sd min_int max_int sign_display
      trailing priority both_fd min_fd max_fd nearest default = .ok Term.true) :
    «options_validated:ensures/13» mode min_sd max_sd min_int max_int sign_display trailing priority
      both_fd min_fd max_fd nearest default = .ok Term.true := by
  have h : «bound?/3» default (.integer 0) (.integer 6143) = .ok (.atom "true") := requires
  apply validated_holds
  rcases (bound_true _ _ _).mp h with h | ⟨d, h, h0, h1⟩
  · exact .inl h
  · exact .inr ⟨d, h, h0, h1⟩

end Elixir.Localize.Utils.DecimalLawsTest
