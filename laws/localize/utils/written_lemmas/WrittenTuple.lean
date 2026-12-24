module

public import WrittenSteps
public import Lynx
import Lynx.Runner.Elab

@[expose] public section

/-!
Lemmas for `number_written/11` and `integer_written/9`: the digits of a
magnitude rounded to its fraction digits. `decimal_tuple` and `integer_tuple`
run the code's chain and show that what it writes reads back as the
coefficient kept, and that every digit is zero exactly when that is.
-/

open Lynx

set_option linter.unusedSimpArgs false

namespace Elixir.Localize.Utils.DecimalLawsTest

open Elixir.Localize.Utils.Decimal Elixir.Localize.Number.Format

/-- The digits as characters. -/
def chars (L : List Int) : Term := Term.list ((L.map (· + 48)).map .integer)

/-- Characters are all zeros exactly when the digits spell zero. -/
theorem all_zeros : ∀ L : List Int, (∀ d ∈ L, 0 ≤ d ∧ d ≤ 9) →
    Rounding.«zeros?/1» (chars L) = .ok (boolAtom (decide (spell L 0 = 0)))
  | [], _ => by rw [Rounding.«zeros?/1».eq_def]; simp [chars, spell, boolAtom, pure, Except.pure]
  | d :: ds, h => by
    have hd := h d (by simp)
    have hds : ∀ x ∈ ds, 0 ≤ x ∧ x ≤ 9 := fun x m => h x (by simp [m])
    have ih := all_zeros ds hds
    have hb := spell_bounds ds hds
    have shift := spell_shift ds d
    have hp : (0 : Int) < 10 ^ ds.length := Int.pow_pos (by decide)
    have hsp : spell (d :: ds) 0 = spell ds d := by simp [spell]
    rw [Rounding.«zeros?/1».eq_def, hsp, shift]
    by_cases z : d = 0
    · subst z
      simp [chars] at ih
      simp [chars, ih]
    · have hm : 1 * (10 : Int) ^ ds.length ≤ d * 10 ^ ds.length :=
        Int.mul_le_mul_of_nonneg_right (by omega) (Int.le_of_lt hp)
      have ne : ¬ d * 10 ^ ds.length + spell ds 0 = 0 := by omega
      simp only [ne, decide_false]
      simp [chars, boolAtom, pure, Except.pure]
      split <;> simp_all <;> omega

