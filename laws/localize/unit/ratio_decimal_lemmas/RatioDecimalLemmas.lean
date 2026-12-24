module

public import Elixir.Localize.Unit.ExactLawsTest

@[expose] public section

/-!
Lemmas for the group "ratio to decimal" of `Localize.Unit.ExactLawsTest`. `lowest_terms_model` reduces the ratio and records that its terms are coprime, `strip_model` takes the twos and fives out of the denominator, and `finite_exact` writes a denominator of twos and fives as a power of ten exactly. For any other denominator `not_finite` shows that no power of ten makes the ratio an integer, `leading_model` puts the scaled quotient between 10^33 and 10^34, and `round_facts` and `near_core` show the coefficient rounds it to within half a unit, which `near_shift` keeps when a coefficient of 10^34 loses its last zero. The gcd, power and `Decimal` lemmas are copies of those in `ratio_lemmas` and `decimal_ratio_lemmas`, since a postlude of one group cannot import another's.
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

theorem integer_of {t : Term} (h : Erlang.erlang.«is_integer/1» t = .ok (.atom "true")) : ∃ n, t = .integer n := by
  cases t <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at h ⊢

theorem isGE_decide (a b : Int) : (compare a b).isGE = decide (b ≤ a) := by
  by_cases h : a < b
  · rw [Int.compare_eq_lt.mpr h]; simp; omega
  · by_cases h2 : a = b
    · subst h2; rw [Int.compare_eq_eq.mpr rfl]; simp
    · rw [Int.compare_eq_gt.mpr (by omega)]; simp; omega

theorem gt_decide (a b : Int) : (compare a b = .gt) = (b < a) := by
  by_cases h : b < a
  · simp [Int.compare_eq_gt.mpr h, h]
  · simp [h]; intro hc; exact h (Int.compare_eq_gt.mp hc)

theorem sq_pow (b : Int) (n : Nat) : (b * b) ^ n = b ^ (2 * n) := by
  induction n with
  | zero => simp
  | succ n ih => rw [Int.pow_succ, ih, show 2 * (n + 1) = 2 * n + 1 + 1 by omega, Int.pow_succ, Int.pow_succ, Int.mul_assoc]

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

def decimalMap (s c e : Int) : Term :=
  .map [(.atom "__struct__", .atom "Elixir.Decimal"), (.atom "sign", .integer s),
    (.atom "coef", .integer c), (.atom "exp", .integer e)]

theorem decimal_new_eval (s c e : Int) (hs : s = 1 ∨ s = -1) (hc : 0 ≤ c) :
    Elixir.Decimal.«new/3» (.integer s) (.integer c) (.integer e) = .ok (decimalMap s c e) := by
  rcases hs with rfl | rfl <;>
    simp [Elixir.Decimal.«new/3», decimalMap, Lynx.Except.guard, Lynx.Except.tryWith, Lynx.Except.andAlso,
      Lynx.Except.orElse, Lynx.Term.isMember, Erlang.erlang.«is_integer/1», isGE_decide, hc]

theorem pow_any (b : Int) (k : Nat) :
    Elixir.Integer.«pow/2» (.integer b) (.integer k) = .ok (.integer (b ^ k)) := by
  have hpow := integer_pow_eval k b 1
  have hk : (if k = 0 then (1 : Int) else 1 * b ^ k) = b ^ k := by split <;> simp_all
  rw [hk] at hpow
  have hnlt : ¬ compare (k : Int) 0 = .lt := fun h => by have := Int.compare_eq_lt.mp h; omega
  have hge : (compare (k : Int) 0).isGE = true := by rw [isGE_decide]; simp
  simp [Elixir.Integer.«pow/2», Elixir.Kernel.«**/2», Lynx.Except.andAlso, Erlang.erlang.«is_integer/1»,
    Erlang.erlang.«>=/2», Erlang.erlang.«</2», hge, hnlt, hpow]

