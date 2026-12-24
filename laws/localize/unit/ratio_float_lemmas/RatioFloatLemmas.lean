module

public import Elixir.Localize.Unit.ExactLawsTest

@[expose] public section

/-!
Lemmas for the group "ratio to float" of `Localize.Unit.ExactLawsTest`. `round_plain` and `round_halved` show that a quotient from 2^52 to 2^54 rounds, by its remainder and the bit it drops, to the significand nearest the ratio, ties to even, and `places_carry` moves a significand that rounded up to 2^53 to 2^52 of the next place. `bytes_lead` and `byte_bits_model` give `bit_length_model`, the bit length of a positive integer, from which `scaled_up_bounds` and `scaled_down_bounds` put the scaled quotient between 2^52 and 2^54. `round_core` and `fields_core` evaluate the fields before the range check, `places_at_up` and `places_at_down` move the nearness to the exponent the law reads, and `outside_holds` shows that an exponent past the normal range puts the ratio below the smallest normal float or where it rounds to 2^1024. The power and comparison lemmas are copies of those in other postludes, since a postlude of one group cannot import another's.
-/

open Lynx

namespace Elixir.Localize.Unit.ExactLawsTest

/-- `s` is the nearest significand to `X / Y` in units of its last place: within
half of it, even at exactly half, and no more than a quarter below `2^52`. -/

abbrev placesP (s X Y : Int) : Prop :=
  ((2 * (X - s * Y)).natAbs : Int) ≤ Y ∧
    (((2 * (X - s * Y)).natAbs : Int) < Y ∨ s % 2 = 0) ∧
    (s > 2 ^ 52 ∨ 4 * (X - s * Y) ≥ -Y)

theorem places_scale (s X Y k : Int) (hk : 0 < k) : placesP s (X * k) (Y * k) ↔ placesP s X Y := by
  have e : X * k - s * (Y * k) = (X - s * Y) * k := by grind
  have a : ((2 * ((X - s * Y) * k)).natAbs : Int) = ((2 * (X - s * Y)).natAbs : Int) * k := by
    rw [show 2 * ((X - s * Y) * k) = (2 * (X - s * Y)) * k by grind, Int.natAbs_mul]
    simp [Int.natAbs_of_nonneg (Int.le_of_lt hk)]
  simp only [placesP, e, a]
  constructor
  · rintro ⟨h1, h2, h3⟩
    refine ⟨Int.le_of_mul_le_mul_right h1 hk, ?_, ?_⟩
    · rcases h2 with h | h
      · exact Or.inl (Int.lt_of_mul_lt_mul_right h (Int.le_of_lt hk))
      · exact Or.inr h
    · rcases h3 with h | h
      · exact Or.inl h
      · right
        have : (-Y) * k ≤ (4 * (X - s * Y)) * k := by grind
        exact Int.le_of_mul_le_mul_right this hk
  · rintro ⟨h1, h2, h3⟩
    refine ⟨Int.mul_le_mul_of_nonneg_right h1 (Int.le_of_lt hk), ?_, ?_⟩
    · rcases h2 with h | h
      · exact Or.inl (Int.mul_lt_mul_of_pos_right h hk)
      · exact Or.inr h
    · rcases h3 with h | h
      · exact Or.inl h
      · right
        have := Int.mul_le_mul_of_nonneg_right h (Int.le_of_lt hk)
        grind

/-- Rounding a quotient from `2^52` to `2^53` by its remainder. -/

theorem round_plain (X Y q r up : Int) (hY : 0 < Y) (hX : X = q * Y + r) (hr : 0 ≤ r) (hrY : r < Y)
    (lo : 2 ^ 52 ≤ q) (hup : up = (if 2 * r > Y then 1 else if 2 * r = Y then q % 2 else 0)) :
    placesP (q + up) X Y ∧ 2 ^ 52 ≤ q + up ∧ q + up ≤ q + 1 := by
  have e : X - (q + up) * Y = r - up * Y := by rw [hX]; grind
  simp only [placesP, e]
  split at hup
  · subst hup
    refine ⟨?_, ?_, ?_⟩ <;> omega
  · split at hup
    · rcases (show q % 2 = 0 ∨ q % 2 = 1 by omega) with h | h
      · rw [h] at hup; subst hup; simp; omega
      · rw [h] at hup; subst hup
        refine ⟨⟨?_, ?_, ?_⟩, ?_, ?_⟩ <;> omega
    · subst hup; simp; omega

/-- Halving a quotient from `2^53` to `2^54`, rounding by the bit it drops and the remainder. -/

theorem round_halved (X Y q r : Int) (hY : 0 < Y) (hX : X = q * Y + r) (hr : 0 ≤ r) (hrY : r < Y)
    (lo : 2 ^ 53 ≤ q) (hi : q < 2 ^ 54) (up : Bool)
    (hup : up = (q % 2 == 1 && (decide (r > 0) || (q / 2) % 2 == 1))) :
    placesP (q / 2 + if up then 1 else 0) X (Y * 2) ∧ 2 ^ 52 ≤ q / 2 ∧ q / 2 < 2 ^ 53 := by
  have hq : q = 2 * (q / 2) + q % 2 := by omega
  have hqY : q * Y = 2 * ((q / 2) * Y) + (q % 2) * Y := by
    conv => lhs; rw [hq]
    grind
  refine ⟨?_, by omega, by omega⟩
  rcases (show q % 2 = 0 ∨ q % 2 = 1 by omega) with h | h
  · have : up = false := by simp [hup, h]
    subst this
    have e : X - (q / 2 + 0) * (Y * 2) = r := by rw [hX, hqY, h]; grind
    simp only [placesP, e, Bool.false_eq_true, ↓reduceIte]
    refine ⟨?_, ?_, ?_⟩ <;> omega
  · rw [h] at hqY
    by_cases r0 : r > 0
    · have : up = true := by simp [hup, h, r0]
      subst this
      have e : X - (q / 2 + 1) * (Y * 2) = r - Y := by rw [hX, hqY]; grind
      simp only [placesP, e, ↓reduceIte]
      refine ⟨?_, ?_, ?_⟩ <;> omega
    · have rz : r = 0 := by omega
      rcases (show (q / 2) % 2 = 0 ∨ (q / 2) % 2 = 1 by omega) with hh | hh
      · have : up = false := by simp [hup, h, rz, hh]
        subst this
        have e : X - (q / 2 + 0) * (Y * 2) = Y := by rw [hX, hqY, rz]; grind
        simp only [placesP, e, Bool.false_eq_true, ↓reduceIte]
        refine ⟨?_, ?_, ?_⟩ <;> omega
      · have : up = true := by simp [hup, h, rz, hh]
        subst this
        have e : X - (q / 2 + 1) * (Y * 2) = -Y := by rw [hX, hqY, rz]; grind
        simp only [placesP, e, ↓reduceIte]
        refine ⟨?_, ?_, ?_⟩ <;> omega

