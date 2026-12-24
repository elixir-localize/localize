module

public import Elixir.Localize.DateTime.RelativeLawsTest

@[expose] public section

/-!
Lemmas for the group "seconds" of `Localize.DateTime.RelativeLawsTest`.
`seconds_count/1` takes the whole half seconds `H` of the magnitude, and
`fixed_count/2` walks the five units, `fixed_eval` reading the unit it stops
at as `pick H`. `threshold` shows a unit is reached by half seconds exactly
when the magnitude reaches it, and `round_core` that `(H + L) / 2L` is the
count nearest the magnitude in units of `L`, a half rounded up, whatever
fraction of a half second `H` leaves out.
-/

set_option linter.unusedSimpArgs false

open Lynx
open Elixir.Localize.DateTime.Relative

namespace Elixir.Localize.DateTime.RelativeLawsTest

/-- The map `Decimal.new/3` builds. -/
def dec (s c e : Int) : Term :=
  .map [(.atom "__struct__", .atom "Elixir.Decimal"), (.atom "sign", .integer s), (.atom "coef", .integer c),
    (.atom "exp", .integer e)]

theorem new3_eval (s c e : Int) (hs : s = 1 ∨ s = -1) (hc : 0 ≤ c) :
    Elixir.Decimal.«new/3» (.integer s) (.integer c) (.integer e) = .ok (dec s c e) := by
  have hge : (compare c 0).isGE = true := by
    by_cases lt : 0 < c
    · rw [Int.compare_eq_gt.mpr lt]; rfl
    · rw [Int.compare_eq_eq.mpr (by omega)]; rfl
  rcases hs with rfl | rfl <;>
    simp [Elixir.Decimal.«new/3», dec, Lynx.Except.andAlso, Lynx.Except.orElse,
      Erlang.erlang.«is_integer/1», Erlang.erlang.«>=/2», Erlang.erlang.«=:=/2», hge, Term.isMember]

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

/-- `Integer.pow/2` raises any integer to a non-negative power. -/
theorem integer_pow_any (b : Int) (k : Nat) :
    Elixir.Integer.«pow/2» (.integer b) (.integer k) = .ok (.integer (b ^ k)) := by
  have hpow := integer_pow_eval k b 1
  by_cases nz : k = 0
  · subst nz
    simp at hpow
    simp [Elixir.Integer.«pow/2», Elixir.Kernel.«**/2», Lynx.Except.andAlso, Erlang.erlang.«is_integer/1»,
      Erlang.erlang.«>=/2», Erlang.erlang.«</2», hpow]
  · simp only [nz, ↓reduceIte, Int.one_mul] at hpow
    have hge : compare (k : Int) 0 = .gt := Int.compare_eq_gt.mpr (by omega)
    simp [Elixir.Integer.«pow/2», Elixir.Kernel.«**/2», Lynx.Except.andAlso, Erlang.erlang.«is_integer/1»,
      Erlang.erlang.«>=/2», Erlang.erlang.«</2», hge, hpow]

