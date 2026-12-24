module

public import Elixir.Localize.DurationLawsTest

@[expose] public section

/-!
Lemmas for the group "seconds" of `Localize.DurationLawsTest`.
`split_microseconds/1` divides with Erlang's truncating `div` and `rem`,
which `tdiv_parts` describes: the parts add up and take the sign of the
total. `decimal_microseconds/1` scales an exact value or divides
`2 * coef + scale` by `2 * scale`, the nearest whole number with a tie
away from zero, which `nearest_holds` reads off the quotient and remainder.
-/

set_option linter.unusedSimpArgs false

open Lynx

namespace Elixir.Localize.DurationLawsTest

theorem tdiv_parts (n d : Int) (hd : 0 < d) :
    n = d * n.tdiv d + n.tmod d ∧ (0 ≤ n → 0 ≤ n.tdiv d ∧ 0 ≤ n.tmod d ∧ n.tmod d < d) ∧
      (n ≤ 0 → n.tdiv d ≤ 0 ∧ n.tmod d ≤ 0 ∧ -d < n.tmod d) := by
  refine ⟨(Int.mul_tdiv_add_tmod n d).symm, ?_, ?_⟩
  · intro h
    rw [Int.tdiv_eq_ediv_of_nonneg h, Int.tmod_eq_emod_of_nonneg h]
    exact ⟨Int.ediv_nonneg h (by omega), Int.emod_nonneg _ (by omega), Int.emod_lt_of_pos _ hd⟩
  · intro h
    obtain ⟨m, rfl⟩ : ∃ m, n = -m := ⟨-n, by omega⟩
    have hm : 0 ≤ m := by omega
    rw [Int.neg_tdiv, Int.neg_tmod, Int.tdiv_eq_ediv_of_nonneg hm, Int.tmod_eq_emod_of_nonneg hm]
    have := Int.emod_lt_of_pos m hd
    have := Int.emod_nonneg m (show d ≠ 0 by omega)
    have := Int.ediv_nonneg hm (show 0 ≤ d by omega)
    omega

theorem cmp_ge (a b : Int) (h : b ≤ a) : (compare a b).isGE = true := by
  rcases Int.lt_or_eq_of_le h with lt | eq
  · rw [Int.compare_eq_gt.mpr lt]; rfl
  · rw [Int.compare_eq_eq.mpr eq.symm]; rfl

theorem cmp_le (a b : Int) (h : a ≤ b) : (compare a b).isLE = true := by
  rcases Int.lt_or_eq_of_le h with lt | eq
  · rw [Int.compare_eq_lt.mpr lt]; rfl
  · rw [Int.compare_eq_eq.mpr eq]; rfl

theorem cmp_not_ge (a b : Int) (h : a < b) : (compare a b).isGE = false := by
  rw [Int.compare_eq_lt.mpr h]; rfl

theorem cmp_lt (a b : Int) (h : a < b) : compare a b = .lt := Int.compare_eq_lt.mpr h

theorem cmp_gt (a b : Int) (h : b < a) : compare a b = .gt := Int.compare_eq_gt.mpr h

