module

public import NumericLemmas

@[expose] public section

/-!
What `SortKey.encode/1` writes, for `numeric_keys_compare_by_value/4` in the
group "digit runs" of `Localize.Collation.NumericLawsTest`: the bits of the
words of `joinLevels` (`encode_bits`), which compare as the words do
(`compareLex_flatMap`), and `byte_order/2` as the comparison of those bits.
Copied from `sort_key_lemmas/SortKeyLemmas.lean`, since a postlude cannot
import another law module's.
-/

open Lynx Lynx.Term.Bitstring
open Elixir.Localize.Collation.SortKey

namespace Elixir.Localize.Collation.NumericLawsTest

def bitValue (bit : Bool) : Nat := if bit then 1 else 0

theorem decode_fold (bits : List Bool) (init : Nat) :
    bits.foldl (fun value bit => value * 2 + bitValue bit) init =
      init * 2 ^ bits.length + bits.foldl (fun value bit => value * 2 + bitValue bit) 0 := by
  induction bits generalizing init with
  | nil => simp
  | cons bit bits ih =>
    simp only [List.foldl_cons, List.length_cons]
    rw [ih, ih (0 * 2 + bitValue bit)]
    simp [Nat.pow_succ]
    rw [Nat.add_mul, Nat.mul_assoc, Nat.mul_comm 2]
    omega

def decode (bits : List Bool) : Nat := bits.foldl (fun value bit => value * 2 + bitValue bit) 0

theorem decode_cons (bit : Bool) (bits : List Bool) :
    decode (bit :: bits) = bitValue bit * 2 ^ bits.length + decode bits := by
  simp only [decode, List.foldl_cons]
  rw [decode_fold]
  simp

theorem decode_lt (bits : List Bool) : decode bits < 2 ^ bits.length := by
  induction bits with
  | nil => simp [decode]
  | cons bit bits ih =>
    rw [decode_cons, List.length_cons, Nat.pow_succ]
    cases bit <;> simp [bitValue] <;> omega

/-- Equal-length big-endian bit fields compare as the numbers they hold. -/
theorem compareLex_decode (p q : List Bool) (same : p.length = q.length) :
    List.compareLex Ord.compare p q = Ord.compare (decode p) (decode q) := by
  induction p generalizing q with
  | nil =>
    cases q with
    | nil => simp [decode]
    | cons => simp at same
  | cons x p ih =>
    cases q with
    | nil => simp at same
    | cons y q =>
      simp only [List.length_cons, Nat.add_right_cancel_iff] at same
      rw [List.compareLex_cons_cons, ih q same, decode_cons, decode_cons, same]
      have hp := decode_lt p
      have hq := decode_lt q
      rw [same] at hp
      generalize decode p = dp at *
      generalize decode q = dq at *
      generalize 2 ^ q.length = m at *
      cases x <;> cases y <;> simp [bitValue, Ordering.then]
      · exact ((Nat.compare_eq_lt).mpr (by omega)).symm
      · exact ((Nat.compare_eq_gt).mpr (by omega)).symm
      · simp only [compare, compareOfLessAndEq]
        by_cases h : dp < dq
        · simp [h]
        · by_cases e : dp = dq
          · simp [e]
          · simp [h, e]

theorem decodeInteger_eq (bits : List Bool) : decodeInteger bits false = decode bits := by
  simp [decodeInteger, decode, bitValue]

/-- A 16-bit word as `<<word::16>>` writes it. -/
def enc (word : Int) : List Bool := integerBits word 16 false

def Word (word : Int) : Prop := 0 ≤ word ∧ word ≤ 65535

theorem decode_enc (word : Int) (w : Word word) : decode (enc word) = word.toNat := by
  have h : word = ((word.toNat : Nat) : Int) := by have := w.1; omega
  rw [← decodeInteger_eq, enc, h, decodeInteger_integerBits]
  simp only [Int.toNat_natCast]
  apply Nat.mod_eq_of_lt
  have := w.2
  omega

theorem compareLex_enc (a b : Int) (wa : Word a) (wb : Word b) :
    List.compareLex Ord.compare (enc a) (enc b) = Ord.compare a b := by
  rw [compareLex_decode _ _ (by simp [enc]), decode_enc a wa, decode_enc b wb]
  have := wa.1
  have := wb.1
  simp only [compare, compareOfLessAndEq]
  by_cases h : a < b
  · simp [h, show a.toNat < b.toNat by omega]
  · by_cases e : a = b
    · simp [e]
    · simp [h, e, show ¬ a.toNat < b.toNat by omega, show a.toNat ≠ b.toNat by omega]

theorem compareLex_append {α} [Ord α] (p q x y : List α) (same : p.length = q.length) :
    List.compareLex Ord.compare (p ++ x) (q ++ y) =
      (List.compareLex Ord.compare p q).then (List.compareLex Ord.compare x y) := by
  induction p generalizing q with
  | nil =>
    cases q with
    | nil => simp [List.compareLex_nil_nil]
    | cons => simp at same
  | cons a p ih =>
    cases q with
    | nil => simp at same
    | cons b q =>
      simp only [List.length_cons, Nat.add_right_cancel_iff] at same
      simp only [List.cons_append, List.compareLex_cons_cons, ih q same, Ordering.then_assoc]

