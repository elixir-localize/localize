module

public import Elixir.Localize.Unit.MixedLawsTest

@[expose] public section

/-!
Lemmas for the group "mixed split" of `Localize.Unit.MixedLawsTest`. `Mixed.whole_numbers/2` divides what is left by each unit's factor and truncates, so the whole number has the sign of what is left and the remainder is the truncated division's remainder scaled by the unit: below one of the unit and of the same sign (`step_arith`). `whole_takes` follows the units down the list. The gcd and `add/2` lemmas are copies of those in `ratio_lemmas`, which a postlude of another test module cannot import.
-/

open Lynx

namespace Elixir.Localize.Unit.MixedLawsTest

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

theorem int_or (t : Term) :
    (∃ n, t = .integer n) ∨ Erlang.erlang.«is_integer/1» t = .ok (.atom "false") := by
  cases t <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false]

theorem unit_facts (u : Term) (h : «unit?/1» u = .ok (.atom "true")) :
    ∃ fn fd on od : Int,
      Term.getMapKeys [.atom "factor"] u = [.tuple #[.integer fn, .integer fd]] ∧
      Term.getMapKeys [.atom "offset"] u = [.tuple #[.integer on, .integer od]] ∧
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
    refine ⟨fn, fd, on, od, ?_, ?_, p1, p2, p3⟩
    · rw [Term.getMapKeys_single]; simp at lf; simp [lf]
    · rw [Term.getMapKeys_single]; simp at lo; simp [lo]
  · simp at h

/-- A product with a positive factor has the sign of the other. -/

theorem sign_of_product {N b y R : Int} (e : N * b = y * R) (hb : 0 < b) (hy : 0 < y) :
    (0 ≤ R → 0 ≤ N) ∧ (R ≤ 0 → N ≤ 0) := by
  constructor
  · intro hR
    apply Classical.byContradiction
    intro hN
    have := Int.mul_neg_of_neg_of_pos (show N < 0 by omega) hb
    have := Int.mul_nonneg (Int.le_of_lt hy) hR
    omega
  · intro hR
    apply Classical.byContradiction
    intro hN
    have := Int.mul_pos (show 0 < N by omega) hb
    have := Int.mul_nonpos_of_nonneg_of_nonpos (Int.le_of_lt hy) hR
    omega

/-- The whole number of a unit taken from a quantity leaves less than one of
the unit, of the quantity's sign. `x / y` is the quantity, `a / b` the same
quantity as the code holds it, and `fn / fd` the unit. -/

theorem step_arith (a b x y fn fd : Int) (hb : 0 < b) (hy : 0 < y) (hfn : 0 < fn) (hfd : 0 < fd)
    (e : a * y = x * b) :
    ((x * fd - (a * fd).tdiv (b * fn) * fn * y).natAbs : Int) * fd < fn * (y * fd) ∧
      0 ≤ (x * fd - (a * fd).tdiv (b * fn) * fn * y) * x ∧
      0 ≤ (a * fd).tdiv (b * fn) * x ∧
      (((a * fd).tdiv (b * fn)).natAbs : Int) * fn * y ≤ (x.natAbs : Int) * fd := by
  generalize hw : (a * fd).tdiv (b * fn) = w
  generalize hN : x * fd - w * fn * y = N
  have dm := Int.tmod_def (a * fd) (b * fn)
  rw [hw] at dm
  generalize hR : (a * fd).tmod (b * fn) = R at dm
  have key : N * b = y * R := by grind
  have bfn : 0 < b * fn := Int.mul_pos hb hfn
  have xs := sign_of_product (show x * b = y * a by grind) hb hy
  have Ns := sign_of_product key hb hy
  have lt_of : N * b < (y * fn) * b → N < y * fn := fun h => Int.lt_of_mul_lt_mul_right h (Int.le_of_lt hb)
  rcases (show 0 ≤ a ∨ a < 0 by omega) with a0 | a0
  · have R0 : 0 ≤ R := hR ▸ Int.tmod_nonneg _ (Int.mul_nonneg a0 (Int.le_of_lt hfd))
    have R1 : R < b * fn := hR ▸ Int.tmod_lt_of_pos _ bfn
    have N0 := Ns.1 R0
    have x0 := xs.1 a0
    have yR : y * R < y * (b * fn) := Int.mul_lt_mul_of_pos_left R1 hy
    have Nlt : N < y * fn := lt_of (by grind)
    have := Int.mul_lt_mul_of_pos_right Nlt hfd
    have w0 : 0 ≤ w := hw ▸ Int.tdiv_nonneg (Int.mul_nonneg a0 (Int.le_of_lt hfd)) (Int.le_of_lt bfn)
    refine ⟨?_, Int.mul_nonneg N0 x0, Int.mul_nonneg w0 x0, ?_⟩
    · rw [show (N.natAbs : Int) = N by omega]
      grind
    · rw [show (w.natAbs : Int) = w by omega, show (x.natAbs : Int) = x by omega]
      omega
  · have neg := Int.neg_tmod (a * fd) (b * fn)
    have na : 0 ≤ -(a * fd) := by
      have := Int.mul_neg_of_neg_of_pos a0 hfd
      omega
    have R0 : R ≤ 0 := by
      have := Int.tmod_nonneg (b * fn) na
      omega
    have R1 : -R < b * fn := by
      have := Int.tmod_lt_of_pos (-(a * fd)) bfn
      omega
    have N0 := Ns.2 R0
    have x0 := xs.2 (Int.le_of_lt a0)
    have key' : (-N) * b = y * (-R) := by grind
    have yR : y * (-R) < y * (b * fn) := Int.mul_lt_mul_of_pos_left R1 hy
    have Nlt : -N < y * fn := Int.lt_of_mul_lt_mul_right (show (-N) * b < (y * fn) * b by grind) (Int.le_of_lt hb)
    have := Int.mul_lt_mul_of_pos_right Nlt hfd
    have w0 : w ≤ 0 := by
      have := Int.tdiv_nonneg na (Int.le_of_lt bfn)
      rw [Int.neg_tdiv, hw] at this
      omega
    refine ⟨?_, ?_, ?_, ?_⟩
    · rw [show (N.natAbs : Int) = -N by omega]
      grind
    · have := Int.mul_nonneg (show 0 ≤ -N by omega) (show 0 ≤ -x by omega)
      grind
    · have := Int.mul_nonneg (show 0 ≤ -w by omega) (show 0 ≤ -x by omega)
      grind
    · rw [show (w.natAbs : Int) = -w by omega, show (x.natAbs : Int) = -x by omega]
      have : -w * fn * y = -(w * fn * y) := by grind
      have : -x * fd = -(x * fd) := by grind
      omega

theorem units_facts (t : Term) (h : «units?/1» t = .ok (.atom "true")) :
    ∃ u rest, t = .cons u rest ∧ «unit?/1» u = .ok (.atom "true") ∧
      (rest = .nil ∨ «units?/1» rest = .ok (.atom "true")) := by
  unfold «units?/1» at h
  split at h
  · exact ⟨_, _, rfl, h, Or.inl rfl⟩
  · simp only [Lynx.Except.andAlso_eq_true] at h
    exact ⟨_, _, rfl, h.1, Or.inr h.2⟩
  · simp at h

theorem units_not_nil (rest : Term) (h : «units?/1» rest = .ok (.atom "true")) : rest ≠ .nil := by
  rintro rfl
  simp [«units?/1»] at h

theorem whole_takes (units : Term) (hu : «units?/1» units = .ok (.atom "true")) (a b x y : Int)
    (hb : 0 < b) (hy : 0 < y) (e : a * y = x * b) :
    ∃ ws r, Elixir.Localize.Unit.Conversion.Mixed.«whole_numbers/2» (.tuple #[.integer a, .integer b]) units =
        .ok (.tuple #[ws, r]) ∧
      «takes?/4» ws units (.tuple #[.integer x, .integer y]) r = .ok (.atom "true") := by
  obtain ⟨u, rest, rfl, hu1, hrest⟩ := units_facts units hu
  obtain ⟨fn, fd, on, od, gf, -, pfn, pfd, -⟩ := unit_facts u hu1
  rcases hrest with rfl | hrest
  · refine ⟨.nil, .tuple #[.integer a, .integer b], ?_, ?_⟩
    · rw [Elixir.Localize.Unit.Conversion.Mixed.«whole_numbers/2».eq_def]; rfl
    · rw [«takes?/4».eq_def]
      have : x * b = a * y := by grind
      simp [«same?/2», Lynx.Except.guard, Lynx.Except.andAlso, Erlang.erlang.«is_integer/1», hb, this]
  · have ne := units_not_nil rest hrest
    have bfn : b * fn ≠ 0 := by have := Int.mul_pos hb pfn; omega
    generalize hw : (a * fd).tdiv (b * fn) = w
    obtain ⟨n2, d2, hadd, pd2, eq2⟩ := add_names a b (-(w * fn)) fd hb pfd
    have eqn : n2 * (y * fd) = (x * fd - w * fn * y) * d2 := by
      apply Int.eq_of_mul_eq_mul_left (show b ≠ 0 by omega)
      grind
    obtain ⟨ws, r, hws, ht⟩ := whole_takes rest hrest n2 d2 (x * fd - w * fn * y) (y * fd) pd2
      (Int.mul_pos hy pfd) eqn
    refine ⟨.cons (.integer w) ws, r, ?_, ?_⟩
    · rw [Elixir.Localize.Unit.Conversion.Mixed.«whole_numbers/2».eq_def]
      split
      · rename_i h; simp at h; exact absurd h.2 ne
      · simp [gf, Elixir.Localize.Unit.Conversion.Exact.«divide/2», Elixir.Localize.Unit.Conversion.Exact.«multiply/2»,
          Elixir.Localize.Unit.Conversion.Exact.«subtract/2», Erlang.erlang.«div/2_integers» _ _ bfn, hw, hadd, hws]
    · have step := step_arith a b x y fn fd hb hy pfn pfd e
      rw [hw] at step
      rw [«takes?/4».eq_def]
      simp [gf, «within?/4», «below?/3», «same_sign?/2», Erlang.erlang.«abs/1», ht]
      exact ⟨step.2.2.1, step.2.2.2, step.1, step.2.1⟩

theorem integer_of {t : Term} (h : Erlang.erlang.«is_integer/1» t = .ok (.atom "true")) : ∃ n, t = .integer n := by
  cases t <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at h ⊢

end Elixir.Localize.Unit.MixedLawsTest
