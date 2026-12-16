module

public import Elixir.Localize.Collation.SortKeyLawsTest

@[expose] public section

/-!
Lemmas for `encoded_keys_compare_by_level/3` in the group "byte order" of
`Localize.Collation.SortKeyLawsTest`. `encode/1` writes the levels as the
words of `joinLevels`, a zero word between levels, each word as its 16
big-endian bits (`encode_bits`, through `word_runs_enc` for each run of
`word_runs/2` and the `Enc` iolist lemmas). Equal-length bit fields compare
as the numbers they hold (`compareLex_decode`), so the bits compare as the
words (`compareLex_flatMap`). A level's groups start with a non-zero word,
so the zero between levels meets a group's first word only where one level
ends before the other (`compareLex_separated`), and the joined words
compare as the levels (`compareLex_joined`). The rest evaluates the law's
helpers on the decoded levels (`grouped_decode`, `compare_levels_eval`,
`byte_order_eval`).
-/

open Lynx Lynx.Term.Bitstring
open Elixir.Localize.Collation.SortKey

namespace Elixir.Localize.Collation.SortKeyLawsTest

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

/-- A level's words in groups of `width`, `left` words still to come in the
current group, each group starting with a non-zero word. -/
def GroupsM (width : Nat) : Nat → List Int → Prop
  | 0, [] => True
  | 0, word :: words => Word word ∧ 0 < word ∧ GroupsM width (width - 1) words
  | left + 1, word :: words => Word word ∧ GroupsM width left words
  | _ + 1, [] => False

def GroupedM : List (List Int) → List Nat → Prop
  | [], [] => True
  | level :: levels, width :: widths => 0 < width ∧ GroupsM width 0 level ∧ GroupedM levels widths
  | _, _ => False

def compareLevelsM : List (List Int) → List (List Int) → Ordering
  | [], [] => .eq
  | [], _ :: _ => .lt
  | _ :: _, [] => .gt
  | left :: lefts, right :: rights =>
    (List.compareLex Ord.compare left right).then (compareLevelsM lefts rights)

theorem groups_words (width left : Nat) (words : List Int) (g : GroupsM width left words) :
    ∀ w ∈ words, Word w := by
  induction words generalizing left with
  | nil => simp
  | cons word words ih =>
    cases left with
    | zero =>
      simp only [GroupsM] at g
      intro w m
      simp only [List.mem_cons] at m
      rcases m with rfl | m
      · exact g.1
      · exact ih _ g.2.2 w m
    | succ left =>
      simp only [GroupsM] at g
      intro w m
      simp only [List.mem_cons] at m
      rcases m with rfl | m
      · exact g.1
      · exact ih _ g.2 w m

/-- The end of a level meets a group's first word, which is not zero, so
the separator decides only once one level runs out. -/
theorem compareLex_separated (width left : Nat) (l r x y : List Int)
    (gl : GroupsM width left l) (gr : GroupsM width left r) :
    List.compareLex Ord.compare (l ++ 0 :: x) (r ++ 0 :: y) =
      (List.compareLex Ord.compare l r).then (List.compareLex Ord.compare x y) := by
  induction l generalizing left r with
  | nil =>
    cases r with
    | nil => simp [List.compareLex_cons_cons, List.compareLex_nil_nil, Ordering.then]
    | cons b r =>
      cases left with
      | zero =>
        simp only [GroupsM] at gr
        have : Ord.compare (0 : Int) b = .lt := by
          simp only [compare, compareOfLessAndEq]; simp [gr.2.1]
        simp [List.compareLex_cons_cons, List.compareLex_nil_cons, this, Ordering.then]
      | succ => simp [GroupsM] at gl
  | cons a l ih =>
    cases r with
    | nil =>
      cases left with
      | zero =>
        simp only [GroupsM] at gl
        have : Ord.compare a (0 : Int) = .gt := by
          simp only [compare, compareOfLessAndEq]
          simp [show ¬ a < 0 by omega, show a ≠ 0 by omega]
        simp [List.compareLex_cons_cons, List.compareLex_cons_nil, this, Ordering.then]
      | succ => simp [GroupsM] at gr
    | cons b r =>
      simp only [List.cons_append, List.compareLex_cons_cons, Ordering.then_assoc]
      cases left with
      | zero =>
        simp only [GroupsM] at gl gr
        rw [ih _ r gl.2.2 gr.2.2]
      | succ left =>
        simp only [GroupsM] at gl gr
        rw [ih _ r gl.2 gr.2]

theorem joined_words (levels : List (List Int)) (widths : List Nat) (g : GroupedM levels widths) :
    ∀ w ∈ joinLevels levels, Word w := by
  induction levels generalizing widths with
  | nil => simp [joinLevels]
  | cons level levels ih =>
    cases widths with
    | nil => simp [GroupedM] at g
    | cons width widths =>
      simp only [GroupedM] at g
      have hl := groups_words _ _ _ g.2.1
      cases levels with
      | nil => simpa [joinLevels] using hl
      | cons next rest =>
        have hr := ih widths g.2.2
        intro w m
        simp only [joinLevels, List.mem_append, List.mem_cons] at m hr
        rcases m with m | rfl | m
        · exact hl w m
        · exact ⟨by omega, by omega⟩
        · exact hr w m