theorem split_holds (n : Int) : «microseconds_split:ensures/1» (.integer n) = .ok Lynx.Term.true := by
  simp only [«microseconds_split:ensures/1», «split?/2», «bounded?/3», «signed?/2», Elixir.Localize.Duration.«split_microseconds/1», Elixir.Localize.Duration.«div_mod/2», Erlang.erlang.«div/2», Erlang.erlang.«rem/2»]
  simp [Erlang.erlang.«*/2», Erlang.erlang.«+/2»]
  obtain ⟨e1, p1, n1⟩ := tdiv_parts n 1000000 (by decide)
  generalize n.tdiv 1000000 = s at *
  generalize n.tmod 1000000 = u at *
  obtain ⟨e2, p2, n2⟩ := tdiv_parts s 60 (by decide)
  generalize s.tdiv 60 = mi at *
  generalize s.tmod 60 = sec at *
  obtain ⟨e3, p3, n3⟩ := tdiv_parts mi 60 (by decide)
  generalize mi.tdiv 60 = h at *
  generalize mi.tmod 60 = m at *
  have sum : h * 3600000000 + m * 60000000 + sec * 1000000 + u = n := by omega
  by_cases pos : 0 ≤ n
  · obtain ⟨a1, a2, a3⟩ := p1 pos
    obtain ⟨b1, b2, b3⟩ := p2 (by omega)
    obtain ⟨c1, c2, c3⟩ := p3 (by omega)
    have d1 : -60 < m := by omega
    have d2 : -60 < sec := by omega
    have d3 : -1000000 < u := by omega
    simp [Erlang.erlang.«==/2», Erlang.erlang.«</2», Erlang.erlang.«>/2», Erlang.erlang.«>=/2», Erlang.erlang.«=</2», Lynx.Except.andAlso, sum, Term.true, pos, a1, a2, a3, b1, b2, b3, c1, c2, c3, d1, d2, d3]
  · obtain ⟨a1, a2, a3⟩ := n1 (by omega)
    obtain ⟨b1, b2, b3⟩ := n2 (by omega)
    obtain ⟨c1, c2, c3⟩ := n3 (by omega)
    have d1 : m < 60 := by omega
    have d2 : sec < 60 := by omega
    have d3 : u < 1000000 := by omega
    have hh : h ≤ 0 := by omega
    simp [Erlang.erlang.«==/2», Erlang.erlang.«</2», Erlang.erlang.«>/2», Erlang.erlang.«>=/2», Erlang.erlang.«=</2», Lynx.Except.andAlso, sum, Term.true, pos, a2, a3, b2, b3, c2, c3, d1, d2, d3, hh]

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

theorem micro_ge (s c e : Int) (he : -6 ≤ e) :
    Elixir.Localize.Duration.«decimal_microseconds/1» (dec s c e) =
      .ok (.integer (s * c * 10 ^ (e + 6).toNat)) := by
  have hge : (compare e (-6)).isGE = true := by
    rcases Int.lt_or_eq_of_le he with lt | eq
    · rw [Int.compare_eq_gt.mpr lt]; rfl
    · rw [Int.compare_eq_eq.mpr eq.symm]; rfl
  have hp := integer_pow_any 10 (e + 6).toNat
  rw [show ((e + 6).toNat : Int) = e + 6 by omega] at hp
  simp [Elixir.Localize.Duration.«decimal_microseconds/1», dec, Term.getMapKeys, Lynx.Except.guard,
    Erlang.erlang.«>=/2», hge, Erlang.erlang.«*/2», Erlang.erlang.«+/2», hp]

theorem micro_lt (s c e : Int) (he : e < -6) :
    Elixir.Localize.Duration.«decimal_microseconds/1» (dec s c e) =
      .ok (.integer (s * (2 * c + 10 ^ (-6 - e).toNat).tdiv (2 * 10 ^ (-6 - e).toNat))) := by
  have hge : (compare e (-6)).isGE = false := by rw [Int.compare_eq_lt.mpr he]; rfl
  have hp := integer_pow_any 10 (-6 - e).toNat
  rw [show ((-6 - e).toNat : Int) = -6 - e by omega] at hp
  have hnz : ¬ (2 * (10 : Int) ^ (-6 - e).toNat = 0) := by
    have : (0 : Int) < 10 ^ (-6 - e).toNat := Int.pow_pos (by decide)
    omega
  simp [Elixir.Localize.Duration.«decimal_microseconds/1», dec, Term.getMapKeys,
    Erlang.erlang.«>=/2», hge, Erlang.erlang.«*/2», Erlang.erlang.«-/2», Erlang.erlang.«div/2», hp, hnz]