/-- Words written out as bits compare as the lists of words. -/
theorem compareLex_flatMap (xs ys : List Int) (wx : ∀ w ∈ xs, Word w) (wy : ∀ w ∈ ys, Word w) :
    List.compareLex Ord.compare (xs.flatMap enc) (ys.flatMap enc) = List.compareLex Ord.compare xs ys := by
  induction xs generalizing ys with
  | nil =>
    cases ys with
    | nil => simp [List.compareLex_nil_nil]
    | cons y ys =>
      have : enc y ≠ [] := by simp [enc, integerBits]
      obtain ⟨b, bs, hb⟩ := List.exists_cons_of_ne_nil this
      simp [List.flatMap_cons, hb, List.compareLex_nil_cons]
  | cons x xs ih =>
    cases ys with
    | nil =>
      have : enc x ≠ [] := by simp [enc, integerBits]
      obtain ⟨b, bs, hb⟩ := List.exists_cons_of_ne_nil this
      simp [List.flatMap_cons, hb, List.compareLex_cons_nil]
    | cons y ys =>
      simp only [List.flatMap_cons]
      rw [compareLex_append _ _ _ _ (by simp [enc]),
        compareLex_enc x y (wx x (by simp)) (wy y (by simp)),
        ih ys (fun w m => wx w (by simp [m])) (fun w m => wy w (by simp [m])),
        List.compareLex_cons_cons]

/-- The words of a key: the levels with the word 0 between them. -/
def joinLevels : List (List Int) → List Int
  | [] => []
  | [level] => level
  | level :: levels => level ++ 0 :: joinLevels levels

def levelsTerm : List (List Int) → Term
  | [] => .nil
  | level :: levels => .cons (intList level) (levelsTerm levels)

/-- `t` is an iolist that `iolist_to_binary/1` joins into a binary with `bits`. -/
def Enc (t : Term) (bits : List Bool) : Prop :=
  ∃ bytes : ByteArray, Erlang.erlang.«iolist_to_binary/1» t =
    .ok (.bitstring bytes 0 (valid_aligned bytes)) ∧ toBits bytes 0 = bits

theorem bitstring_zero (bytes : ByteArray) (last : Fin 8) (valid : Valid bytes last) (h : last = 0) :
    Term.bitstring bytes last valid = .bitstring bytes 0 (valid_aligned bytes) := by
  subst h; rfl

theorem ofBits_aligned (bits : List Bool) (h : bits.length % 8 = 0) :
    ofBits bits = .bitstring (pack bits) 0 (valid_aligned _) := by
  simp only [ofBits]
  exact bitstring_zero _ _ _ (Fin.ext h)

theorem toBits_pack (bits : List Bool) (h : bits.length % 8 = 0) : toBits (pack bits) 0 = bits := by
  have := pack_toBits bits
  rwa [show (⟨bits.length % 8, Nat.mod_lt _ (by decide)⟩ : Fin 8) = 0 from Fin.ext h] at this

theorem toBits_append (a b : ByteArray) : toBits (a ++ b) 0 = toBits a 0 ++ toBits b 0 := by
  have h := append_eq_bitwise (.bitstring a 0 (valid_aligned a)) (.bitstring b 0 (valid_aligned b))
  simp only [append, and_self, ↓reduceIte, Except.ok.injEq] at h
  have := ofBits_toBits (toBits a 0 ++ toBits b 0)
  rw [← h] at this
  exact this

theorem enc_nil : Enc .nil [] := by
  refine ⟨_, Erlang.erlang.iolist_to_binary_nil, ?_⟩
  rfl

theorem enc_cons (bits : List Bool) (t : Term) (rest : List Bool) (h : bits.length % 8 = 0)
    (e : Enc t rest) : Enc (.cons (ofBits bits) t) (bits ++ rest) := by
  obtain ⟨bytes, hb, hbits⟩ := e
  rw [ofBits_aligned bits h]
  refine ⟨pack bits ++ bytes,
    Erlang.erlang.iolist_to_binary_join _ _ _ _ (Erlang.erlang.iolist_to_binary_binary _) hb, ?_⟩
  rw [toBits_append, toBits_pack bits h, hbits]