theorem compareLex_joined (lefts rights : List (List Int)) (widths : List Nat)
    (gl : GroupedM lefts widths) (gr : GroupedM rights widths) :
    List.compareLex Ord.compare (joinLevels lefts) (joinLevels rights) = compareLevelsM lefts rights := by
  induction widths generalizing lefts rights with
  | nil =>
    cases lefts <;> cases rights <;> simp_all [GroupedM, joinLevels, compareLevelsM, List.compareLex_nil_nil]
  | cons width widths ih =>
    cases lefts with
    | nil => simp [GroupedM] at gl
    | cons l lefts =>
      cases rights with
      | nil => simp [GroupedM] at gr
      | cons r rights =>
        simp only [GroupedM] at gl gr
        cases widths with
        | nil =>
          cases lefts <;> cases rights <;> simp_all [GroupedM]
          simp [joinLevels, compareLevelsM, Ordering.then_eq]
        | cons width' widths' =>
          cases lefts with
          | nil => simp [GroupedM] at gl
          | cons l' lefts' =>
            cases rights with
            | nil => simp [GroupedM] at gr
            | cons r' rights' =>
              simp only [joinLevels, compareLevelsM]
              rw [compareLex_separated _ _ _ _ _ _ gl.2.1 gr.2.1, ih _ _ gl.2.2 gr.2.2]
              simp only [compareLevelsM]

def intList : List Int → Term
  | [] => .nil
  | word :: words => .cons (.integer word) (intList words)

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

def orderAtom : Ordering → Term
  | .lt => .atom "lt"
  | .eq => .atom "eq"
  | .gt => .atom "gt"

theorem compare_words_eval (l r : List Int) :
    «compare_words/2» (intList l) (intList r) = .ok (orderAtom (List.compareLex Ord.compare l r)) := by
  induction l generalizing r with
  | nil =>
    cases r <;> rw [«compare_words/2».eq_def] <;>
      simp [intList, orderAtom, List.compareLex_nil_nil, List.compareLex_nil_cons]
  | cons a l ih =>
    cases r with
    | nil =>
      rw [«compare_words/2».eq_def]
      simp [intList, orderAtom, List.compareLex_cons_nil]
    | cons b r =>
      rw [«compare_words/2».eq_def]
      simp only [intList]
      by_cases lt : a < b
      · simp [Erlang.erlang.«</2», Int.compare_eq_lt.mpr lt, List.compareLex_cons_cons,
          orderAtom, Ordering.then]
      · by_cases gt : b < a
        · simp [Erlang.erlang.«</2», Erlang.erlang.«>/2», Int.compare_eq_gt.mpr gt,
            List.compareLex_cons_cons, orderAtom, Ordering.then]
        · have e : a = b := by omega
          subst e
          simp [Erlang.erlang.«</2», Erlang.erlang.«>/2», List.compareLex_cons_cons, ih]

theorem lt_eq : Erlang.erlang.«==/2» (.atom "lt") (.atom "eq") = .ok Term.false := rfl
theorem gt_eq : Erlang.erlang.«==/2» (.atom "gt") (.atom "eq") = .ok Term.false := rfl
theorem eq_eq : Erlang.erlang.«==/2» (.atom "eq") (.atom "eq") = .ok Term.true := rfl

theorem compare_levels_eval (lefts rights : List (List Int)) :
    «compare_levels/2» (levelsTerm lefts) (levelsTerm rights) = .ok (orderAtom (compareLevelsM lefts rights)) := by
  induction lefts generalizing rights with
  | nil =>
    cases rights <;> rw [«compare_levels/2».eq_def] <;> simp [levelsTerm, orderAtom, compareLevelsM]
  | cons l lefts ih =>
    cases rights with
    | nil =>
      rw [«compare_levels/2».eq_def]
      simp [levelsTerm, orderAtom, compareLevelsM]
    | cons r rights =>
      rw [«compare_levels/2».eq_def]
      simp only [levelsTerm, compare_words_eval, compareLevelsM]
      cases h : List.compareLex Ord.compare l r <;>
        simp [ih, Ordering.then, orderAtom, lt_eq, gt_eq, Term.true, Term.false]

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

theorem andAlso_true {x y : Except Exception Term} {badbool : Bool}
    (h : Lynx.Except.andAlso x y badbool = .ok (.atom "true")) :
    x = .ok (.atom "true") ∧ y = .ok (.atom "true") := by
  rw [Lynx.Except.andAlso_eq] at h
  cases x with
  | error => simp at h
  | ok v =>
    simp only [Lynx.Except.ok_bind] at h
    split at h <;> simp_all