theorem nearest_holds (s c e : Int) (hs : s = 1 ∨ s = -1) (hc : 0 ≤ c) :
    «decimal_microseconds_nearest:ensures/3» (.integer s) (.integer c) (.integer e) = .ok Term.true := by
  simp only [«decimal_microseconds_nearest:ensures/3», new3_eval s c e hs hc, bind, Except.bind]
  by_cases he : -6 ≤ e
  · have ht := ten_to_power (e + 6).toNat
    rw [show ((e + 6).toNat : Int) = e + 6 by omega] at ht
    have hge : (compare e (-6)).isGE = true := by
      rcases Int.lt_or_eq_of_le he with lt | eq
      · rw [Int.compare_eq_gt.mpr lt]; rfl
      · rw [Int.compare_eq_eq.mpr eq.symm]; rfl
    simp [micro_ge s c e he, «nearest?/4», Lynx.Except.guard, Erlang.erlang.«>=/2», hge, Erlang.erlang.«*/2»,
      Erlang.erlang.«+/2», ht, Erlang.erlang.«==/2», Term.true]
  · have he' : e < -6 := by omega
    have ht := ten_to_power (-6 - e).toNat
    rw [show ((-6 - e).toNat : Int) = -6 - e by omega] at ht
    have hge : (compare e (-6)).isGE = false := by rw [Int.compare_eq_lt.mpr he']; rfl
    simp [micro_lt s c e he', «nearest?/4», Lynx.Except.guard, Erlang.erlang.«>=/2», hge, Erlang.erlang.«*/2»,
      Erlang.erlang.«+/2», Erlang.erlang.«-/2», ht, Lynx.Except.andAlso, Erlang.erlang.«=</2», Erlang.erlang.«</2», Term.true]
    generalize hD : (10 : Int) ^ (-6 - e).toNat = D
    have hDpos : 0 < D := by rw [← hD]; exact Int.pow_pos (by decide)
    have ss : s * s = 1 := by rcases hs with rfl | rfl <;> decide
    rw [← Int.mul_assoc, ss, Int.one_mul]
    have hn : 0 ≤ 2 * c + D := by omega
    rw [Int.tdiv_eq_ediv_of_nonneg hn]
    have r1 := Int.emod_nonneg (2 * c + D) (show 2 * D ≠ 0 by omega)
    have r2 := Int.emod_lt_of_pos (2 * c + D) (show 0 < 2 * D by omega)
    have r3 := Int.mul_ediv_add_emod (2 * c + D) (2 * D)
    have q0 := Int.ediv_nonneg hn (show 0 ≤ 2 * D by omega)
    generalize (2 * c + D) / (2 * D) = q at *
    generalize (2 * c + D) % (2 * D) = r at *
    have e1 : (2 * q - 1) * D = 2 * (D * q) - D := by
      rw [Int.sub_mul, Int.mul_comm (2 * q) D, Int.mul_left_comm, Int.one_mul]
    have e2 : (2 * q + 1) * D = 2 * (D * q) + D := by
      rw [Int.add_mul, Int.mul_comm (2 * q) D, Int.mul_left_comm, Int.one_mul]
    rw [Int.mul_assoc] at r3
    have g1 : (compare q 0).isGE = true := by
      rcases Int.lt_or_eq_of_le q0 with lt | eq
      · rw [Int.compare_eq_gt.mpr lt]; rfl
      · rw [Int.compare_eq_eq.mpr eq.symm]; rfl
    have g2 : (compare ((2 * q - 1) * D) (2 * c)).isLE = true := by
      rw [e1]
      rcases Int.lt_or_eq_of_le (show 2 * (D * q) - D ≤ 2 * c by omega) with lt | eq
      · rw [Int.compare_eq_lt.mpr lt]; rfl
      · rw [Int.compare_eq_eq.mpr eq]; rfl
    have g3 : compare (2 * c) ((2 * q + 1) * D) = .lt := by
      rw [e2]; exact Int.compare_eq_lt.mpr (by omega)
    simp [g1, g2, g3]

end Elixir.Localize.DurationLawsTest