theorem enc_separator (t : Term) (rest : List Bool) (e : Enc t rest) :
    Enc (.cons (.bitstring ⟨#[0, 0]⟩ 0 (valid_aligned _)) t) (enc 0 ++ rest) := by
  have : (.bitstring ⟨#[0, 0]⟩ 0 (valid_aligned _) : Term) = ofBits (enc 0) := by
    rw [ofBits_aligned _ (by simp [enc])]
    congr 1
  rw [this]
  exact enc_cons _ _ _ (by simp [enc]) e

@[simp] theorem segment (word : Int) :
    integerSegment (.integer word) (.integer 16) 1 false = .ok (ofBits (enc word)) := by
  simp [integerSegment, enc]

set_option hygiene false in
/-- One clause of `word_runs/2`: `head` written as a run, `tail` by induction. -/
local macro "run_step " tail:term ", " head:term : tactic => `(tactic| (
  obtain ⟨runs, hr, er⟩ := ih $tail (by simp at len ⊢ <;> omega) t rest e
  exact ⟨.cons (ofBits (List.flatMap enc $head)) runs, by
      rw [«word_runs/2».eq_def]
      simp [intList] at hr ⊢ <;> simp [hr, bind, Except.bind, append_bits],
    by simpa [List.append_assoc] using
      enc_cons (List.flatMap enc $head) _ _ (by simp [enc]) er⟩))

theorem word_runs_enc (n : Nat) : ∀ (words : List Int), words.length ≤ n → ∀ t rest, Enc t rest →
    ∃ runs, «word_runs/2» (intList words) t = .ok runs ∧ Enc runs (words.flatMap enc ++ rest) := by
  induction n with
  | zero =>
    intro words len t rest e
    cases words with
    | nil =>
      refine ⟨t, ?_, by simpa using e⟩
      rw [«word_runs/2».eq_def]
      simp [intList]
    | cons => simp at len
  | succ n ih =>
    intro words len t rest e
    rcases words with _ | ⟨a, _ | ⟨b, _ | ⟨c, _ | ⟨d, rest4⟩⟩⟩⟩
    · refine ⟨t, ?_, by simpa using e⟩
      rw [«word_runs/2».eq_def]
      simp [intList]
    · run_step [], [a]
    · run_step [b], [a]
    · run_step [b, c], [a]
    · rcases rest4 with _ | ⟨e', _ | ⟨f, _ | ⟨g, _ | ⟨h, rest8⟩⟩⟩⟩
      · run_step [], [a, b, c, d]
      · run_step [e'], [a, b, c, d]
      · run_step [e', f], [a, b, c, d]
      · run_step [e', f, g], [a, b, c, d]
      · run_step rest8, [a, b, c, d, e', f, g, h]

theorem level_runs_enc (levels : List (List Int)) :
    ∃ runs, «level_runs/1» (levelsTerm levels) = .ok runs ∧
      Enc runs ((joinLevels levels).flatMap enc) := by
  induction levels with
  | nil =>
    refine ⟨.nil, ?_, enc_nil⟩
    rw [«level_runs/1».eq_def]
    simp [levelsTerm]
  | cons level levels ih =>
    cases levels with
    | nil =>
      obtain ⟨runs, hr, er⟩ := word_runs_enc _ level (Nat.le_refl _) .nil [] enc_nil
      refine ⟨runs, ?_, by simpa [joinLevels] using er⟩
      rw [«level_runs/1».eq_def]
      simpa [levelsTerm] using hr
    | cons next rest =>
      obtain ⟨tail, ht, et⟩ := ih
      obtain ⟨runs, hr, er⟩ := word_runs_enc _ level (Nat.le_refl _) _ _ (enc_separator _ _ et)
      refine ⟨runs, ?_, by simpa [joinLevels] using er⟩
      rw [«level_runs/1».eq_def]
      simp only [levelsTerm] at ht ⊢
      simp [ht, hr]

theorem encode_bits (levels : List (List Int)) :
    ∃ bytes : ByteArray, «encode/1» (levelsTerm levels) = .ok (.bitstring bytes 0 (valid_aligned bytes)) ∧
      toBits bytes 0 = (joinLevels levels).flatMap enc := by
  obtain ⟨runs, hr, bytes, hb, hbits⟩ := level_runs_enc levels
  exact ⟨bytes, by simp [«encode/1», hr, hb], hbits⟩

theorem bitstring_compare (a b : ByteArray) :
    Term.compare (Term.fuel (.bitstring a 0 (valid_aligned a)) (.bitstring b 0 (valid_aligned b)))
      (.bitstring a 0 (valid_aligned a)) (.bitstring b 0 (valid_aligned b)) =
      List.compareLex Ord.compare (toBits a 0) (toBits b 0) := by
  rw [Term.compare_step]
  simp [Term.Compare.compareStep]

theorem byte_order_eval (a b : ByteArray) :
    «byte_order/2» (.bitstring a 0 (valid_aligned a)) (.bitstring b 0 (valid_aligned b)) =
      .ok (orderAtom (List.compareLex Ord.compare (toBits a 0) (toBits b 0))) := by
  simp only [«byte_order/2», Erlang.erlang.«</2», Erlang.erlang.«>/2», bitstring_compare]
  cases List.compareLex Ord.compare (toBits a 0) (toBits b 0) <;> simp [orderAtom]

end Elixir.Localize.Collation.NumericLawsTest
