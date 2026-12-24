module

public import Elixir.Localize.Unit.ConversionLawsTest

@[expose] public section

/-!
Lemmas for the group "linear conversion" of `Localize.Unit.ConversionLawsTest`. `add_names` gives the sum `Exact.add/2` returns as a ratio equal to the exact sum, and `unit_facts` takes a unit map apart into its factor and offset. They are copies of those in `Localize.Unit.MixedLawsTest`'s `mixed_split_lemmas`, which a postlude cannot import.
-/

open Lynx

namespace Elixir.Localize.Unit.ConversionLawsTest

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

theorem int_or (t : Term) :
    (∃ n, t = .integer n) ∨ Erlang.erlang.«is_integer/1» t = .ok (.atom "false") := by
  cases t <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false]

theorem integer_of {t : Term} (h : Erlang.erlang.«is_integer/1» t = .ok (.atom "true")) : ∃ n, t = .integer n := by
  cases t <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at h ⊢

theorem unit_facts (u : Term) (h : «unit?/1» u = .ok (.atom "true")) :
    ∃ fn fd on od : Int,
      Term.getMapKeys [.atom "factor"] u = [.tuple #[.integer fn, .integer fd]] ∧
      Term.getMapKeys [.atom "offset"] u = [.tuple #[.integer on, .integer od]] ∧
      Term.getMapKeys [.atom "factor", .atom "offset"] u =
        [.tuple #[.integer fn, .integer fd], .tuple #[.integer on, .integer od]] ∧
      0 < fn ∧ 0 < fd ∧ 0 < od := by
  simp only [«unit?/1»] at h
  split at h
  · rename_i a b c d keys
    obtain ⟨entries, rfl, -, look⟩ := Term.getMapKeys_eq_cons keys
    have lf := look (.atom "factor", .tuple ⟨[a, b]⟩) (by simp)
    have lo := look (.atom "offset", .tuple ⟨[c, d]⟩) (by simp)
    simp only [Lynx.Except.guard] at h
    rcases int_or a with ⟨fn, rfl⟩ | na
    rotate_left
    · simp [na, Lynx.Except.andAlso, Except.tryWith] at h
    rcases int_or b with ⟨fd, rfl⟩ | nb
    rotate_left
    · simp [nb, Lynx.Except.andAlso, Except.tryWith] at h
    rcases int_or c with ⟨on, rfl⟩ | nc
    rotate_left
    · simp [nc, Lynx.Except.andAlso, Except.tryWith] at h
    rcases int_or d with ⟨od, rfl⟩ | nd
    rotate_left
    · simp [nd, Lynx.Except.andAlso, Except.tryWith] at h
    by_cases p1 : 0 < fn <;> by_cases p2 : 0 < fd <;> by_cases p3 : 0 < od <;>
      simp [Lynx.Except.andAlso, Except.tryWith, Erlang.erlang.«is_integer/1», p1, p2, p3] at h
    refine ⟨fn, fd, on, od, ?_, ?_, keys, p1, p2, p3⟩
    · rw [Term.getMapKeys_single]; simp at lf; simp [lf]
    · rw [Term.getMapKeys_single]; simp at lo; simp [lo]
  · simp at h

end Elixir.Localize.Unit.ConversionLawsTest