/-- A significand that rounded up to `2^53` is `2^52` of the next place. -/

theorem places_carry (X Y : Int) (hY : 0 < Y) (h : placesP (2 ^ 53) X Y) : placesP (2 ^ 52) X (Y * 2) := by
  have e : X - 2 ^ 52 * (Y * 2) = X - 2 ^ 53 * Y := by grind
  simp only [placesP, e] at h ⊢
  refine ⟨?_, ?_, ?_⟩ <;> omega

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

theorem isLE_decide (a b : Int) : (compare a b).isLE = decide (a ≤ b) := by
  by_cases h : a < b
  · rw [Int.compare_eq_lt.mpr h]; simp; omega
  · by_cases h2 : a = b
    · subst h2; rw [Int.compare_eq_eq.mpr rfl]; simp
    · rw [Int.compare_eq_gt.mpr (by omega)]; simp; omega

theorem scaled_up (n d : Int) (E : Nat) :
    Elixir.Localize.Unit.Conversion.Exact.«binary_scaled/3» (.integer n) (.integer d) (.integer E) =
      .ok (.tuple #[.integer n, .integer (d * 2 ^ E)]) := by
  unfold Elixir.Localize.Unit.Conversion.Exact.«binary_scaled/3»
  simp [Lynx.Except.guard, Erlang.erlang.«>=/2», isGE_decide, Erlang.erlang.«bsl/2», Int.shiftLeft_eq]

theorem scaled_down (n d : Int) (E : Nat) :
    Elixir.Localize.Unit.Conversion.Exact.«binary_scaled/3» (.integer n) (.integer d) (.integer (-((E : Int) + 1))) =
      .ok (.tuple #[.integer (n * 2 ^ (E + 1)), .integer d]) := by
  unfold Elixir.Localize.Unit.Conversion.Exact.«binary_scaled/3»
  have : ¬ (0 : Int) ≤ -((E : Int) + 1) := by omega
  simp [Lynx.Except.guard, Erlang.erlang.«>=/2», isGE_decide, this, Erlang.erlang.«-/1»]
  rw [show (E : Int) + 1 = ((E + 1 : Nat) : Int) by omega]
  simp [Erlang.erlang.«bsl/2», Int.shiftLeft_eq]

theorem round_up_eval (r D q : Int) (hq : 0 ≤ q) :
    Elixir.Localize.Unit.Conversion.Exact.«round_up/3» (.integer r) (.integer D) (.integer q) =
      .ok (.integer (if 2 * r > D then 1 else if 2 * r = D then q % 2 else 0)) := by
  unfold Elixir.Localize.Unit.Conversion.Exact.«round_up/3»
  by_cases a : 2 * r > D
  · simp [Lynx.Except.guard, Lynx.Except.tryWith, Erlang.erlang.«>/2», Erlang.erlang.«*/2», gt_decide, a]
  · by_cases b : 2 * r = D
    · simp [Lynx.Except.guard, Lynx.Except.tryWith, Erlang.erlang.«>/2», Erlang.erlang.«*/2», gt_decide, a, b,
        Erlang.erlang.«==/2_integers», Int.tmod_eq_emod_of_nonneg hq]
    · simp [Lynx.Except.guard, Lynx.Except.tryWith, Erlang.erlang.«>/2», Erlang.erlang.«*/2», gt_decide, a, b,
        Erlang.erlang.«==/2_integers»]

theorem carried_eval (s e : Int) :
    Elixir.Localize.Unit.Conversion.Exact.«carried/2» (.integer s) (.integer e) =
      .ok (if s = 2 ^ 53 then .tuple #[.integer (2 ^ 52), .integer (e + 1)] else .tuple #[.integer s, .integer e]) := by
  unfold Elixir.Localize.Unit.Conversion.Exact.«carried/2»
  by_cases h : s = 2 ^ 53
  · subst h; simp [Erlang.erlang.«+/2»]
  · split
    · rename_i heq; simp at heq; omega
    · simp [h, show ¬ s = 9007199254740992 from h]

theorem normal_eval (s e : Int) :
    Elixir.Localize.Unit.Conversion.Exact.«normal_fields/2» (.integer s) (.integer e) =
      .ok (if -1074 ≤ e ∧ e ≤ 971 then .tuple #[.atom "ok", .integer s, .integer e] else .atom "outside") := by
  unfold Elixir.Localize.Unit.Conversion.Exact.«normal_fields/2»
  by_cases h : -1074 ≤ e ∧ e ≤ 971
  · simp [Lynx.Except.guard, Lynx.Except.andAlso, Erlang.erlang.«>=/2», Erlang.erlang.«=</2», isGE_decide,
      isLE_decide, h]
  · by_cases h1 : -1074 ≤ e
    · have h2 : ¬ e ≤ 971 := fun h2 => h ⟨h1, h2⟩
      simp [Lynx.Except.guard, Lynx.Except.andAlso, Erlang.erlang.«>=/2», Erlang.erlang.«=</2», isGE_decide,
        isLE_decide, h1, h2, Except.tryWith]
    · simp [Lynx.Except.guard, Lynx.Except.andAlso, Erlang.erlang.«>=/2», Erlang.erlang.«=</2», isGE_decide,
        isLE_decide, h1, h, Except.tryWith]

theorem significand_plain (q r D e : Int) (hq0 : 0 ≤ q) (hq : q < 2 ^ 53) :
    Elixir.Localize.Unit.Conversion.Exact.«rounded_significand/4» (.integer q) (.integer r) (.integer D) (.integer e) =
      Elixir.Localize.Unit.Conversion.Exact.«carried/2»
        (.integer (q + if 2 * r > D then 1 else if 2 * r = D then q % 2 else 0)) (.integer e) := by
  unfold Elixir.Localize.Unit.Conversion.Exact.«rounded_significand/4»
  have : ¬ (9007199254740992 : Int) ≤ q := by omega
  simp [Lynx.Except.guard, Erlang.erlang.«>=/2», isGE_decide, this, round_up_eval r D q hq0, Erlang.erlang.«+/2»]

theorem significand_halved (q r D e : Int) (hq : 2 ^ 53 ≤ q) (hq1 : q < 2 ^ 54) :
    Elixir.Localize.Unit.Conversion.Exact.«rounded_significand/4» (.integer q) (.integer r) (.integer D) (.integer e) =
      Elixir.Localize.Unit.Conversion.Exact.«carried/2»
        (.integer (q / 2 + if (q % 2 == 1 && (decide (r > 0) || (q / 2) % 2 == 1)) then 1 else 0))
        (.integer (e + 1)) := by
  unfold Elixir.Localize.Unit.Conversion.Exact.«rounded_significand/4»
  have h0 : (9007199254740992 : Int) ≤ q := by omega
  have q0 : 0 ≤ q := by omega
  have h2 : 0 ≤ q / 2 := by omega
  have notTop : ¬ q / 2 = 2 ^ 53 := by omega
  simp only [Lynx.Except.guard, Erlang.erlang.«>=/2», isGE_decide, h0, decide_true, ↓reduceIte, bind, Except.bind,
    Erlang.erlang.«div/2_integers» q 2 (by decide), Erlang.erlang.«rem/2_integers» q 2 (by decide),
    Erlang.erlang.«rem/2_integers» _ 2 (by decide), Int.tdiv_eq_ediv_of_nonneg q0, Int.tmod_eq_emod_of_nonneg q0,
    Int.tmod_eq_emod_of_nonneg h2]
  have nt : ¬ q / 2 = 9007199254740992 := notTop
  by_cases a : q % 2 = 1 <;> by_cases b : 0 < r <;> by_cases c : q / 2 % 2 = 1 <;>
    simp [Lynx.Except.andAlso, Lynx.Except.orElse, Erlang.erlang.«>=/2», isGE_decide, h0,
      Erlang.erlang.«==/2_integers», Erlang.erlang.«>/2», gt_decide, Erlang.erlang.«+/2», carried_eval, a, b, c,
      nt, Except.tryWith, Lynx.Term.true, Lynx.Term.false]

/-- The leading byte of an unsigned encoding and the bytes after it. -/

theorem bytes_lead : ∀ (fuel n : Nat), n < fuel →
    ∃ first : UInt8, ∃ rest : List UInt8, (Lynx.Binary.unsignedBytes fuel n).reverse = first :: rest ∧
      first.toNat * 256 ^ rest.length ≤ n ∧ n < (first.toNat + 1) * 256 ^ rest.length ∧
      (0 < n → 0 < first.toNat)
  | 0, _, small => absurd small (Nat.not_lt_zero _)
  | fuel + 1, n, small => by
    by_cases byte : n < 256
    · refine ⟨UInt8.ofNat n, [], ?_, ?_, ?_, ?_⟩
      · simp [Lynx.Binary.unsignedBytes, byte]
      · simp [Nat.mod_eq_of_lt byte]
      · simp [Nat.mod_eq_of_lt byte]
      · simp [Nat.mod_eq_of_lt byte]
    · obtain ⟨first, rest, hr, lo, hi, _⟩ := bytes_lead fuel (n / 256) (by omega)
      refine ⟨first, rest ++ [UInt8.ofNat (n % 256)], ?_, ?_, ?_, ?_⟩
      · simp [Lynx.Binary.unsignedBytes, byte, hr]
      · rw [List.length_append, List.length_singleton, Nat.pow_succ, ← Nat.mul_assoc]; omega
      · rw [List.length_append, List.length_singleton, Nat.pow_succ, ← Nat.mul_assoc]; omega
      · intro _
        have : 1 ≤ n / 256 := by omega
        rcases Nat.eq_zero_or_pos first.toNat with h | h
        · rw [h] at hi; omega
        · exact h

theorem byte_bits_model (v : Nat) (h0 : 0 < v) (h1 : v < 256) :
    ∃ k : Nat, Elixir.Localize.Unit.Conversion.Exact.«byte_bits/1» (.integer v) = .ok (.integer k) ∧
      1 ≤ k ∧ k ≤ 8 ∧ 2 ^ (k - 1) ≤ v ∧ v < 2 ^ k := by
  unfold Elixir.Localize.Unit.Conversion.Exact.«byte_bits/1»
  by_cases a : 128 ≤ v
  · refine ⟨8, ?_, by omega, by omega, ?_, ?_⟩
    · simp [Erlang.erlang.«>=/2», isGE_decide, show (((128:Int) ≤ (v:Int)) ↔ 128 ≤ v) by omega, show (((64:Int) ≤ (v:Int)) ↔ 64 ≤ v) by omega, show (((32:Int) ≤ (v:Int)) ↔ 32 ≤ v) by omega, show (((16:Int) ≤ (v:Int)) ↔ 16 ≤ v) by omega, show (((8:Int) ≤ (v:Int)) ↔ 8 ≤ v) by omega, show (((4:Int) ≤ (v:Int)) ↔ 4 ≤ v) by omega, show (((2:Int) ≤ (v:Int)) ↔ 2 ≤ v) by omega, *]
    all_goals (simp; omega)
  by_cases b : 64 ≤ v
  · refine ⟨7, ?_, by omega, by omega, ?_, ?_⟩
    · simp [Erlang.erlang.«>=/2», isGE_decide, show (((128:Int) ≤ (v:Int)) ↔ 128 ≤ v) by omega, show (((64:Int) ≤ (v:Int)) ↔ 64 ≤ v) by omega, show (((32:Int) ≤ (v:Int)) ↔ 32 ≤ v) by omega, show (((16:Int) ≤ (v:Int)) ↔ 16 ≤ v) by omega, show (((8:Int) ≤ (v:Int)) ↔ 8 ≤ v) by omega, show (((4:Int) ≤ (v:Int)) ↔ 4 ≤ v) by omega, show (((2:Int) ≤ (v:Int)) ↔ 2 ≤ v) by omega, *]
    all_goals (simp; omega)
  by_cases c : 32 ≤ v
  · refine ⟨6, ?_, by omega, by omega, ?_, ?_⟩
    · simp [Erlang.erlang.«>=/2», isGE_decide, show (((128:Int) ≤ (v:Int)) ↔ 128 ≤ v) by omega, show (((64:Int) ≤ (v:Int)) ↔ 64 ≤ v) by omega, show (((32:Int) ≤ (v:Int)) ↔ 32 ≤ v) by omega, show (((16:Int) ≤ (v:Int)) ↔ 16 ≤ v) by omega, show (((8:Int) ≤ (v:Int)) ↔ 8 ≤ v) by omega, show (((4:Int) ≤ (v:Int)) ↔ 4 ≤ v) by omega, show (((2:Int) ≤ (v:Int)) ↔ 2 ≤ v) by omega, *]
    all_goals (simp; omega)
  by_cases d : 16 ≤ v
  · refine ⟨5, ?_, by omega, by omega, ?_, ?_⟩
    · simp [Erlang.erlang.«>=/2», isGE_decide, show (((128:Int) ≤ (v:Int)) ↔ 128 ≤ v) by omega, show (((64:Int) ≤ (v:Int)) ↔ 64 ≤ v) by omega, show (((32:Int) ≤ (v:Int)) ↔ 32 ≤ v) by omega, show (((16:Int) ≤ (v:Int)) ↔ 16 ≤ v) by omega, show (((8:Int) ≤ (v:Int)) ↔ 8 ≤ v) by omega, show (((4:Int) ≤ (v:Int)) ↔ 4 ≤ v) by omega, show (((2:Int) ≤ (v:Int)) ↔ 2 ≤ v) by omega, *]
    all_goals (simp; omega)
  by_cases e : 8 ≤ v
  · refine ⟨4, ?_, by omega, by omega, ?_, ?_⟩
    · simp [Erlang.erlang.«>=/2», isGE_decide, show (((128:Int) ≤ (v:Int)) ↔ 128 ≤ v) by omega, show (((64:Int) ≤ (v:Int)) ↔ 64 ≤ v) by omega, show (((32:Int) ≤ (v:Int)) ↔ 32 ≤ v) by omega, show (((16:Int) ≤ (v:Int)) ↔ 16 ≤ v) by omega, show (((8:Int) ≤ (v:Int)) ↔ 8 ≤ v) by omega, show (((4:Int) ≤ (v:Int)) ↔ 4 ≤ v) by omega, show (((2:Int) ≤ (v:Int)) ↔ 2 ≤ v) by omega, *]
    all_goals (simp; omega)
  by_cases f : 4 ≤ v
  · refine ⟨3, ?_, by omega, by omega, ?_, ?_⟩
    · simp [Erlang.erlang.«>=/2», isGE_decide, show (((128:Int) ≤ (v:Int)) ↔ 128 ≤ v) by omega, show (((64:Int) ≤ (v:Int)) ↔ 64 ≤ v) by omega, show (((32:Int) ≤ (v:Int)) ↔ 32 ≤ v) by omega, show (((16:Int) ≤ (v:Int)) ↔ 16 ≤ v) by omega, show (((8:Int) ≤ (v:Int)) ↔ 8 ≤ v) by omega, show (((4:Int) ≤ (v:Int)) ↔ 4 ≤ v) by omega, show (((2:Int) ≤ (v:Int)) ↔ 2 ≤ v) by omega, *]
    all_goals (simp; omega)
  by_cases g : 2 ≤ v
  · refine ⟨2, ?_, by omega, by omega, ?_, ?_⟩
    · simp [Erlang.erlang.«>=/2», isGE_decide, show (((128:Int) ≤ (v:Int)) ↔ 128 ≤ v) by omega, show (((64:Int) ≤ (v:Int)) ↔ 64 ≤ v) by omega, show (((32:Int) ≤ (v:Int)) ↔ 32 ≤ v) by omega, show (((16:Int) ≤ (v:Int)) ↔ 16 ≤ v) by omega, show (((8:Int) ≤ (v:Int)) ↔ 8 ≤ v) by omega, show (((4:Int) ≤ (v:Int)) ↔ 4 ≤ v) by omega, show (((2:Int) ≤ (v:Int)) ↔ 2 ≤ v) by omega, *]
    all_goals (simp; omega)
  refine ⟨1, ?_, by omega, by omega, ?_, ?_⟩
  · simp [Erlang.erlang.«>=/2», isGE_decide, show (((128:Int) ≤ (v:Int)) ↔ 128 ≤ v) by omega, show (((64:Int) ≤ (v:Int)) ↔ 64 ≤ v) by omega, show (((32:Int) ≤ (v:Int)) ↔ 32 ≤ v) by omega, show (((16:Int) ≤ (v:Int)) ↔ 16 ≤ v) by omega, show (((8:Int) ≤ (v:Int)) ↔ 8 ≤ v) by omega, show (((4:Int) ≤ (v:Int)) ↔ 4 ≤ v) by omega, show (((2:Int) ≤ (v:Int)) ↔ 2 ≤ v) by omega, *]
  all_goals (simp; omega)

theorem bit_length_model (x : Nat) (hx : 0 < x) :
    ∃ b : Nat, Elixir.Localize.Unit.Conversion.Exact.«bit_length/1» (.integer x) = .ok (.integer b) ∧
      1 ≤ b ∧ 2 ^ (b - 1) ≤ x ∧ x < 2 ^ b := by
  obtain ⟨first, rest, hr, lo, hi, pos⟩ := bytes_lead (x + 1) x (by omega)
  have f0 := pos hx
  have f1 := first.toNat_lt
  obtain ⟨k, hk, k1, k8, klo, khi⟩ := byte_bits_model first.toNat f0 f1
  have enc : Erlang.binary.«encode_unsigned/1» (.integer (x : Int)) =
      .ok (.bitstring ⟨(first :: rest).toArray⟩ 0 (Term.Bitstring.valid_aligned _)) := by
    simp [Erlang.binary.«encode_unsigned/1», hr, Lynx.Binary.binary]
    omega
  refine ⟨8 * rest.length + k, ?_, by omega, ?_, ?_⟩
  · unfold Elixir.Localize.Unit.Conversion.Exact.«bit_length/1»
    simp only [bind, Except.bind, enc]
    rw [Term.Bitstring.matchInteger_byte]
    have size : (ByteArray.mk rest.toArray).size = rest.length := by simp [ByteArray.size]
    simp [Term.Bitstring.matchTail, Term.Bitstring.bitSize, Erlang.erlang.«byte_size/1», size, hk,
      Erlang.erlang.«*/2», Erlang.erlang.«+/2»]
    have m : ((if ByteArray.mk rest.toArray = ByteArray.empty then 0 else rest.length * 8) % 8 == 0) = true := by
      split <;> simp
    rw [m]
  · have p : 2 ^ (8 * rest.length + k - 1) = 256 ^ rest.length * 2 ^ (k - 1) := by
      rw [show 8 * rest.length + k - 1 = 8 * rest.length + (k - 1) by omega, Nat.pow_add, Nat.pow_mul]
    rw [p, Nat.mul_comm]
    exact Nat.le_trans (Nat.mul_le_mul_right _ klo) lo
  · have p : 2 ^ (8 * rest.length + k) = 256 ^ rest.length * 2 ^ k := by
      rw [Nat.pow_add, Nat.pow_mul]
    rw [p, Nat.mul_comm]
    exact Nat.lt_of_lt_of_le hi (Nat.mul_le_mul_right _ khi)

theorem two_pos (k : Nat) : (0 : Int) < 2 ^ k := Int.pow_pos (by decide)

/-- The dividend and divisor put the quotient between `2^52` and `2^54`. -/

theorem scaled_up_bounds (n d : Int) (a b E : Nat) (alo : 2 ^ (a - 1) ≤ n) (ahi : n < 2 ^ a)
    (blo : 2 ^ (b - 1) ≤ d) (bhi : d < 2 ^ b) (b1 : 1 ≤ b) (he : (a : Int) - b - 53 = E) :
    2 ^ 52 * (d * 2 ^ E) < n ∧ n < 2 ^ 54 * (d * 2 ^ E) := by
  constructor
  · have hp : (2 : Int) ^ (a - 1) = 2 ^ 52 * (2 ^ b * 2 ^ E) := by
      rw [show a - 1 = 52 + (b + E) by omega, Int.pow_add, Int.pow_add]
    have m : d * 2 ^ E < 2 ^ b * 2 ^ E := Int.mul_lt_mul_of_pos_right bhi (two_pos E)
    have m2 := Int.mul_lt_mul_of_pos_left m (two_pos 52)
    omega
  · have hp : (2 : Int) ^ a = 2 ^ 54 * (2 ^ (b - 1) * 2 ^ E) := by
      rw [show a = 54 + ((b - 1) + E) by omega, Int.pow_add, Int.pow_add]
    have m : 2 ^ (b - 1) * 2 ^ E ≤ d * 2 ^ E := Int.mul_le_mul_of_nonneg_right blo (Int.le_of_lt (two_pos E))
    have m2 := Int.mul_le_mul_of_nonneg_left m (Int.le_of_lt (two_pos 54))
    omega

theorem scaled_down_bounds (n d : Int) (a b E : Nat) (alo : 2 ^ (a - 1) ≤ n) (ahi : n < 2 ^ a)
    (blo : 2 ^ (b - 1) ≤ d) (bhi : d < 2 ^ b) (a1 : 1 ≤ a) (b1 : 1 ≤ b) (he : (a : Int) - b - 53 = -((E : Int) + 1)) :
    2 ^ 52 * d < n * 2 ^ (E + 1) ∧ n * 2 ^ (E + 1) < 2 ^ 54 * d := by
  constructor
  · have hp : (2 : Int) ^ 52 * 2 ^ b = 2 ^ (a - 1) * 2 ^ (E + 1) := by
      rw [← Int.pow_add, ← Int.pow_add]; congr 1; omega
    have m := Int.mul_lt_mul_of_pos_left bhi (two_pos 52)
    have m2 := Int.mul_le_mul_of_nonneg_right alo (Int.le_of_lt (two_pos (E + 1)))
    omega
  · have hp : (2 : Int) ^ a * 2 ^ (E + 1) = 2 ^ 54 * 2 ^ (b - 1) := by
      rw [← Int.pow_add, ← Int.pow_add]; congr 1; omega
    have m := Int.mul_lt_mul_of_pos_right ahi (two_pos (E + 1))
    have m2 := Int.mul_le_mul_of_nonneg_left blo (Int.le_of_lt (two_pos 54))
    omega

/-- Where the law reads the significand against the ratio at an exponent. -/

abbrev placesAt (s e n d : Int) : Prop :=
  if 0 ≤ e then placesP s n (d * 2 ^ e.toNat) else placesP s (n * 2 ^ (-e).toNat) d

theorem places_at_up (s n d : Int) (E j : Nat) (h : placesP s n (d * 2 ^ E * 2 ^ j)) :
    placesAt s ((E : Int) + j) n d := by
  have c : 0 ≤ (E : Int) + j := by omega
  simp only [placesAt, c, ↓reduceIte]
  rw [show ((E : Int) + j).toNat = E + j by omega, Int.pow_add, ← Int.mul_assoc]
  exact h

theorem places_at_down (s n d : Int) (E j : Nat) (hd : 0 < d) (h : placesP s (n * 2 ^ (E + 1)) (d * 2 ^ j)) :
    placesAt s (-((E : Int) + 1) + j) n d := by
  by_cases c : 0 ≤ -((E : Int) + 1) + j
  · simp only [placesAt, c, ↓reduceIte]
    have hj : j = (E + 1) + (-((E : Int) + 1) + j).toNat := by omega
    rw [hj, Int.pow_add 2 (E + 1), Int.mul_comm (2 ^ (E + 1)), ← Int.mul_assoc] at h
    exact (places_scale s n (d * 2 ^ (-((E : Int) + 1) + j).toNat) _ (two_pos _)).mp h
  · simp only [placesAt, c, ↓reduceIte]
    have hk : E + 1 = (-(-((E : Int) + 1) + j)).toNat + j := by omega
    rw [hk, Int.pow_add 2 (-(-((E : Int) + 1) + j)).toNat j, ← Int.mul_assoc] at h
    exact (places_scale s (n * 2 ^ (-(-((E : Int) + 1) + j)).toNat) d _ (two_pos _)).mp h

/-- The significand the quotient rounds to, and how many places it moved. -/

theorem round_core (X Y e : Int) (hY : 0 < Y) (lo : 2 ^ 52 * Y < X) (hi : X < 2 ^ 54 * Y) :
    ∃ s : Int, ∃ j : Nat, Elixir.Localize.Unit.Conversion.Exact.«rounded_significand/4»
        (.integer (X / Y)) (.integer (X % Y)) (.integer Y) (.integer e) =
          .ok (.tuple #[.integer s, .integer (e + j)]) ∧
      2 ^ 52 ≤ s ∧ s < 2 ^ 53 ∧ placesP s X (Y * 2 ^ j) := by
  have hX : X = X / Y * Y + X % Y := by have := Int.emod_add_ediv_mul X Y; omega
  have hr : 0 ≤ X % Y := Int.emod_nonneg X (by omega)
  have hrY : X % Y < Y := Int.emod_lt_of_pos X hY
  have qlo : 2 ^ 52 ≤ X / Y := (Int.le_ediv_iff_mul_le hY).mpr (by omega)
  have qhi : X / Y < 2 ^ 54 := (Int.ediv_lt_iff_lt_mul hY).mpr (by omega)
  by_cases hq : X / Y < 2 ^ 53
  · rw [significand_plain _ _ _ _ (by omega) hq, carried_eval]
    have rp := round_plain X Y (X / Y) (X % Y) _ hY hX hr hrY qlo rfl
    generalize X / Y + (if 2 * (X % Y) > Y then 1 else if 2 * (X % Y) = Y then X / Y % 2 else 0) = s0 at rp ⊢
    by_cases top : s0 = 2 ^ 53
    · subst top
      refine ⟨2 ^ 52, 1, by simp, by omega, by omega, ?_⟩
      simpa using places_carry X Y hY rp.1
    · refine ⟨s0, 0, by simp [show ¬ s0 = 9007199254740992 from top], by omega, by omega, ?_⟩
      simpa using rp.1
  · rw [significand_halved _ _ _ _ (by omega) qhi, carried_eval]
    have rh := round_halved X Y (X / Y) (X % Y) hY hX hr hrY (by omega) qhi _ rfl
    generalize (X / Y % 2 == 1 && (decide (X % Y > 0) || X / Y / 2 % 2 == 1)) = up at rh ⊢
    have bound : X / Y / 2 + (if up then 1 else 0) ≤ 2 ^ 53 := by split <;> omega
    have lowb : 2 ^ 52 ≤ X / Y / 2 + (if up then 1 else 0) := by split <;> omega
    generalize X / Y / 2 + (if up then 1 else 0) = s1 at rh bound lowb ⊢
    by_cases top : s1 = 2 ^ 53
    · subst top
      refine ⟨2 ^ 52, 2, ?_, by omega, by omega, ?_⟩
      · simp [Int.add_assoc]
      · have := places_carry X (Y * 2) (by omega) rh.1
        rw [show Y * 2 ^ 2 = Y * 2 * 2 by grind]
        exact this
    · refine ⟨s1, 1, by simp [show ¬ s1 = 9007199254740992 from top], by omega, by omega, ?_⟩
      simpa using rh.1

/-- The fields come from a significand from `2^52` to `2^53 - 1` and an exponent at
which it is the nearest to the ratio, before the exponent's range is checked. -/

theorem fields_core (n d : Nat) (hn : 0 < n) (hd : 0 < d) :
    ∃ s e : Int, Elixir.Localize.Unit.Conversion.Exact.«float_fields/1» (.tuple #[.integer n, .integer d]) =
        Elixir.Localize.Unit.Conversion.Exact.«normal_fields/2» (.integer s) (.integer e) ∧
      2 ^ 52 ≤ s ∧ s < 2 ^ 53 ∧ placesAt s e n d := by
  obtain ⟨a, ha, a1, alo, ahi⟩ := bit_length_model n hn
  obtain ⟨b, hb, b1, blo, bhi⟩ := bit_length_model d hd
  have alo' : (2 : Int) ^ (a - 1) ≤ (n : Int) := by exact_mod_cast alo
  have ahi' : (n : Int) < 2 ^ a := by exact_mod_cast ahi
  have blo' : (2 : Int) ^ (b - 1) ≤ (d : Int) := by exact_mod_cast blo
  have bhi' : (d : Int) < 2 ^ b := by exact_mod_cast bhi
  unfold Elixir.Localize.Unit.Conversion.Exact.«float_fields/1»
  simp only [bind, Except.bind, ha, hb, Erlang.erlang.«-/2»]
  by_cases he : 0 ≤ (a : Int) - b - 53
  · obtain ⟨E, hE⟩ := Int.eq_ofNat_of_zero_le he
    rw [hE, scaled_up]
    have bd := scaled_up_bounds n d a b E alo' ahi' blo' bhi' b1 hE
    have Y0 : 0 < (d : Int) * 2 ^ E := Int.mul_pos (by omega) (two_pos E)
    obtain ⟨s, j, hr, s1, s2, hp⟩ := round_core n (d * 2 ^ E) E Y0 bd.1 bd.2
    have n0 : (0 : Int) ≤ n := by omega
    simp only [Erlang.erlang.«div/2_integers» _ _ (Int.ne_of_gt Y0), Erlang.erlang.«rem/2_integers» _ _ (Int.ne_of_gt Y0),
      Int.tdiv_eq_ediv_of_nonneg n0, Int.tmod_eq_emod_of_nonneg n0, hr]
    exact ⟨s, E + j, rfl, s1, s2, places_at_up s n d E j hp⟩
  · have hE : (a : Int) - b - 53 = -(((-((a : Int) - b - 53) - 1).toNat : Int) + 1) := by omega
    generalize (-((a : Int) - b - 53) - 1).toNat = E at hE
    rw [hE, scaled_down]
    have bd := scaled_down_bounds n d a b E alo' ahi' blo' bhi' a1 b1 hE
    have Y0 : 0 < (d : Int) := by omega
    obtain ⟨s, j, hr, s1, s2, hp⟩ := round_core (n * 2 ^ (E + 1)) d (-((E : Int) + 1)) Y0 bd.1 bd.2
    have n0 : (0 : Int) ≤ n * 2 ^ (E + 1) := Int.mul_nonneg (by omega) (Int.le_of_lt (two_pos _))
    simp only [Erlang.erlang.«div/2_integers» _ _ (Int.ne_of_gt Y0), Erlang.erlang.«rem/2_integers» _ _ (Int.ne_of_gt Y0),
      Int.tdiv_eq_ediv_of_nonneg n0, Int.tmod_eq_emod_of_nonneg n0, hr]
    exact ⟨s, -((E : Int) + 1) + j, rfl, s1, s2, places_at_down s n d E j Y0 hp⟩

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

theorem pow_any (b : Int) (k : Nat) :
    Elixir.Integer.«pow/2» (.integer b) (.integer k) = .ok (.integer (b ^ k)) := by
  have hpow := integer_pow_eval k b 1
  have hk : (if k = 0 then (1 : Int) else 1 * b ^ k) = b ^ k := by split <;> simp_all
  rw [hk] at hpow
  have hnlt : ¬ compare (k : Int) 0 = .lt := fun h => by have := Int.compare_eq_lt.mp h; omega
  have hge : (compare (k : Int) 0).isGE = true := by rw [isGE_decide]; simp
  simp [Elixir.Integer.«pow/2», Elixir.Kernel.«**/2», Lynx.Except.andAlso, Erlang.erlang.«is_integer/1»,
    Erlang.erlang.«>=/2», Erlang.erlang.«</2», hge, hnlt, hpow]

theorem pow_52 : Elixir.Integer.«pow/2» (.integer 2) (.integer 52) = .ok (.integer (2 ^ 52)) :=
  pow_any 2 52

theorem pow_53 : Elixir.Integer.«pow/2» (.integer 2) (.integer 53) = .ok (.integer (2 ^ 53)) :=
  pow_any 2 53

theorem pow_54 : Elixir.Integer.«pow/2» (.integer 2) (.integer 54) = .ok (.integer (2 ^ 54)) :=
  pow_any 2 54

theorem pow_970 : Elixir.Integer.«pow/2» (.integer 2) (.integer 970) = .ok (.integer (2 ^ 970)) :=
  pow_any 2 970

theorem pow_1024 : Elixir.Integer.«pow/2» (.integer 2) (.integer 1024) = .ok (.integer (2 ^ 1024)) :=
  pow_any 2 1024

theorem pow_1076 : Elixir.Integer.«pow/2» (.integer 2) (.integer 1076) = .ok (.integer (2 ^ 1076)) :=
  pow_any 2 1076

theorem places_eval (s X Y : Int) (hs : 0 ≤ s) (h : placesP s X Y) :
    Elixir.Localize.Unit.ExactLawsTest.«places?/3» (.integer s) (.integer X) (.integer Y) = .ok Lynx.Term.true := by
  obtain ⟨h1, h2, h3⟩ := h
  unfold Elixir.Localize.Unit.ExactLawsTest.«places?/3»
  simp only [bind, Except.bind, Erlang.erlang.«*/2», Erlang.erlang.«-/2», Erlang.erlang.«abs/1»,
    Erlang.erlang.«=</2_integers», Erlang.erlang.«</2_integers», Erlang.erlang.«>/2_integers»,
    Erlang.erlang.«>=/2_integers», Erlang.erlang.«rem/2_integers» s 2 (by decide), Erlang.erlang.«==/2_integers»,
    Erlang.erlang.«-/1», pow_52, h1, ↓reduceIte, Int.tmod_eq_emod_of_nonneg hs]
  rw [show (2 : Int) ^ 52 = 4503599627370496 by rfl] at h3
  have h5 : -Y ≤ 4 * (X - s * Y) ∨ 4503599627370496 < s := by omega
  by_cases h4 : ((2 * (X - s * Y)).natAbs : Int) < Y <;> by_cases h6 : 4503599627370496 < s <;>
  rcases h2 with h2 | h2 <;>
    simp [Lynx.Except.andAlso, Lynx.Except.orElse, h2, h4, h6, Lynx.Term.true, Lynx.Term.false] <;> omega

theorem binary_nearest_eval (s e n d : Int) (hs : 0 ≤ s) (h : placesAt s e n d) :
    Elixir.Localize.Unit.ExactLawsTest.«binary_nearest?/4» (.integer s) (.integer e) (.integer n) (.integer d) =
      .ok Lynx.Term.true := by
  unfold Elixir.Localize.Unit.ExactLawsTest.«binary_nearest?/4»
  by_cases he : 0 ≤ e
  · simp only [placesAt, he, ↓reduceIte] at h
    obtain ⟨E, rfl⟩ := Int.eq_ofNat_of_zero_le he
    simp [Lynx.Except.guard, pow_any, Erlang.erlang.«*/2», places_eval s n (d * 2 ^ E) hs (by simpa using h)]
  · simp only [placesAt, he, ↓reduceIte] at h
    have hk : -e = ((-e).toNat : Int) := by omega
    simp [Lynx.Except.guard, he, Erlang.erlang.«-/1», Erlang.erlang.«*/2»]
    rw [hk, pow_any]
    simp [Erlang.erlang.«*/2», places_eval s (n * 2 ^ (-e).toNat) d hs h]

theorem integer_of {t : Term} (h : Erlang.erlang.«is_integer/1» t = .ok (.atom "true")) : ∃ n, t = .integer n := by
  cases t <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at h ⊢

/-- A significand nearest the ratio at an exponent past the normal range puts the
ratio below the smallest normal float or where it rounds to `2^1024`. -/

theorem outside_holds (s e n d : Int) (hn : 0 < n) (hd : 0 < d) (s1 : 2 ^ 52 ≤ s) (s2 : s < 2 ^ 53)
    (h : placesAt s e n d) (out : ¬(-1074 ≤ e ∧ e ≤ 971)) :
    n * 2 ^ 1076 < d * (2 ^ 54 - 1) ∨ d * (2 ^ 1024 - 2 ^ 970) ≤ n := by
  have l52 : (2 : Int) ^ 52 = 4503599627370496 := by rfl
  have l53 : (2 : Int) ^ 53 = 9007199254740992 := by rfl
  have l54 : (2 : Int) ^ 54 = 18014398509481984 := by rfl
  rw [l52] at s1
  rw [l53] at s2
  rw [l54]
  by_cases he : 0 ≤ e
  · simp only [placesAt, he, ↓reduceIte] at h
    right
    generalize hY : d * 2 ^ e.toNat = Y at h
    obtain ⟨h1, _, h3⟩ := h
    rw [l52] at h3
    have Y0 : 0 ≤ Y := by rw [← hY]; exact Int.mul_nonneg (by omega) (Int.le_of_lt (two_pos _))
    have sY := Int.mul_le_mul_of_nonneg_right s1 Y0
    have four : 18014398509481983 * Y ≤ 4 * n := by
      rcases h3 with h3 | h3
      · have := Int.mul_le_mul_of_nonneg_right (show 4503599627370497 ≤ s by omega)
          (show 0 ≤ Y by rw [← hY]; exact Int.mul_nonneg (by omega) (Int.le_of_lt (two_pos _)))
        omega
      · omega
    have hP : (2 : Int) ^ (54 + 970) = 2 ^ 54 * 2 ^ 970 := Int.pow_add 2 54 970
    rw [show (54 + 970 : Nat) = 1024 from rfl, l54] at hP
    have h972 : (2 : Int) ^ (2 + 970) = 2 ^ 2 * 2 ^ 970 := Int.pow_add 2 2 970
    rw [show (2 + 970 : Nat) = 972 from rfl, show (2 : Int) ^ 2 = 4 from rfl] at h972
    have hE : (2 : Int) ^ e.toNat = 4 * 2 ^ 970 * 2 ^ (e.toNat - 972) := by
      have := Int.pow_add 2 972 (e.toNat - 972)
      rw [show 972 + (e.toNat - 972) = e.toNat by omega, h972] at this
      exact this
    rw [hP]
    generalize (2 : Int) ^ 970 = P at hE ⊢
    have one : (1 : Int) ≤ 2 ^ (e.toNat - 972) := two_pos _
    generalize (2 : Int) ^ (e.toNat - 972) = M at hE one
    have P0 : 0 < P := by
      have := two_pos e.toNat
      rw [hE] at this
      rcases Int.lt_or_le 0 P with h | h
      · exact h
      · have : 4 * P * M ≤ 0 := Int.mul_nonpos_of_nonpos_of_nonneg (by omega) (by omega)
        omega
    have big : d * (4 * P) ≤ Y := by
      rw [← hY, hE]
      have := Int.mul_le_mul_of_nonneg_left one (show 0 ≤ d * (4 * P) by
        exact Int.mul_nonneg (by omega) (by omega))
      grind
    have ex : d * (18014398509481984 * P - 2 ^ 970 * 0 - P) = 18014398509481983 * (d * P) := by grind
    have ex2 : d * (4 * P) = 4 * (d * P) := by grind
    simp only [Int.mul_zero, Int.sub_zero] at ex
    omega
  · simp only [placesAt, he, ↓reduceIte] at h
    left
    obtain ⟨h1, h2, _⟩ := h
    have K : 1075 ≤ (-e).toNat := by omega
    generalize hX : n * 2 ^ (-e).toNat = X at h1 h2
    have two : 2 * X < 18014398509481983 * d := by
      by_cases top : s = 9007199254740991
      · subst top
        rcases h2 with h2 | h2
        · omega
        · omega
      · have := Int.mul_le_mul_of_nonneg_right (show s ≤ 9007199254740990 by omega) (Int.le_of_lt hd)
        omega
    have m : n * 2 ^ 1076 ≤ 2 * X := by
      rw [← hX]
      have pk : (2 : Int) ^ ((-e).toNat + 1) = 2 ^ 1076 * 2 ^ ((-e).toNat + 1 - 1076) := by
        have := Int.pow_add 2 1076 ((-e).toNat + 1 - 1076)
        rw [show 1076 + ((-e).toNat + 1 - 1076) = (-e).toNat + 1 by omega] at this
        exact this
      have one : (1 : Int) ≤ 2 ^ ((-e).toNat + 1 - 1076) := two_pos _
      have a := Int.mul_le_mul_of_nonneg_left one (Int.le_of_lt (two_pos 1076))
      have b := Int.mul_le_mul_of_nonneg_left (show (2 : Int) ^ 1076 * 1 ≤ 2 ^ 1076 * 2 ^ ((-e).toNat + 1 - 1076) from a)
        (Int.le_of_lt hn)
      rw [← pk, Int.mul_one, Int.pow_succ 2 (-e).toNat] at b
      have ex : n * (2 ^ (-e).toNat * 2) = 2 * (n * 2 ^ (-e).toNat) := by grind
      omega
    have ex : d * (18014398509481984 - 1) = 18014398509481983 * d := by grind
    omega

end Elixir.Localize.Unit.ExactLawsTest