/-- The tuple `W` and `P` digits are written as, its integer digits padded and truncated. -/
theorem written_core (W P : List Int) (X c minimum maximum imin imax : Int) (strip : Bool)
    (hW : ∀ d ∈ W, 0 ≤ d ∧ d ≤ 9) (hP : ∀ d ∈ P, 0 ≤ d ∧ d ≤ 9)
    (value : spell (W ++ P) 0 * 10 ^ (maximum - P.length).toNat = c)
    (long : P.length ≤ maximum) (hc0 : 0 ≤ c) (h0 : 0 ≤ minimum)
    (short : minimum ≤ P.length ∨ (strip = true ∧ P = []))
    (last : P.length ≤ minimum ∨ «last_nonzero?/1» (Term.list (P.map .integer)) = .ok Term.true)
    (integral : strip = false ∨ c % 10 ^ maximum.toNat ≠ 0 ∨ P = [])
    (hmin : 0 ≤ imin) (hmax : 0 ≤ imax) (hle : imax = 0 ∨ imin ≤ imax) :
    ∃ T z : Term,
      (Elixir.Localize.Utils.Digits.«output_tuple/1»
          (.tuple #[.tuple #[Term.list (W.map .integer), Term.list (P.map .integer), .integer 1], .integer X]) >>=
        fun t => Elixir.Localize.Utils.Digits.«pad_integer/2» t (.integer imin) >>=
        fun t => Elixir.Localize.Utils.Digits.«truncate_integer/2» t (.integer imax)) = .ok T ∧
      «digit_tuple?/8» T (.integer 1) (dec 1 c (-maximum)) (.integer minimum) (.integer maximum) (boolAtom strip)
        (.integer X) (.tuple #[.integer imin, .integer imax]) = .ok Term.true ∧
      Rounding.«zero?/1» T = .ok z ∧
      («kept/3» (dec 1 c (-maximum)) (.integer maximum) (.integer imax) >>= fun k => «zero_coefficient?/1» k) =
        .ok z := by
  obtain ⟨E, es, ho, hes⟩ := output_eval W P 1 X
  generalize hz : (imin - W.length).toNat = z
  have hL : ∀ d ∈ List.replicate z 0 ++ W, 0 ≤ d ∧ d ≤ 9 := by
    intro d member
    rcases List.mem_append.mp member with member | member
    · simp [List.mem_replicate] at member; omega
    · exact hW d member
  have hkept := kept_eval 1 c maximum imax hc0 (by omega) hmax
  have finish : ∀ K : List Int, (∀ d ∈ K, 0 ≤ d ∧ d ≤ 9) →
      spell (K ++ P) 0 * 10 ^ (maximum - P.length).toNat = (if imax = 0 then c else c % 10 ^ (imax + maximum).toNat) →
      ∃ z, Rounding.«zero?/1» (.tuple #[.integer 1, chars K, chars P, .integer es, chars E]) = .ok z ∧
        («kept/3» (dec 1 c (-maximum)) (.integer maximum) (.integer imax) >>= fun k => «zero_coefficient?/1» k) =
          .ok z := by
    intro K hK hv
    have hkb := spell_bounds K hK
    have hpb := spell_bounds P hP
    have hR : (0 : Int) < 10 ^ (maximum - P.length).toNat := Int.pow_pos (by decide)
    have hN : (0 : Int) < 10 ^ P.length := Int.pow_pos (by decide)
    rw [hkept, ← hv]
    refine ⟨boolAtom (decide (spell (K ++ P) 0 = 0)), ?_, ?_⟩
    · have both : spell (K ++ P) 0 = 0 ↔ spell K 0 = 0 ∧ spell P 0 = 0 := by
        rw [spell_concat]
        constructor
        · intro h
          have : 0 ≤ spell K 0 * 10 ^ P.length := Int.mul_nonneg hkb.1 (Int.le_of_lt hN)
          have hk0 : spell K 0 * 10 ^ P.length = 0 := by omega
          rcases Int.mul_eq_zero.mp hk0 with h' | h' <;> omega
        · rintro ⟨h1, h2⟩; rw [h1, h2]; simp
      simp only [Rounding.«zero?/1», all_zeros K hK, all_zeros P hP]
      by_cases k0 : spell K 0 = 0 <;> by_cases p0 : spell P 0 = 0 <;>
        simp [Lynx.Except.andAlso, boolAtom, k0, p0, both]
    · have iff : spell (K ++ P) 0 * 10 ^ (maximum - P.length).toNat = 0 ↔ spell (K ++ P) 0 = 0 := by
        rw [Int.mul_eq_zero]; constructor
        · rintro (h | h)
          · exact h
          · omega
        · exact Or.inl
      by_cases e0 : spell (K ++ P) 0 = 0
      · simp [«zero_coefficient?/1», dec, Term.getMapKeys, Erlang.erlang.«==/2», boolAtom, e0]
      · have := mt iff.mp e0
        generalize spell (K ++ P) 0 * 10 ^ (maximum - P.length).toNat = v at this ⊢
        simp [«zero_coefficient?/1», dec, Term.getMapKeys, Erlang.erlang.«==/2», boolAtom, e0, this]
  by_cases zero : imax = 0
  · subst zero
    have hv : spell ((List.replicate z 0 ++ W) ++ P) 0 * 10 ^ (maximum - P.length).toNat = c := by
      rw [List.append_assoc, spell_leading]; exact value
    have hspec := spec_holds (List.replicate z 0 ++ W) P E 1 c es X minimum maximum imin 0 strip hL hP
      (by simp; omega) (Or.inl rfl) (by omega) (by simp only [↓reduceIte]; exact hv)
      long hc0 h0 short last integral hes
    obtain ⟨t, t1, t2⟩ := finish (List.replicate z 0 ++ W) hL (by simp only [↓reduceIte]; exact hv)
    refine ⟨_, t, ?_, hspec, t1, t2⟩
    simp [ho, pad_integer_eval, truncate_zero, hz]
  · have hspell := kept_spell W hW z imax.toNat (by omega)
    rw [show (((z + W.length : Nat) : Int) - (imax.toNat : Int)).toNat =
        (((z + W.length : Nat) : Int) - imax).toNat by omega] at hspell
    generalize hK : (List.replicate z 0 ++ W).drop (((z + W.length : Nat) : Int) - imax).toNat = K at hspell
    have hKb : ∀ d ∈ K, 0 ≤ d ∧ d ≤ 9 := by
      rw [← hK]; exact fun d m => hL d (List.mem_of_mem_drop m)
    have hKlen : (K.length : Int) = min (((z + W.length : Nat) : Int)) imax := by
      rw [← hK, List.length_drop]; simp; omega
    have hPb := spell_bounds P hP
    have hval : spell (K ++ P) 0 * 10 ^ (maximum - P.length).toNat = c % 10 ^ (imax + maximum).toNat := by
      have hT : (0 : Int) < 10 ^ imax.toNat := Int.pow_pos (by decide)
      have hN : (0 : Int) < 10 ^ P.length := Int.pow_pos (by decide)
      have hR : (0 : Int) < 10 ^ (maximum - P.length).toNat := Int.pow_pos (by decide)
      have hsplit : (10 : Int) ^ (imax + maximum).toNat =
          (10 ^ imax.toNat * 10 ^ P.length) * 10 ^ (maximum - P.length).toNat := by
        rw [← Int.pow_add, ← Int.pow_add]; congr 1; omega
      rw [← value, hsplit, mod_scale _ _ _ (Int.mul_pos hT hN) hR, spell_concat, spell_concat, hspell,
        mod_shift _ _ _ _ hT hPb.1 hPb.2]
    have hspec := spec_holds K P E 1 c es X minimum maximum imin imax strip hKb hP
      (by rw [hKlen]; omega) (Or.inr (by rw [hKlen]; omega)) hmax (by simp only [zero, ↓reduceIte]; exact hval)
      long hc0 h0 short last integral hes
    obtain ⟨t, t1, t2⟩ := finish K hKb (by simp only [zero, ↓reduceIte]; exact hval)
    refine ⟨_, t, ?_, hspec, t1, t2⟩
    have hmapped : (List.replicate z (Term.integer 48) ++ (W.map (· + 48)).map Term.integer).drop
        (((z + W.length : Nat) : Int) - imax).toNat = (K.map (· + 48)).map Term.integer := by
      rw [← hK, List.map_drop, List.map_drop]
      simp
    simp only [ho, pad_integer_eval, truncate_eval _ _ _ _ _ imax zero, bind, Except.bind]
    simp only [List.length_map, hz, List.length_append, List.length_replicate]
    rw [hmapped]

/-- A number rounded and then reduced, at any place: past the most `round/3` pads to, `reduce/1` strips the
number's own zeros and leaves what it leaves of a padded one. -/
theorem round_reduce_any (s : Int) (n : Nat) (e p : Int) (m : String) (hm : Seven m) (hs : s = 1 ∨ s = -1)
    (hp0 : 0 ≤ p) : ∃ (r j : Nat),
      Elixir.Localize.Utils.Math.«round_fraction/3» (dec s n e) (.integer p) (.atom m) = .ok (dec s r (-p + j)) ∧
      roundedCoef m s n e p = r * 10 ^ j ∧ ((r = 0 ∧ -p + j = 0) ∨ (0 < r ∧ r % 10 ≠ 0)) := by
  rw [round_fraction_eval]
  by_cases hp : e + p ≤ 6178
  · obtain ⟨c, r, j, h1, h2, h3, h4⟩ := round_reduce_eval s n e p m hm hs hp hp0
    rw [round_eval s n e p m hm hs hp] at h1 ⊢
    have : roundedCoef m s n e p = c := by simpa [dec] using h1
    subst this
    exact ⟨r, j, h2, h3, by simpa using h4⟩
  · rw [round_past s n e p _ (by omega)]
    simp only [bind, Except.bind]
    rcases Nat.eq_zero_or_pos n with rfl | hn
    · refine ⟨0, p.toNat, ?_, by simp [roundedCoef_zero m hm], Or.inl ⟨rfl, by omega⟩⟩
      rw [show -p + (p.toNat : Int) = 0 by omega]
      exact reduce_zero s e
    · obtain ⟨r, j, h1, h2, h3, h4⟩ := reduce_int s n e (by omega)
      obtain ⟨r, rfl⟩ := Int.eq_ofNat_of_zero_le (Int.le_of_lt h4)
      refine ⟨r, j + (e + p).toNat, ?_, ?_, Or.inr ⟨by omega, by omega⟩⟩
      · rw [h1]; congr 2; push_cast; omega
      · unfold roundedCoef
        rw [ite_eq_left (by omega : 0 ≤ e + p), ← h2, Int.pow_add, Int.mul_assoc]

/-- The digits of a `Decimal`, rounded to its fraction digits. -/
theorem decimal_tuple (r : Nat) (e minimum maximum imin imax : Int) (m : String) (strip : Bool) (hm : Seven m)
    (h0 : 0 ≤ minimum) (ordered : minimum ≤ maximum)
    (hmin : 0 ≤ imin) (hmax : 0 ≤ imax) (hle : imax = 0 ∨ imin ≤ imax) :
    ∃ T z : Term,
      (Elixir.Localize.Utils.Math.«fraction_digits/5» (dec 1 r e) (.integer maximum) (.integer minimum)
          (.atom m) (boolAtom strip) >>= fun f =>
        Elixir.Localize.Utils.Digits.«output_tuple/1» (.tuple #[f, .integer 0]) >>=
        fun t => Elixir.Localize.Utils.Digits.«pad_integer/2» t (.integer imin) >>=
        fun t => Elixir.Localize.Utils.Digits.«truncate_integer/2» t (.integer imax)) = .ok T ∧
      «digit_tuple?/8» T (.integer 1) (dec 1 (roundedCoef m 1 r e maximum) (-maximum)) (.integer minimum)
        (.integer maximum) (boolAtom strip) (.integer 0) (.tuple #[.integer imin, .integer imax]) = .ok Term.true ∧
      Rounding.«zero?/1» T = .ok z ∧
      («kept/3» (dec 1 (roundedCoef m 1 r e maximum) (-maximum)) (.integer maximum) (.integer imax) >>=
        fun k => «zero_coefficient?/1» k) = .ok z := by
  obtain ⟨r', j, hround, hcr, reduced⟩ := round_reduce_any 1 r e maximum m hm (Or.inl rfl) (by omega)
  obtain ⟨whole, fraction, padded, digits, htuple, hpad, split, bounds, value, long, hc0, short, last, integral⟩ :=
    padded_facts 1 r' j _ minimum maximum strip (Or.inl rfl) h0 ordered hcr reduced
  have hfd : Elixir.Localize.Utils.Math.«fraction_digits/5» (dec 1 r e) (.integer maximum) (.integer minimum)
      (.atom m) (boolAtom strip) = .ok (.tuple #[Term.list whole, Term.list padded, .integer 1]) := by
    simp [Elixir.Localize.Utils.Math.«fraction_digits/5», hround, htuple, hpad]
  obtain ⟨W, P, rfl, rfl, rfl⟩ : ∃ W P : List Int, whole = W.map .integer ∧ padded = P.map .integer ∧
      digits = W ++ P := by
    refine ⟨digits.take whole.length, digits.drop whole.length, ?_, ?_, (List.take_append_drop _ _).symm⟩
    · rw [List.map_take, ← split]; simp
    · rw [List.map_drop, ← split]; simp
  simp only [List.length_map, List.map_eq_nil_iff] at value long short integral last
  rw [hfd]
  exact written_core W P 0 _ minimum maximum imin imax strip (fun d m => bounds d (List.mem_append_left _ m))
    (fun d m => bounds d (List.mem_append_right _ m)) value long hc0 h0 short last integral hmin hmax hle

/-- The digits of an integer: its own, with a fraction of zeros to the minimum. -/
theorem integer_tuple (r : Nat) (minimum maximum imin imax : Int) (m : String) (strip : Bool)
    (h0 : 0 ≤ minimum) (ordered : minimum ≤ maximum)
    (hmin : 0 ≤ imin) (hmax : 0 ≤ imax) (hle : imax = 0 ∨ imin ≤ imax) :
    ∃ T z : Term,
      (Elixir.Localize.Utils.Math.«fraction_digits/5» (.integer r) (.integer maximum) (.integer minimum)
          (.atom m) (boolAtom strip) >>= fun f =>
        Elixir.Localize.Utils.Digits.«output_tuple/1» (.tuple #[f, .integer 0]) >>=
        fun t => Elixir.Localize.Utils.Digits.«pad_integer/2» t (.integer imin) >>=
        fun t => Elixir.Localize.Utils.Digits.«truncate_integer/2» t (.integer imax)) = .ok T ∧
      «digit_tuple?/8» T (.integer 1) (dec 1 (roundedCoef m 1 r 0 maximum) (-maximum)) (.integer minimum)
        (.integer maximum) (boolAtom strip) (.integer 0) (.tuple #[.integer imin, .integer imax]) = .ok Term.true ∧
      Rounding.«zero?/1» T = .ok z ∧
      («kept/3» (dec 1 (roundedCoef m 1 r 0 maximum) (-maximum)) (.integer maximum) (.integer imax) >>=
        fun k => «zero_coefficient?/1» k) = .ok z := by
  obtain ⟨W, hdig, hval, hb⟩ := integer_digits_any r
  have hge : (compare (r : Int) 0).isGE = true := by rw [isGE_decide]; simp
  have htuple : Elixir.Localize.Utils.Digits.«to_tuple/1» (.integer r) =
      .ok (.tuple #[Term.list (W.map .integer), Term.list [], .integer 1]) := by
    simp only [Elixir.Localize.Utils.Digits.«to_tuple/1»]
    simp [Term.getMapKeys, Lynx.Except.guard, Lynx.Except.andAlso, Erlang.erlang.«is_integer/1»,
      Erlang.erlang.«>=/2», hge, hdig]
  have hpad := math_pad_eval [] minimum strip
  have hfd : ∀ P : List Int, (if strip = true then [] else List.replicate minimum.toNat (Term.integer 0)) =
      P.map Term.integer → Elixir.Localize.Utils.Math.«fraction_digits/5» (.integer r) (.integer maximum)
        (.integer minimum) (.atom m) (boolAtom strip) =
      .ok (.tuple #[Term.list (W.map .integer), Term.list (P.map .integer), .integer 1]) := by
    intro P h
    simp at hpad
    simp [Elixir.Localize.Utils.Math.«fraction_digits/5», Elixir.Localize.Utils.Math.«round_fraction/3»,
      htuple, hpad, h]
  have hc : roundedCoef m 1 r 0 maximum = r * 10 ^ maximum.toNat := by
    unfold roundedCoef
    simp only [Int.zero_add, show 0 ≤ maximum by omega, ↓reduceIte]
  have hc0 := roundedCoef_nonneg m 1 r 0 maximum
  rcases Bool.eq_false_or_eq_true strip with rfl | rfl
  · rw [hfd [] (by simp)]
    exact written_core W [] 0 _ minimum maximum imin imax true hb (by simp)
      (by rw [hc]; simp [hval]) (by simp; omega) hc0 h0 (Or.inr ⟨rfl, rfl⟩) (Or.inl (by simp; omega))
      (Or.inr (Or.inr rfl)) hmin hmax hle
  · rw [hfd (List.replicate minimum.toNat 0) (by simp)]
    exact written_core W (List.replicate minimum.toNat 0) 0 _ minimum maximum imin imax false hb
      (by intro d member; simp [List.mem_replicate] at member; omega)
      (by
        rw [hc, spell_append, spell_zeros, hval, Int.mul_assoc, ← Int.pow_add]
        simp only [List.length_replicate]
        rw [show minimum.toNat + (maximum - (minimum.toNat : Int)).toNat = maximum.toNat by omega])
      (by simp; omega) hc0 h0 (Or.inl (by simp; omega)) (Or.inl (by simp; omega)) (Or.inl rfl) hmin hmax hle

end Elixir.Localize.Utils.DecimalLawsTest
