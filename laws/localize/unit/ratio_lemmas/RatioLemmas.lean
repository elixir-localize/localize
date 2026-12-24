module

public import Elixir.Localize.Unit.ExactLawsTest

@[expose] public section

/-!
Lemmas for the group "ratio arithmetic" of `Localize.Unit.ExactLawsTest`.
`Integer.gcd/2` is Euclid's algorithm on the magnitudes, so `lowest_terms/1`
divides both terms by their greatest common divisor, which divides each
exactly and leaves the denominator positive.
-/

open Lynx

namespace Elixir.Localize.Unit.ExactLawsTest

theorem gcd_positive_model (a b : Nat) :
    Elixir.Integer.«gcd_positive/2» (.integer a) (.integer b) = .ok (.integer (Nat.gcd a b)) := by
  induction b using Nat.strongRecOn generalizing a with
  | ind b ih =>
    by_cases aZero : a = 0
    · subst a
      rw [Elixir.Integer.«gcd_positive/2».eq_def]
      simp
    · by_cases bZero : b = 0
      · subst b
        rw [Elixir.Integer.«gcd_positive/2».eq_def]
        simp [aZero]
      · have recurse := ih (a % b) (Nat.mod_lt a (by omega)) b
        rw [Elixir.Integer.«gcd_positive/2».eq_def]
        split
        · simp_all
        · simp_all
        · have b0 : (b : Int) ≠ 0 := by omega
          simp only [bind, Except.bind, Erlang.erlang.«rem/2_nonneg» _ _ (Int.natCast_nonneg a) b0]
          rw [show ((a : Int) % (b : Int)) = ((a % b : Nat) : Int) by omega, recurse, Nat.gcd_comm b, ← Nat.gcd_rec, Nat.gcd_comm]

theorem gcd_model (a b : Int) :
    Elixir.Integer.«gcd/2» (.integer a) (.integer b) = .ok (.integer (Int.gcd a b)) := by
  simp [Elixir.Integer.«gcd/2», Lynx.Except.guard, Lynx.Except.andAlso, Erlang.erlang.«abs/1», gcd_positive_model, Int.gcd]