/-- The law's `ten_to/1` is ten to the power. -/
theorem ten_to_power (k : Nat) : «ten_to/1» (.integer k) = .ok (.integer ((10 : Int) ^ k)) := by
  induction k with
  | zero => rw [«ten_to/1».eq_def]; simp [Erlang.erlang.«>/2»]
  | succ k ih =>
    have hgt : compare ((k : Int) + 1) 0 = Ordering.gt := Int.compare_eq_gt.mpr (by omega)
    rw [«ten_to/1».eq_def]
    simp [Erlang.erlang.«>/2», hgt, ih, Int.pow_succ']


def units : Term := Lynx.Term.list
                  [Lynx.Term.tuple #[Lynx.Term.atom "week", Lynx.Term.integer 604800],
                    Lynx.Term.tuple #[Lynx.Term.atom "day", Lynx.Term.integer 86400],
                    Lynx.Term.tuple #[Lynx.Term.atom "hour", Lynx.Term.integer 3600],
                    Lynx.Term.tuple #[Lynx.Term.atom "minute", Lynx.Term.integer 60],
                    Lynx.Term.tuple #[Lynx.Term.atom "second", Lynx.Term.integer 1]]

def pick (H : Int) : Int × String :=
  if 2 * 604800 ≤ H then (604800, "week")
  else if 2 * 86400 ≤ H then (86400, "day")
  else if 2 * 3600 ≤ H then (3600, "hour")
  else if 2 * 60 ≤ H then (60, "minute")
  else (1, "second")

theorem step_take (H L : Int) (u : String) (rest : Term) (hL : 0 < L) (h : 2 * L ≤ H) :
    «fixed_count/2» (.integer H) (.cons (.tuple #[.atom u, .integer L]) rest) =
      .ok (.tuple #[.integer ((H + L).tdiv (2 * L)), .atom u]) := by
  have hge : (compare H (2 * L)).isGE = true := by
    rcases Int.lt_or_eq_of_le h with lt | eq
    · rw [Int.compare_eq_gt.mpr lt]; rfl
    · rw [Int.compare_eq_eq.mpr eq.symm]; rfl
  have nz : ¬ 2 * L = 0 := by omega
  rw [«fixed_count/2».eq_def]
  simp [Lynx.Except.guard, Lynx.Except.tryWith, Lynx.Except.orElse, Erlang.erlang.«*/2», Erlang.erlang.«>=/2»,
    Erlang.erlang.«=:=/2», Erlang.erlang.«+/2», Erlang.erlang.«div/2», hge, nz]

theorem step_skip (H L : Int) (u : String) (a b : Term) (h : H < 2 * L) :
    «fixed_count/2» (.integer H) (.cons (.tuple #[.atom u, .integer L]) (.cons a b)) =
      «fixed_count/2» (.integer H) (.cons a b) := by
  have hge : (compare H (2 * L)).isGE = false := by rw [Int.compare_eq_lt.mpr h]; rfl
  rw [«fixed_count/2».eq_def]
  simp [Lynx.Except.guard, Lynx.Except.tryWith, Lynx.Except.orElse, Erlang.erlang.«*/2», Erlang.erlang.«>=/2»,
    Erlang.erlang.«=:=/2», Erlang.erlang.«==/2», hge]

theorem step_last (H : Int) (u : String) (L : Int) (hL : 0 < L) :
    «fixed_count/2» (.integer H) (.cons (.tuple #[.atom u, .integer L]) .nil) =
      .ok (.tuple #[.integer ((H + L).tdiv (2 * L)), .atom u]) := by
  have nz : ¬ 2 * L = 0 := by omega
  rw [«fixed_count/2».eq_def]
  cases hc : (compare H (2 * L)).isGE <;>
    simp [Lynx.Except.guard, Lynx.Except.tryWith, Lynx.Except.orElse, Erlang.erlang.«*/2», Erlang.erlang.«>=/2»,
      Erlang.erlang.«=:=/2», Erlang.erlang.«==/2», Erlang.erlang.«+/2», Erlang.erlang.«div/2», hc, nz]

theorem fixed_eval (H : Int) :
    «fixed_count/2» (.integer H) units =
      .ok (.tuple #[.integer ((H + (pick H).1).tdiv (2 * (pick H).1)), .atom (pick H).2]) := by
  unfold units pick
  simp only [Term.list]
  by_cases h1 : 1209600 ≤ H
  · rw [step_take _ _ _ _ (by decide) (by omega)]; simp [h1]
  rw [step_skip _ _ _ _ _ (by omega)]
  by_cases h2 : 172800 ≤ H
  · rw [step_take _ _ _ _ (by decide) (by omega)]; simp [h1, h2]
  rw [step_skip _ _ _ _ _ (by omega)]
  by_cases h3 : 7200 ≤ H
  · rw [step_take _ _ _ _ (by decide) (by omega)]; simp [h1, h2, h3]
  rw [step_skip _ _ _ _ _ (by omega)]
  by_cases h4 : 120 ≤ H
  · rw [step_take _ _ _ _ (by decide) (by omega)]; simp [h1, h2, h3, h4]
  rw [step_skip _ _ _ _ _ (by omega)]
  rw [step_last _ _ _ (by decide)]; simp [h1, h2, h3, h4]

theorem cmp_ge (a b : Int) (h : b ≤ a) : (compare a b).isGE = true := by
  rcases Int.lt_or_eq_of_le h with lt | eq
  · rw [Int.compare_eq_gt.mpr lt]; rfl
  · rw [Int.compare_eq_eq.mpr eq.symm]; rfl

theorem cmp_le (a b : Int) (h : a ≤ b) : (compare a b).isLE = true := by
  rcases Int.lt_or_eq_of_le h with lt | eq
  · rw [Int.compare_eq_lt.mpr lt]; rfl
  · rw [Int.compare_eq_eq.mpr eq]; rfl

theorem counted_of (sign count n d L : Int) (u : String)
    (hlen : «unit_length/1» (.atom u) = .ok (.integer L))
    (hlarge : «largest?/3» (.atom u) (.integer n) (.integer d) = .ok Term.true)
    (h0 : 0 ≤ sign * count) (h1 : 2 * L * (sign * count) * d ≤ 2 * n + L * d)
    (h2 : 2 * n + L * d < 2 * L * (sign * count + 1) * d) :
    «counted?/4» (.tuple #[.integer count, .atom u]) (.integer sign) (.integer n) (.integer d) = .ok Term.true := by
  simp [«counted?/4», hlen, hlarge, Erlang.erlang.«*/2», Erlang.erlang.«+/2», Erlang.erlang.«>=/2»,
    Erlang.erlang.«=</2», Erlang.erlang.«</2», Lynx.Except.andAlso, Term.true, cmp_ge _ _ h0, cmp_le _ _ h1,
    Int.compare_eq_lt.mpr h2]

/-- Half a unit or more of the half seconds reaches the unit. -/
theorem threshold (n d H T : Int) (hd : 0 < d) (_hT : 0 < T) (hH1 : H * d ≤ 2 * n) (hH2 : 2 * n < (H + 1) * d) :
    (2 * T ≤ H ↔ T * d ≤ n) := by
  constructor
  · intro h
    have := Int.mul_le_mul_of_nonneg_right h (Int.le_of_lt hd)
    rw [Int.mul_assoc] at this
    omega
  · intro h
    have h' : 2 * T * d < (H + 1) * d := by rw [Int.mul_assoc]; omega
    have := Int.lt_of_mul_lt_mul_right h' (Int.le_of_lt hd)
    omega

/-- The nearest count of `L`, a half up, to `n / d` from the whole half seconds `H`. -/
theorem round_core (n d H L : Int) (hd : 0 < d) (hL : 0 < L) (hH0 : 0 ≤ H)
    (hH1 : H * d ≤ 2 * n) (hH2 : 2 * n < (H + 1) * d) :
    0 ≤ (H + L).tdiv (2 * L) ∧ 2 * L * ((H + L).tdiv (2 * L)) * d ≤ 2 * n + L * d ∧
      2 * n + L * d < 2 * L * ((H + L).tdiv (2 * L) + 1) * d := by
  rw [Int.tdiv_eq_ediv_of_nonneg (by omega)]
  have r1 := Int.emod_nonneg (H + L) (show 2 * L ≠ 0 by omega)
  have r2 := Int.emod_lt_of_pos (H + L) (show 0 < 2 * L by omega)
  have r3 := Int.mul_ediv_add_emod (H + L) (2 * L)
  have q0 := Int.ediv_nonneg (show 0 ≤ H + L by omega) (show 0 ≤ 2 * L by omega)
  generalize (H + L) / (2 * L) = k at *
  generalize (H + L) % (2 * L) = r at *
  have a1 : 2 * L * k ≤ H + L := by omega
  have a2 : H + L + 1 ≤ 2 * L * (k + 1) := by rw [Int.mul_add]; omega
  have b1 := Int.mul_le_mul_of_nonneg_right a1 (Int.le_of_lt hd)
  have b2 := Int.mul_le_mul_of_nonneg_right a2 (Int.le_of_lt hd)
  rw [Int.add_mul] at b1
  rw [Int.add_mul, Int.add_mul, Int.one_mul] at b2
  rw [Int.add_mul, Int.one_mul] at hH2
  exact ⟨q0, by omega, by omega⟩

theorem counted_holds (sign n d H : Int) (hs : sign = 1 ∨ sign = -1) (hd : 0 < d) (hH0 : 0 ≤ H)
    (hH1 : H * d ≤ 2 * n) (hH2 : 2 * n < (H + 1) * d) :
    «counted?/4» (.tuple #[.integer (sign * (H + (pick H).1).tdiv (2 * (pick H).1)), .atom (pick H).2])
      (.integer sign) (.integer n) (.integer d) = .ok Term.true := by
  have ss : ∀ k : Int, sign * (sign * k) = k := by
    intro k; rcases hs with rfl | rfl <;> simp
  have t1 := threshold n d H 604800 hd (by decide) hH1 hH2
  have t2 := threshold n d H 86400 hd (by decide) hH1 hH2
  have t3 := threshold n d H 3600 hd (by decide) hH1 hH2
  have t4 := threshold n d H 60 hd (by decide) hH1 hH2
  unfold pick
  by_cases h1 : 2 * 604800 ≤ H
  · obtain ⟨c0, c1, c2⟩ := round_core n d H 604800 hd (by decide) hH0 hH1 hH2
    simp only [h1, ↓reduceIte]
    apply counted_of _ _ _ _ 604800 _ (by simp [«unit_length/1»])
    · simp [«largest?/3», Erlang.erlang.«*/2», Erlang.erlang.«>=/2», Term.true, cmp_ge _ _ (t1.mp h1)]
    all_goals simp only [ss]; omega
  by_cases h2 : 2 * 86400 ≤ H
  · obtain ⟨c0, c1, c2⟩ := round_core n d H 86400 hd (by decide) hH0 hH1 hH2
    simp only [h1, h2, ↓reduceIte]
    apply counted_of _ _ _ _ 86400 _ (by simp [«unit_length/1»])
    · have : n < 604800 * d := by have := mt t1.mpr h1; omega
      simp [«largest?/3», Erlang.erlang.«*/2», Erlang.erlang.«>=/2», Erlang.erlang.«</2», Lynx.Except.andAlso,
        Term.true, cmp_ge _ _ (t2.mp h2), Int.compare_eq_lt.mpr this]
    all_goals simp only [ss]; omega
  by_cases h3 : 2 * 3600 ≤ H
  · obtain ⟨c0, c1, c2⟩ := round_core n d H 3600 hd (by decide) hH0 hH1 hH2
    simp only [h1, h2, h3, ↓reduceIte]
    apply counted_of _ _ _ _ 3600 _ (by simp [«unit_length/1»])
    · have : n < 86400 * d := by have := mt t2.mpr h2; omega
      simp [«largest?/3», Erlang.erlang.«*/2», Erlang.erlang.«>=/2», Erlang.erlang.«</2», Lynx.Except.andAlso,
        Term.true, cmp_ge _ _ (t3.mp h3), Int.compare_eq_lt.mpr this]
    all_goals simp only [ss]; omega
  by_cases h4 : 2 * 60 ≤ H
  · obtain ⟨c0, c1, c2⟩ := round_core n d H 60 hd (by decide) hH0 hH1 hH2
    simp only [h1, h2, h3, h4, ↓reduceIte]
    apply counted_of _ _ _ _ 60 _ (by simp [«unit_length/1»])
    · have : n < 3600 * d := by have := mt t3.mpr h3; omega
      simp [«largest?/3», Erlang.erlang.«*/2», Erlang.erlang.«>=/2», Erlang.erlang.«</2», Lynx.Except.andAlso,
        Term.true, cmp_ge _ _ (t4.mp h4), Int.compare_eq_lt.mpr this]
    all_goals simp only [ss]; omega
  · obtain ⟨c0, c1, c2⟩ := round_core n d H 1 hd (by decide) hH0 hH1 hH2
    simp only [h1, h2, h3, h4, ↓reduceIte]
    apply counted_of _ _ _ _ 1 _ (by simp [«unit_length/1»])
    · have : n < 60 * d := by have := mt t4.mpr h4; omega
      simp [«largest?/3», Erlang.erlang.«*/2», Erlang.erlang.«</2», Term.true, Int.compare_eq_lt.mpr this]
    all_goals simp only [ss]; omega

theorem decimal_holds (s c e : Int) (hs : s = 1 ∨ s = -1) (hc : 0 ≤ c) :
    «decimal_seconds_counted:ensures/3» (.integer s) (.integer c) (.integer e) = .ok Term.true := by
  have hf := fun H => fixed_eval H
  unfold units at hf
  simp only [Term.list] at hf
  simp only [«decimal_seconds_counted:ensures/3», new3_eval s c e hs hc, bind, Except.bind]
  simp only [«seconds_count/1», dec, Term.getMapKeys]
  simp only [«decimal_count/1», Term.getMapKeys]
  by_cases he : 0 ≤ e
  · have hp := integer_pow_any 10 e.toNat
    have ht := ten_to_power e.toNat
    rw [show (e.toNat : Int) = e by omega] at hp ht
    have hge : (compare e 0).isGE = true := cmp_ge _ _ he
    simp [«half_seconds/2», Lynx.Except.guard, Erlang.erlang.«>=/2», hge, Erlang.erlang.«*/2», hp, hf,
      «numerator/2», «denominator/1», ht]
    have hX : (0 : Int) < 10 ^ e.toNat := Int.pow_pos (by decide)
    have h0 : 0 ≤ 2 * c * 10 ^ e.toNat := Int.mul_nonneg (by omega) (Int.le_of_lt hX)
    exact counted_holds s _ 1 _ hs (by decide) h0 (by rw [Int.mul_one, Int.mul_assoc]; omega)
      (by rw [Int.add_mul, Int.mul_one, Int.one_mul, Int.mul_assoc]; omega)
  · have he' : e < 0 := by omega
    have hp := integer_pow_any 10 (-e).toNat
    have ht := ten_to_power (-e).toNat
    rw [show ((-e).toNat : Int) = -e by omega] at hp ht
    have hge : (compare e 0).isGE = false := by rw [Int.compare_eq_lt.mpr he']; rfl
    have hX : (0 : Int) < 10 ^ (-e).toNat := Int.pow_pos (by decide)
    have nz : ¬ (10 : Int) ^ (-e).toNat = 0 := by omega
    simp [«half_seconds/2», Lynx.Except.guard, Erlang.erlang.«>=/2», hge, Erlang.erlang.«*/2», hp, hf,
      «numerator/2», «denominator/1», ht, Erlang.erlang.«-/1», Erlang.erlang.«div/2», nz, Erlang.erlang.«-/2»]
    have hq : (2 * c).tdiv (10 ^ (-e).toNat) = 2 * c / 10 ^ (-e).toNat := Int.tdiv_eq_ediv_of_nonneg (by omega)
    rw [hq]
    have r1 := Int.emod_nonneg (2 * c) (show (10 : Int) ^ (-e).toNat ≠ 0 by omega)
    have r2 := Int.emod_lt_of_pos (2 * c) hX
    have r3 := Int.mul_ediv_add_emod (2 * c) (10 ^ (-e).toNat)
    have q0 := Int.ediv_nonneg (show 0 ≤ 2 * c by omega) (Int.le_of_lt hX)
    apply counted_holds s c _ _ hs hX q0
    · rw [Int.mul_comm (2 * c / _)]; omega
    · rw [Int.add_mul, Int.one_mul, Int.mul_comm (2 * c / _)]; omega

theorem integer_holds (m : Int) :
    «integer_seconds_counted:ensures/1» (.integer m) = .ok Term.true := by
  have hf := fun H => fixed_eval H
  unfold units at hf
  simp only [Term.list] at hf
  have hc := counted_holds (if m < 0 then -1 else 1) (m.natAbs : Int) 1 (2 * (m.natAbs : Int))
    (by by_cases h : m < 0 <;> simp [h]) (by decide) (by omega) (by omega) (by omega)
  by_cases neg : m < 0
  · simp only [neg, ↓reduceIte] at hc
    simp [«integer_seconds_counted:ensures/1», «seconds_count/1», Erlang.erlang.«abs/1», Erlang.erlang.«*/2», hf,
      Erlang.erlang.«</2», Int.compare_eq_lt.mpr neg, Erlang.erlang.«-/1», «sign_of/1», Lynx.Except.guard]
    simpa using hc
  · simp only [neg, ↓reduceIte, Int.one_mul] at hc
    have hge : compare m 0 ≠ .lt := by rw [Ne, Int.compare_eq_lt]; exact neg
    simp [«integer_seconds_counted:ensures/1», «seconds_count/1», Erlang.erlang.«abs/1», Erlang.erlang.«*/2», hf,
      Erlang.erlang.«</2», hge, «sign_of/1», Lynx.Except.guard]
    simpa using hc

end Elixir.Localize.DateTime.RelativeLawsTest