theorem word_decode (w : Term) (h : «word?/1» w = .ok (.atom "true")) : ∃ x, w = .integer x ∧ Word x := by
  simp only [«word?/1»] at h
  obtain ⟨h1, h3⟩ := andAlso_true h
  obtain ⟨h1, h2⟩ := andAlso_true h1
  obtain ⟨x, rfl⟩ : ∃ x, w = .integer x := by
    cases w <;> simp [Erlang.erlang.«is_integer/1»] at h1
    exact ⟨_, rfl⟩
  refine ⟨x, rfl, ?_⟩
  simp [Erlang.erlang.«>=/2», Erlang.erlang.«=</2»] at h2 h3
  rw [Int.compare_eq_lt] at h2
  rw [Int.compare_eq_gt] at h3
  exact ⟨by omega, by omega⟩

theorem groups_decode (g : Int) (hg : 0 < g) (words : Term) (k : Int) (hk : 0 ≤ k)
    (h : «groups?/3» words (.integer g) (.integer k) = .ok (.atom "true")) :
    ∃ l, words = intList l ∧ GroupsM g.toNat k.toNat l := by
  rw [«groups?/3».eq_def] at h
  cases words
  case nil =>
    by_cases k0 : k = 0
    · subst k0
      exact ⟨[], rfl, by simp [GroupsM]⟩
    · simp [k0] at h
  case cons w ws =>
    by_cases k0 : k = 0
    · subst k0
      simp at h
      obtain ⟨⟨hw, hpos⟩, hr⟩ := h
      obtain ⟨x, rfl, wx⟩ := word_decode w hw
      obtain ⟨l, rfl, gl⟩ := groups_decode g hg ws (g - 1) (by omega) hr
      refine ⟨x :: l, rfl, ?_⟩
      simp [Erlang.erlang.«>/2»] at hpos
      rw [Int.compare_eq_gt] at hpos
      rw [show (g - 1).toNat = g.toNat - 1 by omega] at gl
      simp only [GroupsM, Int.toNat_zero]
      exact ⟨wx, hpos, gl⟩
    · have kpos : 0 < k := by omega
      simp [k0, kpos] at h
      obtain ⟨hw, hr⟩ := h
      obtain ⟨x, rfl, wx⟩ := word_decode w hw
      obtain ⟨l, rfl, gl⟩ := groups_decode g hg ws (k - 1) (by omega) hr
      refine ⟨x :: l, rfl, ?_⟩
      rw [show k.toNat = (k - 1).toNat + 1 by omega]
      exact ⟨wx, gl⟩
  all_goals simp at h

/-- The widths a list of integer terms holds. -/
def widthsOf : Term → List Nat
  | .cons (.integer width) rest => width.toNat :: widthsOf rest
  | _ => []

theorem grouped_decode (levels widths : Term)
    (h : «grouped?/2» levels widths = .ok (.atom "true")) :
    ∃ ls, levels = levelsTerm ls ∧ GroupedM ls (widthsOf widths) := by
  rw [«grouped?/2».eq_def] at h
  cases levels <;> cases widths
  case nil.nil => exact ⟨[], rfl, by simp [widthsOf, GroupedM]⟩
  case cons.cons level levels width widths =>
    simp at h
    obtain ⟨⟨⟨hi, hpos⟩, hl⟩, hr⟩ := h
    obtain ⟨g, rfl⟩ : ∃ g, width = .integer g := by
      cases width <;> simp [Erlang.erlang.«is_integer/1»] at hi
      exact ⟨_, rfl⟩
    simp [Erlang.erlang.«>/2»] at hpos
    rw [Int.compare_eq_gt] at hpos
    obtain ⟨l, rfl, gl⟩ := groups_decode g hpos level 0 (Int.le_refl 0) hl
    obtain ⟨ls, rfl, gls⟩ := grouped_decode levels widths hr
    exact ⟨l :: ls, rfl, by simp only [widthsOf, GroupedM]; exact ⟨by omega, gl, gls⟩⟩
  all_goals simp at h

theorem order_same (o : Ordering) : Erlang.erlang.«==/2» (orderAtom o) (orderAtom o) = .ok Term.true := by
  cases o <;> rfl

/-- Comparing two encoded keys as binaries orders them as their levels compare. -/
theorem keys_compare_holds (left right widths : Term)
    (requires : «encoded_keys_compare_by_level:requires/3» left right widths = .ok Term.true) :
    «encoded_keys_compare_by_level:ensures/3» left right widths = .ok Term.true := by
  simp [«encoded_keys_compare_by_level:requires/3», Term.true] at requires
  obtain ⟨hl, hr⟩ := requires
  obtain ⟨ls, rfl, gl⟩ := grouped_decode left widths hl
  obtain ⟨rs, rfl, gr⟩ := grouped_decode right widths hr
  obtain ⟨a, ha, bits_a⟩ := encode_bits ls
  obtain ⟨b, hb, bits_b⟩ := encode_bits rs
  simp only [«encoded_keys_compare_by_level:ensures/3», ha, hb, Lynx.Except.ok_bind, byte_order_eval,
    compare_levels_eval]
  rw [bits_a, bits_b, compareLex_flatMap _ _ (joined_words ls _ gl) (joined_words rs _ gr),
    compareLex_joined ls rs _ gl gr]
  exact order_same _

end Elixir.Localize.Collation.SortKeyLawsTest