/-- `lowest_terms/1` names the same ratio, with a positive denominator. -/
theorem lowest_terms_names (n d : Int) (pos : 0 < d) :
    ∃ n' d' : Int, Elixir.Localize.Unit.Conversion.Exact.«lowest_terms/1» (.tuple #[.integer n, .integer d]) =
      .ok (.tuple #[.integer n', .integer d']) ∧ 0 < d' ∧ n' * d = n * d' := by
  have g0 : (Int.gcd n d : Int) ≠ 0 := by
    have := Int.gcd_pos_of_ne_zero_right n (show d ≠ 0 by omega); omega
  refine ⟨n.tdiv (Int.gcd n d), d.tdiv (Int.gcd n d), ?_, ?_, ?_⟩
  · simp only [Elixir.Localize.Unit.Conversion.Exact.«lowest_terms/1», gcd_model, bind, Except.bind,
      Erlang.erlang.«div/2_integers» _ _ g0, pure, Except.pure]
  · obtain ⟨k, hk⟩ := Int.gcd_dvd_right n d
    have nonneg : 0 ≤ (Int.gcd n d : Int) := Int.natCast_nonneg _
    generalize (Int.gcd n d : Int) = g at *
    subst hk
    rw [Int.mul_tdiv_cancel_left _ g0]
    apply Classical.byContradiction
    intro h
    have := Int.mul_nonpos_of_nonneg_of_nonpos nonneg (by omega : k ≤ 0)
    omega
  · obtain ⟨k, hk⟩ := Int.gcd_dvd_right n d
    obtain ⟨j, hj⟩ := Int.gcd_dvd_left n d
    generalize (Int.gcd n d : Int) = g at *
    subst hk hj
    rw [Int.mul_tdiv_cancel_left _ g0, Int.mul_tdiv_cancel_left _ g0]
    simp only [Int.mul_comm, Int.mul_left_comm]

theorem names_model (x y n d : Int) :
    «names?/3» (.tuple #[.integer x, .integer y]) (.integer n) (.integer d) =
      .ok (if 0 < y ∧ x * d = n * y then Term.true else Term.false) := by
  by_cases h1 : 0 < y <;> by_cases h2 : x * d = n * y <;>
    simp [«names?/3», Lynx.Except.guard, Lynx.Except.andAlso, Erlang.erlang.«is_integer/1», h1, h2]

/-- An integer term from the guard `is_integer/1`. -/
theorem integer_of {t : Term} (h : Erlang.erlang.«is_integer/1» t = .ok (.atom "true")) : ∃ n, t = .integer n := by
  cases t <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at h ⊢

/-- `add/2` names the sum, with a positive denominator. -/
theorem add_names (a b c d : Int) (hb : 0 < b) (hd : 0 < d) :
    ∃ n' d' : Int, Elixir.Localize.Unit.Conversion.Exact.«add/2» (.tuple #[.integer a, .integer b])
        (.tuple #[.integer c, .integer d]) = .ok (.tuple #[.integer n', .integer d']) ∧
      0 < d' ∧ n' * (b * d) = (a * d + c * b) * d' := by
  by_cases c0 : c = 0
  · subst c0
    refine ⟨a, b, by simp [Elixir.Localize.Unit.Conversion.Exact.«add/2»], hb, ?_⟩
    simp [Int.mul_comm, Int.mul_left_comm]
  · obtain ⟨n', d', h, pos, eq⟩ := lowest_terms_names (a * d + c * b) (b * d) (Int.mul_pos hb hd)
    refine ⟨n', d', ?_, pos, eq⟩
    rw [Elixir.Localize.Unit.Conversion.Exact.«add/2»]
    simp only [bind, Except.bind, Erlang.erlang.«*/2_integers», Erlang.erlang.«+/2_integers»]
    · exact h
    · intro e; injection e with e; exact c0 e

/-- The integers and positive denominators the arithmetic laws require. -/
theorem ratio_requires {t1 t2 t3 t4 : Term}
    (i1 : Erlang.erlang.«is_integer/1» t1 = .ok (.atom "true"))
    (i2 : Erlang.erlang.«is_integer/1» t2 = .ok (.atom "true"))
    (p1 : Erlang.erlang.«>/2» t2 (.integer 0) = .ok (.atom "true"))
    (i3 : Erlang.erlang.«is_integer/1» t3 = .ok (.atom "true"))
    (i4 : Erlang.erlang.«is_integer/1» t4 = .ok (.atom "true"))
    (p2 : Erlang.erlang.«>/2» t4 (.integer 0) = .ok (.atom "true")) :
    ∃ a b c d : Int, t1 = .integer a ∧ t2 = .integer b ∧ t3 = .integer c ∧ t4 = .integer d ∧
      0 < b ∧ 0 < d := by
  obtain ⟨a, rfl⟩ := integer_of i1
  obtain ⟨b, rfl⟩ := integer_of i2
  obtain ⟨c, rfl⟩ := integer_of i3
  obtain ⟨d, rfl⟩ := integer_of i4
  exact ⟨a, b, c, d, rfl, rfl, rfl, rfl, by simpa [Lynx.Term.true] using p1,
    by simpa [Lynx.Term.true] using p2⟩

theorem ordered_model (x y : Int) :
    «ordered/2» (.integer x) (.integer y) =
      .ok (if x < y then .atom "lt" else if y < x then .atom "gt" else .atom "eq") := by
  by_cases h1 : x < y
  · simp [«ordered/2», Lynx.Except.guard, Erlang.erlang.«</2», h1, Int.compare_eq_lt.mpr h1]
  · by_cases h2 : y < x
    · have : ¬ compare x y = .lt := by rw [Int.compare_eq_lt]; omega
      simp [«ordered/2», Lynx.Except.guard, Erlang.erlang.«</2», h1, h2, Ordering.isLT_iff_eq_lt, this]
    · have : ¬ compare x y = .lt := by rw [Int.compare_eq_lt]; omega
      simp [«ordered/2», Lynx.Except.guard, Erlang.erlang.«</2», h1, h2, Ordering.isLT_iff_eq_lt, this]

end Elixir.Localize.Unit.ExactLawsTest