theorem strip_model : ∀ (k : Nat) (N F c : Int), N.toNat = k → 0 < N → 2 ≤ F →
    ∃ R j : Int, Elixir.Localize.Unit.Conversion.Exact.«strip_factor/3» (.integer N) (.integer F) (.integer c) =
      .ok (.tuple #[.integer R, .integer (c + j)]) ∧ 0 ≤ j ∧ N = R * F ^ j.toNat ∧ 0 < R ∧ ¬ F ∣ R := by
  intro k
  induction k using Nat.strongRecOn with
  | _ k ih =>
    intro N F c hk hN hF
    rw [Elixir.Localize.Unit.Conversion.Exact.«strip_factor/3».eq_def]
    by_cases dv : F ∣ N
    · obtain ⟨q, rfl⟩ := dv
      have hq : 0 < q := by
        rcases Int.lt_or_le 0 q with h | h
        · exact h
        · have := Int.mul_nonpos_of_nonneg_of_nonpos (show 0 ≤ F by omega) h; omega
      have lt : q.toNat < k := by
        have : q < F * q := by
          have := Int.mul_le_mul_of_nonneg_right (show 2 ≤ F from hF) (Int.le_of_lt hq); omega
        omega
      obtain ⟨R, j, h, hj, eq, hR, nd⟩ := ih q.toNat lt q F (c + 1) rfl hq hF
      have tm : (F * q).tmod F = 0 := by simp [Int.mul_tmod_right]
      have td : (F * q).tdiv F = q := Int.mul_tdiv_cancel_left q (by omega)
      refine ⟨R, j + 1, ?_, by omega, ?_, hR, nd⟩
      · simp [Lynx.Except.guard, Lynx.Except.tryWith, Erlang.erlang.«rem/2», Erlang.erlang.«div/2», tm, td,
          show F ≠ 0 by omega, h, Int.add_assoc]
        omega
      · rw [eq, show (j + 1).toNat = j.toNat + 1 by omega, Int.pow_succ]; grind
    · have tm : N.tmod F ≠ 0 := fun h => dv (Int.dvd_of_tmod_eq_zero h)
      refine ⟨N, 0, ?_, by omega, by simp, hN, dv⟩
      simp [Lynx.Except.guard, Lynx.Except.tryWith, Erlang.erlang.«rem/2», tm, show F ≠ 0 by omega]

theorem tdiv_bounds (m b : Int) (hb : 0 < b) (D : Nat) (lo : 10 ^ D ≤ m.tdiv b) (hi : m.tdiv b < 10 ^ (D + 1))
    (hm : 0 ≤ m) : b * 10 ^ D ≤ m ∧ m < b * 10 ^ (D + 1) := by
  have h1 := Int.tmod_def m b
  have h2 := Int.tmod_nonneg b hm
  have h3 := Int.tmod_lt_of_pos m hb
  constructor
  · have := Int.mul_le_mul_of_nonneg_left lo (Int.le_of_lt hb); omega
  · have : b * (m.tdiv b + 1) ≤ b * 10 ^ (D + 1) := Int.mul_le_mul_of_nonneg_left (by omega) (Int.le_of_lt hb)
    rw [Int.mul_add] at this; omega

theorem tdiv_lt (m b : Int) (hb : 2 ≤ b) (hm : 0 ≤ m) (q0 : 0 < m.tdiv b) : m.tdiv b < m := by
  have h1 := Int.tmod_def m b
  have h2 := Int.tmod_nonneg b hm
  have := Int.mul_le_mul_of_nonneg_right hb (Int.le_of_lt q0)
  omega

theorem digits_model : ∀ (k : Nat) (m c : Int), m.toNat = k → 0 < m →
    ∃ D : Nat, Elixir.Localize.Unit.Conversion.Exact.«digits/2» (.integer m) (.integer c) = .ok (.integer (c + D)) ∧
      10 ^ D ≤ m ∧ m < 10 ^ (D + 1) := by
  intro k
  induction k using Nat.strongRecOn with
  | _ k ih =>
    intro m c hk hm
    rw [Elixir.Localize.Unit.Conversion.Exact.«digits/2».eq_def]
    by_cases big : 10000000000000000 ≤ m
    · have q0 : 0 < m.tdiv 10000000000000000 := by
        have := Int.tdiv_le_tdiv (c := 10000000000000000) (by decide) big
        simp at this; omega
      have lt : (m.tdiv 10000000000000000).toNat < k := by
        have := tdiv_lt m 10000000000000000 (by decide) (by omega) q0; omega
      obtain ⟨D, h, lo, hi⟩ := ih _ lt (m.tdiv 10000000000000000) (c + 16) rfl q0
      refine ⟨D + 16, ?_, ?_⟩
      · simp [Lynx.Except.guard, isGE_decide, big, Erlang.erlang.«div/2», Erlang.erlang.«>=/2», h]
        omega
      · obtain ⟨b1, b2⟩ := tdiv_bounds m _ (by decide) D lo hi (by omega)
        rw [show D + 16 = 16 + D by omega, show 16 + D + 1 = 16 + (D + 1) by omega, Int.pow_add, Int.pow_add]
        exact ⟨b1, b2⟩
    · by_cases ten : 10 ≤ m
      · have q0 : 0 < m.tdiv 10 := by
          have := Int.tdiv_le_tdiv (c := 10) (by decide) ten
          simp at this; omega
        have lt : (m.tdiv 10).toNat < k := by
          have := tdiv_lt m 10 (by decide) (by omega) q0; omega
        obtain ⟨D, h, lo, hi⟩ := ih _ lt (m.tdiv 10) (c + 1) rfl q0
        refine ⟨D + 1, ?_, ?_⟩
        · simp [Lynx.Except.guard, isGE_decide, big, ten, Erlang.erlang.«div/2», Erlang.erlang.«>=/2», h]
          omega
        · obtain ⟨b1, b2⟩ := tdiv_bounds m _ (by decide) D lo hi (by omega)
          rw [show D + 1 = 1 + D by omega, show 1 + D + 1 = 1 + (D + 1) by omega, Int.pow_add, Int.pow_add]
          exact ⟨b1, b2⟩
      · refine ⟨0, ?_, ?_⟩
        · simp [Lynx.Except.guard, isGE_decide, big, ten, Erlang.erlang.«>=/2»]
        · simp; omega

theorem lowest_terms_model (n d : Int) (pos : 0 < d) :
    ∃ g j k : Int, Elixir.Localize.Unit.Conversion.Exact.«lowest_terms/1» (.tuple #[.integer n, .integer d]) =
      .ok (.tuple #[.integer j, .integer k]) ∧ n = g * j ∧ d = g * k ∧ 0 < g ∧ 0 < k ∧
      Nat.Coprime j.natAbs k.natAbs := by
  have gp : 0 < Int.gcd n d := Int.gcd_pos_of_ne_zero_right n (show d ≠ 0 by omega)
  have g0 : (Int.gcd n d : Int) ≠ 0 := by omega
  obtain ⟨k, hk⟩ := Int.gcd_dvd_right n d
  obtain ⟨j, hj⟩ := Int.gcd_dvd_left n d
  have cop := Nat.coprime_div_gcd_div_gcd (m := n.natAbs) (n := d.natAbs) gp
  have tj : n.tdiv (Int.gcd n d) = j := by
    have := Int.mul_tdiv_cancel_left j g0
    rw [← hj] at this; exact this
  have tk : d.tdiv (Int.gcd n d) = k := by
    have := Int.mul_tdiv_cancel_left k g0
    rw [← hk] at this; exact this
  have aj : n.natAbs = Int.gcd n d * j.natAbs := by
    have := congrArg Int.natAbs hj
    rw [Int.natAbs_mul] at this; simpa using this
  have ak : d.natAbs = Int.gcd n d * k.natAbs := by
    have := congrArg Int.natAbs hk
    rw [Int.natAbs_mul] at this; simpa using this
  have nonneg : 0 ≤ (Int.gcd n d : Int) := Int.natCast_nonneg _
  refine ⟨Int.gcd n d, j, k, ?_, hj, hk, by omega, ?_, ?_⟩
  · simp only [Elixir.Localize.Unit.Conversion.Exact.«lowest_terms/1», gcd_model, bind, Except.bind,
      Erlang.erlang.«div/2_integers» _ _ g0, pure, Except.pure, tj, tk]
  · apply Classical.byContradiction
    intro h
    have := Int.mul_nonpos_of_nonneg_of_nonpos nonneg (by omega : k ≤ 0)
    omega
  · have e1 : n.natAbs / Int.gcd n d = j.natAbs := by
      conv => lhs; rw [aj]
      exact Nat.mul_div_cancel_left _ gp
    have e2 : d.natAbs / Int.gcd n d = k.natAbs := by
      conv => lhs; rw [ak]
      exact Nat.mul_div_cancel_left _ gp
    have : Int.gcd n d = n.natAbs.gcd d.natAbs := rfl
    rw [← this, e1, e2] at cop
    exact cop

theorem coprime_ten (r : Nat) (h2 : ¬ 2 ∣ r) (h5 : ¬ 5 ∣ r) : Nat.Coprime r 10 := by
  have small : ∀ g < 11, g ∣ 10 → g = 1 ∨ g = 2 ∨ g = 5 ∨ g = 10 := by decide
  have gd := Nat.gcd_dvd_right r 10
  have gr := Nat.gcd_dvd_left r 10
  rcases small _ (by have := Nat.le_of_dvd (by decide) gd; omega) gd with h | h | h | h
  · exact h
  · rw [h] at gr; exact absurd gr h2
  · rw [h] at gr; exact absurd gr h5
  · rw [h] at gr; exact absurd (Nat.dvd_trans (by decide) gr) h2

/-- A ratio whose reduced denominator keeps a factor other than 2 or 5 has no finite decimal
expansion. -/

theorem not_finite (g j k R odd : Int) (t f K : Nat) (hg : 0 < g) (hR : 0 < R) (R1 : R ≠ 1)
    (cop : Nat.Coprime j.natAbs k.natAbs) (hk : k = odd * 2 ^ t) (ho : odd = R * 5 ^ f)
    (n2 : ¬ (2 : Int) ∣ R) (n5 : ¬ (5 : Int) ∣ R) : ¬ (g * k ∣ g * j * 10 ^ K) := by
  intro h
  rw [Int.mul_assoc] at h
  have h1 := Int.dvd_of_mul_dvd_mul_left (show g ≠ 0 by omega) h
  have h2 : k.natAbs ∣ j.natAbs * 10 ^ K := by
    have := Int.natAbs_dvd_natAbs.mpr h1
    simpa [Int.natAbs_mul, Int.natAbs_pow] using this
  have h3 : k.natAbs ∣ 10 ^ K := (Nat.Coprime.symm cop).dvd_of_dvd_mul_left h2
  have h4 : R.natAbs ∣ k.natAbs := by
    apply Int.natAbs_dvd_natAbs.mpr
    rw [hk, ho]
    exact ⟨5 ^ f * 2 ^ t, by grind⟩
  have c2 : ¬ 2 ∣ R.natAbs := fun d => n2 (Int.natAbs_dvd_natAbs.mp (by simpa using d))
  have c5 : ¬ 5 ∣ R.natAbs := fun d => n5 (Int.natAbs_dvd_natAbs.mp (by simpa using d))
  have cp := Nat.Coprime.pow_right K (coprime_ten _ c2 c5)
  have := cp.eq_one_of_dvd (Nat.dvd_trans h4 h3)
  omega

theorem scaled_eval (m k E : Int) :
    Elixir.Localize.Unit.Conversion.Exact.«scaled_quotient/3» (.integer m) (.integer k) (.integer E) =
      .ok (.tuple #[.integer (m * 10 ^ (-E).toNat), .integer (k * 10 ^ E.toNat)]) := by
  rw [Elixir.Localize.Unit.Conversion.Exact.«scaled_quotient/3»]
  by_cases h : 0 ≤ E
  · have e1 : (-E).toNat = 0 := by omega
    have e2 : E = (E.toNat : Int) := by omega
    simp [Lynx.Except.guard, isGE_decide, h, Erlang.erlang.«>=/2», e1]
    rw [e2, pow_any]; simp; rw [show max E 0 = E by omega]
  · have e1 : E.toNat = 0 := by omega
    have e2 : -E = ((-E).toNat : Int) := by omega
    simp [Lynx.Except.guard, isGE_decide, h, Erlang.erlang.«>=/2», e1]
    rw [e2, pow_any]; simp; rw [show max (-E) 0 = -E by omega]

theorem sign_eval (j : Int) :
    Elixir.Localize.Unit.Conversion.Exact.«sign/1» (.integer j) = .ok (.integer (if j < 0 then -1 else 1)) := by
  rw [Elixir.Localize.Unit.Conversion.Exact.«sign/1»]
  by_cases h : j < 0 <;> simp [Lynx.Except.guard, Erlang.erlang.«</2», h, Int.compare_eq_lt]

theorem sign_unit (j : Int) : (if j < 0 then (-1 : Int) else 1) = 1 ∨ (if j < 0 then (-1 : Int) else 1) = -1 := by
  split <;> simp

theorem finite_eval (j : Int) (t f : Nat) :
    Elixir.Localize.Unit.Conversion.Exact.«finite_decimal/3» (.integer j) (.integer t) (.integer f) =
      .ok (decimalMap (if j < 0 then -1 else 1) (j.natAbs * 2 ^ (max t f - t) * 5 ^ (max t f - f))
        (-(max t f : Nat))) := by
  rw [Elixir.Localize.Unit.Conversion.Exact.«finite_decimal/3»]
  have p2 := pow_any 2 0
  have p5 := pow_any 5 0
  simp at p2 p5
  have c0 : ∀ x y : Nat, (0 : Int) ≤ (j.natAbs : Int) * 2 ^ x * 5 ^ y := fun x y =>
    Int.mul_nonneg (Int.mul_nonneg (Int.natCast_nonneg _) (Int.le_of_lt (Int.pow_pos (by decide))))
      (Int.le_of_lt (Int.pow_pos (by decide)))
  by_cases h : f ≤ t
  · have mx : max t f = t := by omega
    have m1 : ((t - f : Nat) : Int) = (t : Int) - f := by omega
    have pa := pow_any 5 (t - f)
    rw [m1] at pa
    have dn := decimal_new_eval _ _ (-(t : Int)) (sign_unit j) (c0 0 (t - f))
    simp at dn
    simp [Erlang.erlang.«max/2», isGE_decide, h, mx, pow_any, pa, p2, sign_eval, Erlang.erlang.«abs/1», dn]
  · have mx : max t f = f := by omega
    have m1 : ((f - t : Nat) : Int) = (f : Int) - t := by omega
    have pa := pow_any 2 (f - t)
    rw [m1] at pa
    have h' : ¬ (t : Int) ≥ f := by omega
    have dn := decimal_new_eval _ _ (-(f : Int)) (sign_unit j) (c0 (f - t) 0)
    simp at dn
    simp [Erlang.erlang.«max/2», isGE_decide, h, h', mx, pow_any, pa, p5, sign_eval, Erlang.erlang.«abs/1», dn]

theorem ten_pos (x : Nat) : (0 : Int) < 10 ^ x := Int.pow_pos (by decide)

theorem ten_mono {x y : Nat} (h : x ≤ y) : (10 : Int) ^ x ≤ 10 ^ y := by
  obtain ⟨c, rfl⟩ := Nat.exists_eq_add_of_le h
  rw [Int.pow_add]
  have one : (1 : Int) ≤ 10 ^ c := by have := ten_pos c; omega
  have := Int.mul_le_mul_of_nonneg_left one (Int.le_of_lt (ten_pos x))
  simpa using this

theorem lower_bound (m k : Int) (a b pe qe B : Nat) (hm : 10 ^ a ≤ m) (hk : k < 10 ^ (b + 1))
    (h : B + (b + 1) + qe ≤ a + pe) : 10 ^ B * (k * 10 ^ qe) < m * 10 ^ pe := by
  have p1 : 10 ^ B * (k * 10 ^ qe) < 10 ^ B * (10 ^ (b + 1) * 10 ^ qe) := by
    apply Int.mul_lt_mul_of_pos_left _ (ten_pos B)
    exact Int.mul_lt_mul_of_pos_right hk (ten_pos qe)
  have p2 : (10 : Int) ^ B * (10 ^ (b + 1) * 10 ^ qe) = 10 ^ (B + (b + 1) + qe) := by
    rw [Int.pow_add (10 : Int) (B + (b + 1)) qe, Int.pow_add (10 : Int) B (b + 1), Int.mul_assoc]
  have p3 : (10 : Int) ^ (B + (b + 1) + qe) ≤ 10 ^ a * 10 ^ pe := by rw [← Int.pow_add]; exact ten_mono h
  have p4 : (10 : Int) ^ a * 10 ^ pe ≤ m * 10 ^ pe := Int.mul_le_mul_of_nonneg_right hm (Int.le_of_lt (ten_pos pe))
  omega

theorem upper_bound (m k : Int) (a b pe qe B : Nat) (hm : m < 10 ^ (a + 1)) (hk : 10 ^ b ≤ k)
    (h : a + 1 + pe ≤ B + b + qe) : m * 10 ^ pe < 10 ^ B * (k * 10 ^ qe) := by
  have p1 : m * 10 ^ pe < 10 ^ (a + 1) * 10 ^ pe := Int.mul_lt_mul_of_pos_right hm (ten_pos pe)
  have p2 : (10 : Int) ^ (a + 1) * 10 ^ pe ≤ 10 ^ (B + b + qe) := by rw [← Int.pow_add]; exact ten_mono h
  have p3 : (10 : Int) ^ (B + b + qe) = 10 ^ B * (10 ^ b * 10 ^ qe) := by
    rw [Int.pow_add (10 : Int) (B + b) qe, Int.pow_add (10 : Int) B b, Int.mul_assoc]
  have p4 : (10 : Int) ^ B * (10 ^ b * 10 ^ qe) ≤ 10 ^ B * (k * 10 ^ qe) := by
    apply Int.mul_le_mul_of_nonneg_left _ (Int.le_of_lt (ten_pos B))
    exact Int.mul_le_mul_of_nonneg_right hk (Int.le_of_lt (ten_pos qe))
  omega

theorem round_facts (X Y : Int) (hY : 0 < Y) (hX : 0 ≤ X) (lo : 10 ^ 33 * Y ≤ X) (hi : X < 10 ^ 34 * Y) :
    10 ^ 33 ≤ (2 * X + Y).tdiv (2 * Y) ∧ (2 * X + Y).tdiv (2 * Y) ≤ 10 ^ 34 ∧
      -Y ≤ 2 * X - 2 * Y * (2 * X + Y).tdiv (2 * Y) ∧ 2 * X - 2 * Y * (2 * X + Y).tdiv (2 * Y) < Y := by
  generalize hC : (2 * X + Y).tdiv (2 * Y) = C
  have r := Int.tmod_def (2 * X + Y) (2 * Y)
  have r0 := Int.tmod_nonneg (2 * Y) (show 0 ≤ 2 * X + Y by omega)
  have r1 := Int.tmod_lt_of_pos (2 * X + Y) (show 0 < 2 * Y by omega)
  rw [hC] at r
  refine ⟨?_, ?_, by omega, by omega⟩
  · have : 2 * Y * (10 ^ 33 - 1) < 2 * Y * C := by rw [Int.mul_sub]; omega
    have := Int.lt_of_mul_lt_mul_left this (by omega)
    omega
  · have : 2 * Y * C < 2 * Y * (10 ^ 34 + 1) := by rw [Int.mul_add]; omega
    have := Int.lt_of_mul_lt_mul_left this (by omega)
    omega

theorem quotient_ge (X Y q : Int) (hY : 0 < Y) (hX : 0 ≤ X) (hq : X.tdiv Y = q) :
    (10 ^ 34 ≤ q ↔ 10 ^ 34 * Y ≤ X) := by
  have r := Int.tmod_def X Y
  have r0 := Int.tmod_nonneg Y hX
  have r1 := Int.tmod_lt_of_pos X hY
  rw [hq] at r
  constructor
  · intro h
    have := Int.mul_le_mul_of_nonneg_left h (Int.le_of_lt hY)
    rw [Int.mul_comm] at this; omega
  · intro h
    apply Classical.byContradiction
    intro nh
    have : Y * (q + 1) ≤ Y * 10 ^ 34 := Int.mul_le_mul_of_nonneg_left (by omega) (Int.le_of_lt hY)
    rw [Int.mul_add, Int.mul_comm Y (10 ^ 34)] at this; omega

theorem leading_model (m k E0 : Int) (a b : Nat) (ma : 10 ^ a ≤ m) (mb : m < 10 ^ (a + 1))
    (ka : 10 ^ b ≤ k) (kb : k < 10 ^ (b + 1)) (hE : E0 = (a : Int) - b - 34) :
    ∃ E1 : Int, Elixir.Localize.Unit.Conversion.Exact.«leading_exponent/3» (.integer m) (.integer k) (.integer E0) =
      .ok (.integer E1) ∧ 10 ^ 33 * (k * 10 ^ E1.toNat) ≤ m * 10 ^ (-E1).toNat ∧
      m * 10 ^ (-E1).toNat < 10 ^ 34 * (k * 10 ^ E1.toNat) := by
  have hk : 0 < k := Int.lt_of_lt_of_le (ten_pos b) ka
  have hm : 0 < m := Int.lt_of_lt_of_le (ten_pos a) ma
  have L0 := lower_bound m k a b (-E0).toNat E0.toNat 33 ma kb (by omega)
  have U0 := upper_bound m k a b (-E0).toNat E0.toNat 35 mb ka (by omega)
  have Y0 : 0 < k * 10 ^ E0.toNat := Int.mul_pos hk (ten_pos _)
  have X0 : 0 ≤ m * 10 ^ (-E0).toNat := Int.le_of_lt (Int.mul_pos hm (ten_pos _))
  have ge := quotient_ge _ _ _ Y0 X0 rfl
  rw [Elixir.Localize.Unit.Conversion.Exact.«leading_exponent/3»]
  simp only [scaled_eval, bind, Except.bind, Erlang.erlang.«div/2_integers» _ _ (show k * 10 ^ E0.toNat ≠ 0 by omega)]
  have lit : (10 : Int) ^ 34 = 10000000000000000000000000000000000 := by rfl
  by_cases big : 10 ^ 34 ≤ (m * 10 ^ (-E0).toNat).tdiv (k * 10 ^ E0.toNat)
  · have hb := ge.mp big
    have big' := big
    rw [lit] at big'
    refine ⟨E0 + 1, ?_, ?_⟩
    · simp [Erlang.erlang.«>=/2», isGE_decide, big']
    · by_cases s : 0 ≤ E0
      · have e1 : (E0 + 1).toNat = E0.toNat + 1 := by omega
        have e2 : (-(E0 + 1)).toNat = (-E0).toNat := by omega
        rw [e1, e2]
        have r1 : (10 : Int) ^ 33 * (k * 10 ^ (E0.toNat + 1)) = 10 ^ 34 * (k * 10 ^ E0.toNat) := by
          rw [Int.pow_succ (10 : Int) E0.toNat]; grind
        have r2 : (10 : Int) ^ 34 * (k * 10 ^ (E0.toNat + 1)) = 10 ^ 35 * (k * 10 ^ E0.toNat) := by
          rw [Int.pow_succ (10 : Int) E0.toNat]; grind
        rw [r1, r2]; exact ⟨hb, U0⟩
      · have e1 : (E0 + 1).toNat = E0.toNat := by omega
        have e2 : (-E0).toNat = (-(E0 + 1)).toNat + 1 := by omega
        rw [e1]
        have r1 : m * 10 ^ (-E0).toNat = 10 * (m * 10 ^ (-(E0 + 1)).toNat) := by
          rw [e2, Int.pow_succ (10 : Int) (-(E0 + 1)).toNat]; grind
        rw [r1] at hb U0
        have r3 : (10 : Int) ^ 34 * (k * 10 ^ E0.toNat) = 10 * (10 ^ 33 * (k * 10 ^ E0.toNat)) := by grind
        have r4 : (10 : Int) ^ 35 * (k * 10 ^ E0.toNat) = 10 * (10 ^ 34 * (k * 10 ^ E0.toNat)) := by grind
        rw [r3] at hb; rw [r4] at U0
        omega
  · have hs := mt ge.mpr big
    have big' := big
    rw [lit] at big'
    refine ⟨E0, ?_, by omega, by omega⟩
    simp [Erlang.erlang.«>=/2», isGE_decide, big']

abbrev nearP (v E n d : Int) : Prop :=
  if 0 ≤ E then ((2 * (n - v * 10 ^ E.toNat * d)).natAbs : Int) ≤ d * 10 ^ E.toNat
  else ((2 * (n * 10 ^ (-E).toNat - v * d)).natAbs : Int) ≤ d

theorem near_core (j k C E : Int)
    (lo : -(k * 10 ^ E.toNat) ≤ 2 * ((j.natAbs : Int) * 10 ^ (-E).toNat) - 2 * (k * 10 ^ E.toNat) * C)
    (hi : 2 * ((j.natAbs : Int) * 10 ^ (-E).toNat) - 2 * (k * 10 ^ E.toNat) * C < k * 10 ^ E.toNat) :
    nearP ((if j < 0 then -1 else 1) * C) E j k := by
  unfold nearP
  have hj : j = (if j < 0 then -1 else 1) * (j.natAbs : Int) := by split <;> omega
  generalize hs : (if j < 0 then (-1 : Int) else 1) = sg at hj
  have sg1 : sg = 1 ∨ sg = -1 := by rw [← hs]; split <;> simp
  generalize (j.natAbs : Int) = m at *
  subst hj
  by_cases e : 0 ≤ E
  · have e0 : (-E).toNat = 0 := by omega
    rw [e0, Int.pow_zero, Int.mul_one] at lo hi
    simp only [e, ite_true]
    generalize (10 : Int) ^ E.toNat = Q at *
    have eq : 2 * (sg * m - sg * C * Q * k) = sg * (2 * m - 2 * (k * Q) * C) := by grind
    rw [eq, Int.natAbs_mul]
    rcases sg1 with rfl | rfl <;> simp only [Int.natAbs_one, Int.natAbs_neg, Nat.one_mul] <;> omega
  · have e0 : E.toNat = 0 := by omega
    rw [e0, Int.pow_zero, Int.mul_one] at lo hi
    simp only [e, ite_false]
    generalize (10 : Int) ^ (-E).toNat = P at *
    have eq : 2 * (sg * m * P - sg * C * k) = sg * (2 * (m * P) - 2 * k * C) := by grind
    rw [eq, Int.natAbs_mul]
    rcases sg1 with rfl | rfl <;> simp only [Int.natAbs_one, Int.natAbs_neg, Nat.one_mul] <;> omega

theorem near_shift (sg E j k : Int) (hk : 0 < k) (h : nearP (sg * 10 ^ 34) E j k) :
    nearP (sg * 10 ^ 33) (E + 1) j k := by
  unfold nearP at *
  by_cases e : 0 ≤ E
  · simp only [e, ite_true] at h
    have e1 : 0 ≤ E + 1 := by omega
    have e2 : (E + 1).toNat = E.toNat + 1 := by omega
    simp only [e1, ite_true, e2]
    rw [Int.pow_succ (10 : Int) E.toNat]
    generalize (10 : Int) ^ E.toNat = Q at *
    have eq : 2 * (j - sg * 10 ^ 33 * (Q * 10) * k) = 2 * (j - sg * 10 ^ 34 * Q * k) := by grind
    rw [eq]
    have : k * Q ≤ k * (Q * 10) := by
      have : 0 ≤ k * Q := Int.le_trans (Int.natCast_nonneg _) h
      grind
    omega
  · simp only [e, ite_false] at h
    by_cases m1 : E = -1
    · subst m1
      simp only [show (0 : Int) ≤ -1 + 1 by decide, ite_true, show (-1 + 1 : Int).toNat = 0 by decide,
        show (-(-1 : Int)).toNat = 1 by decide, Int.pow_zero, Int.pow_one, Int.mul_one] at h ⊢
      have eq : 2 * (j * 10 - sg * 10 ^ 34 * k) = 10 * (2 * (j - sg * 10 ^ 33 * k)) := by grind
      rw [eq, Int.natAbs_mul] at h
      simp only [Int.natCast_mul, show (Int.natAbs 10 : Int) = 10 by rfl] at h
      omega
    · have e1 : ¬ 0 ≤ E + 1 := by omega
      have e2 : (-E).toNat = (-(E + 1)).toNat + 1 := by omega
      simp only [e1, ite_false]
      rw [e2, Int.pow_succ (10 : Int) (-(E + 1)).toNat] at h
      generalize (10 : Int) ^ (-(E + 1)).toNat = P at *
      have eq : 2 * (j * (P * 10) - sg * 10 ^ 34 * k) = 10 * (2 * (j * P - sg * 10 ^ 33 * k)) := by grind
      rw [eq, Int.natAbs_mul] at h
      simp only [Int.natCast_mul, show (Int.natAbs 10 : Int) = 10 by rfl] at h
      omega

theorem nearest_model (j k : Int) (hj : j ≠ 0) (hk : 0 < k) :
    ∃ C E : Int, Elixir.Localize.Unit.Conversion.Exact.«nearest_decimal/2» (.integer j) (.integer k) =
      .ok (decimalMap (if j < 0 then -1 else 1) C E) ∧ 10 ^ 33 ≤ C ∧ C < 10 ^ 34 ∧
      nearP ((if j < 0 then -1 else 1) * C) E j k := by
  have hm : 0 < (j.natAbs : Int) := by omega
  obtain ⟨a, da, ma, mb⟩ := digits_model _ (j.natAbs : Int) 1 rfl hm
  obtain ⟨b, db, ka, kb⟩ := digits_model _ k 1 rfl hk
  obtain ⟨E1, hl, lo, hi⟩ := leading_model (j.natAbs : Int) k (1 + a - (1 + b) - 34) a b ma mb ka kb (by omega)
  have Y : 0 < k * 10 ^ E1.toNat := Int.mul_pos hk (ten_pos _)
  have X : 0 ≤ (j.natAbs : Int) * 10 ^ (-E1).toNat := Int.le_of_lt (Int.mul_pos hm (ten_pos _))
  obtain ⟨c1, c2, n1, n2⟩ := round_facts _ _ Y X lo hi
  generalize hC : (2 * ((j.natAbs : Int) * 10 ^ (-E1).toNat) + k * 10 ^ E1.toNat).tdiv
    (2 * (k * 10 ^ E1.toNat)) = C at c1 c2 n1 n2
  have near := near_core j k C E1 n1 (by omega)
  have lit : (10 : Int) ^ 34 = 10000000000000000000000000000000000 := by rfl
  rw [Elixir.Localize.Unit.Conversion.Exact.«nearest_decimal/2»]
  simp only [bind, Except.bind, Erlang.erlang.«abs/1», da, db, hl, scaled_eval, Erlang.erlang.«-/2»,
    Erlang.erlang.«*/2», Erlang.erlang.«+/2», Erlang.erlang.«div/2_integers» _ _ (show 2 * (k * 10 ^ E1.toNat) ≠ 0 by omega),
    hC, sign_eval]
  by_cases top : C = 10 ^ 34
  · subst top
    refine ⟨10 ^ 33, E1 + 1, ?_, by decide, by decide, near_shift _ _ _ _ hk near⟩
    simp [Erlang.erlang.«==/2», lit, Erlang.erlang.«div/2», Erlang.erlang.«+/2»]
    exact decimal_new_eval _ _ _ (sign_unit j) (by decide)
  · refine ⟨C, E1, ?_, c1, by omega, near⟩
    have top' : ¬ C = 10000000000000000000000000000000000 := by rw [← lit]; exact top
    simp [Erlang.erlang.«==/2», top', decimal_new_eval _ _ _ (sign_unit j) (show (0 : Int) ≤ C by omega)]

abbrev exactP (v E n d : Int) : Prop :=
  if 0 ≤ E then v * 10 ^ E.toNat * d = n else v * d = n * 10 ^ (-E).toNat

theorem pow_ten_int (E : Int) (h : 0 ≤ E) :
    Elixir.Integer.«pow/2» (.integer 10) (.integer E) = .ok (.integer (10 ^ E.toNat)) := by
  have := pow_any 10 E.toNat
  rwa [show ((E.toNat : Nat) : Int) = E by omega] at this

theorem exact_eval (v E n d : Int) :
    «decimal_exact?/4» (.integer v) (.integer E) (.integer n) (.integer d) =
      .ok (if exactP v E n d then .atom "true" else .atom "false") := by
  unfold exactP
  rw [«decimal_exact?/4»]
  by_cases e : 0 ≤ E
  · simp [Lynx.Except.guard, isGE_decide, e, pow_ten_int E e, Lynx.Term.true, Lynx.Term.false]
  · simp [Lynx.Except.guard, isGE_decide, e, pow_ten_int (-E) (by omega), Lynx.Term.true, Lynx.Term.false]

theorem nearest_eval (v E n d : Int) :
    «nearest?/4» (.integer v) (.integer E) (.integer n) (.integer d) =
      .ok (if nearP v E n d then .atom "true" else .atom "false") := by
  unfold nearP
  rw [«nearest?/4»]
  by_cases e : 0 ≤ E
  · simp [Lynx.Except.guard, isGE_decide, e, pow_ten_int E e, Lynx.Term.true, Lynx.Term.false,
      Erlang.erlang.«abs/1»]
  · simp [Lynx.Except.guard, isGE_decide, e, pow_ten_int (-E) (by omega), Lynx.Term.true, Lynx.Term.false,
      Erlang.erlang.«abs/1»]

theorem finite_check_eval (n d : Int) (hd : 0 < d) :
    «finite?/2» (.integer n) (.integer d) =
      .ok (if d ∣ n * 10 ^ d.toNat then .atom "true" else .atom "false") := by
  rw [«finite?/2»]
  simp [pow_ten_int d (by omega), show d ≠ 0 by omega, Lynx.Term.true, Lynx.Term.false,
    Int.dvd_iff_tmod_eq_zero]

theorem rounded_holds (s c e n d : Int) (hs : s = 1 ∨ s = -1) (hc : 0 ≤ c) (hd : 0 < d)
    (h : exactP (s * c) e n d ∨
      (¬ d ∣ n * 10 ^ d.toNat ∧ 10 ^ 33 ≤ c ∧ c < 10 ^ 34 ∧ nearP (s * c) e n d)) :
    «rounded?/3» (decimalMap s c e) (.integer n) (.integer d) = .ok (.atom "true") := by
  have p33 := pow_any 10 33
  have p34 := pow_any 10 34
  simp at p33 p34
  rw [«rounded?/3»]
  simp only [decimalMap, Lynx.Term.getMapKeys]
  have s1 : s = 1 ∨ ¬ s = 1 ∧ s = -1 := by omega
  rcases h with ex | ⟨nf, lo, hi, nr⟩
  · rcases s1 with rfl | ⟨-, rfl⟩
    · rw [Int.one_mul] at ex
      simp [Lynx.Except.guard, Lynx.Except.andAlso, Lynx.Except.orElse, Erlang.erlang.«is_integer/1»,
        isGE_decide, hc, exact_eval, ex, Lynx.Term.true, Lynx.Term.false]
    · rw [Int.neg_one_mul] at ex
      simp [Lynx.Except.guard, Lynx.Except.andAlso, Lynx.Except.orElse, Erlang.erlang.«is_integer/1»,
        isGE_decide, hc, exact_eval, ex, Lynx.Term.true, Lynx.Term.false]
  · have l33 : (10 : Int) ^ 33 = 1000000000000000000000000000000000 := by rfl
    have l34 : (10 : Int) ^ 34 = 10000000000000000000000000000000000 := by rfl
    rw [l33] at lo; rw [l34] at hi
    rcases s1 with rfl | ⟨-, rfl⟩
    · rw [Int.one_mul] at nr
      simp [Lynx.Except.guard, Lynx.Except.andAlso, Lynx.Except.orElse, Erlang.erlang.«is_integer/1»,
        isGE_decide, hc, exact_eval, Lynx.Term.true, Lynx.Term.false, finite_check_eval n d hd, nf, p33, p34,
        nearest_eval, nr, lo, hi]
      split <;> simp_all <;> split at * <;> simp_all
    · rw [Int.neg_one_mul] at nr
      simp [Lynx.Except.guard, Lynx.Except.andAlso, Lynx.Except.orElse, Erlang.erlang.«is_integer/1»,
        isGE_decide, hc, exact_eval, Lynx.Term.true, Lynx.Term.false, finite_check_eval n d hd, nf, p33, p34,
        nearest_eval, nr, lo, hi]
      split <;> simp_all <;> split at * <;> simp_all

theorem near_scale (v E j k g : Int) (hg : 0 < g) (h : nearP v E j k) : nearP v E (g * j) (g * k) := by
  unfold nearP at *
  by_cases e : 0 ≤ E
  · simp only [e, ite_true] at h ⊢
    generalize (10 : Int) ^ E.toNat = Q at *
    have eq : 2 * (g * j - v * Q * (g * k)) = g * (2 * (j - v * Q * k)) := by grind
    rw [eq, Int.natAbs_mul, Int.natCast_mul, Int.natAbs_of_nonneg (Int.le_of_lt hg)]
    have := Int.mul_le_mul_of_nonneg_left h (Int.le_of_lt hg)
    grind
  · simp only [e, ite_false] at h ⊢
    generalize (10 : Int) ^ (-E).toNat = P at *
    have eq : 2 * (g * j * P - v * (g * k)) = g * (2 * (j * P - v * k)) := by grind
    rw [eq, Int.natAbs_mul, Int.natCast_mul, Int.natAbs_of_nonneg (Int.le_of_lt hg)]
    exact Int.mul_le_mul_of_nonneg_left h (Int.le_of_lt hg)

theorem finite_exact (g j t f odd : Int) (tn fn : Nat)
    (ho : odd = 1 * 5 ^ fn) :
    exactP ((if j < 0 then -1 else 1) * (j.natAbs * 2 ^ (max tn fn - tn) * 5 ^ (max tn fn - fn)))
      (-(max tn fn : Nat)) (g * j) (g * (odd * 2 ^ tn)) := by
  have sj : (if j < 0 then -1 else 1) * (j.natAbs : Int) = j := by split <;> omega
  have p2 : (2 : Int) ^ (max tn fn - tn) * 2 ^ tn = 2 ^ (max tn fn) := by
    rw [← Int.pow_add]; congr 1; omega
  have p5 : (5 : Int) ^ (max tn fn - fn) * 5 ^ fn = 5 ^ (max tn fn) := by
    rw [← Int.pow_add]; congr 1; omega
  have p10 : (2 : Int) ^ (max tn fn) * 5 ^ (max tn fn) = 10 ^ (max tn fn) := by
    rw [← Int.mul_pow]; rfl
  subst ho
  unfold exactP
  generalize max tn fn = p at *
  have key : (if j < 0 then -1 else 1) * (j.natAbs * 2 ^ (p - tn) * 5 ^ (p - fn)) * (g * (1 * 5 ^ fn * 2 ^ tn)) =
      g * j * 10 ^ p := by
    rw [← p10, ← p2, ← p5, ← sj]; grind
  by_cases p0 : p = 0
  · subst p0; simp only [show (0 : Int) ≤ -((0 : Nat) : Int) by simp, ite_true]
    simp at key ⊢; grind
  · have : ¬ (0 : Int) ≤ -(p : Int) := by omega
    simp only [this, ite_false, show (-(-(p : Int))).toNat = p by omega]
    exact key

end Elixir.Localize.Unit.ExactLawsTest
