module

public import Elixir.Localize.Unit.MixedLawsTest

@[expose] public section

/-!
Lemmas for the group "mixed carry" of `Localize.Unit.MixedLawsTest`. `fills?/3` compares a number's magnitude in the base unit with the unit above it by cross-multiplication (`fills_model`), `add_lands` takes one carry step, and `carry_one_lands` follows the units down the list: the carry out of a whole number is zero, and it has landed, or is the one, and every whole number from it down is zero. The unit, `Decimal` and power lemmas are copies of those in `mixed_split_lemmas` and in `Localize.Unit.ExactLawsTest`'s `decimal_ratio_lemmas`, which a postlude cannot import.
-/

open Lynx

namespace Elixir.Localize.Unit.MixedLawsTest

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

theorem pow_ten (k : Nat) :
    Elixir.Integer.«pow/2» (.integer 10) (.integer k) = .ok (.integer ((10 : Int) ^ k)) := by
  have hpow := integer_pow_eval k 10 1
  have hk : (if k = 0 then (1 : Int) else 1 * 10 ^ k) = 10 ^ k := by split <;> simp_all
  rw [hk] at hpow
  have hnlt : ¬ compare (k : Int) 0 = .lt := fun h => by have := Int.compare_eq_lt.mp h; omega
  have hge : (compare (k : Int) 0).isGE = true := by rw [isGE_decide]; simp
  simp [Elixir.Integer.«pow/2», Elixir.Kernel.«**/2», Lynx.Except.andAlso, Erlang.erlang.«is_integer/1»,
    Erlang.erlang.«>=/2», Erlang.erlang.«</2», hge, hnlt, hpow]

def decimalMap (s c e : Int) : Term :=
  .map [(.atom "__struct__", .atom "Elixir.Decimal"), (.atom "sign", .integer s),
    (.atom "coef", .integer c), (.atom "exp", .integer e)]

theorem decimal_new_eval (s c e : Int) (hs : s = 1 ∨ s = -1) (hc : 0 ≤ c) :
    Elixir.Decimal.«new/3» (.integer s) (.integer c) (.integer e) = .ok (decimalMap s c e) := by
  rcases hs with rfl | rfl <;>
    simp [Elixir.Decimal.«new/3», decimalMap, Lynx.Except.guard, Lynx.Except.tryWith, Lynx.Except.andAlso,
      Lynx.Except.orElse, Lynx.Term.isMember, Erlang.erlang.«is_integer/1», isGE_decide, hc]

theorem from_number_decimal (s c e : Int) (lo : -20000 ≤ e) (hi : e ≤ 20000) :
    Elixir.Localize.Unit.Conversion.Exact.«from_number/1» (decimalMap s c e) =
      .ok (.tuple #[.atom "ok",
        if c = 0 then .tuple #[.integer 0, .integer 1]
        else if e < 0 then .tuple #[.integer (s * c), .integer ((10 : Int) ^ (-e).toNat)]
        else .tuple #[.integer (s * c * (10 : Int) ^ e.toNat), .integer 1]]) := by
  rw [Elixir.Localize.Unit.Conversion.Exact.«from_number/1».eq_def]
  simp only [decimalMap, Lynx.Term.getMapKeys]
  by_cases c0 : c = 0
  · subst c0; simp
  · have notBig : ¬ (20000 : Int) < (e.natAbs : Int) := by omega
    have pe : ∀ k : Int, 0 ≤ k → Integer.«pow/2» (Term.integer 10) (Term.integer k) = .ok (.integer ((10 : Int) ^ k.toNat)) := by
      intro k hk
      have := pow_ten k.toNat
      rwa [Int.toNat_of_nonneg hk] at this
    have ng : ¬ compare ((e.natAbs : Nat) : Int) 20000 = Ordering.gt := by rw [Int.compare_eq_gt]; omega
    by_cases neg : e < 0
    · simp [c0, Erlang.erlang.«abs/1», Erlang.erlang.«>/2», ng, Except.tryWith, neg, pe (-e) (by omega)]
    · simp [c0, Erlang.erlang.«abs/1», Erlang.erlang.«>/2», ng, Except.tryWith, neg, pe e (by omega)]

/-- `fills?/3` compares the number's magnitude, in the base unit, with the unit above. -/

theorem fills_model (t : Term) (p q fn fd an ad : Int)
    (h : Elixir.Localize.Unit.Conversion.Exact.«from_number/1» t = .ok (.tuple #[.atom "ok", .tuple #[.integer p, .integer q]])) :
    Elixir.Localize.Unit.Conversion.Mixed.«fills?/3» t (.tuple #[.integer fn, .integer fd]) (.tuple #[.integer an, .integer ad]) =
      .ok (if (p.natAbs : Int) * fn * ad < an * (q * fd) then .atom "false" else .atom "true") := by
  simp only [Elixir.Localize.Unit.Conversion.Mixed.«fills?/3», h, bind, Except.bind, Erlang.erlang.«abs/1»,
    Elixir.Localize.Unit.Conversion.Exact.«multiply/2», Erlang.erlang.«*/2_integers», pure, Except.pure]
  rw [Elixir.Localize.Unit.Conversion.Exact.«compare/2»]
  by_cases h1 : (p.natAbs : Int) * fn * ad < an * (q * fd)
  · simp [Erlang.erlang.«</2», h1, Int.compare_eq_lt.mpr h1, Erlang.erlang.«/=/2», Erlang.erlang.«==/2», Lynx.Term.equal]
  · have n1 : ¬ compare ((p.natAbs : Int) * fn * ad) (an * (q * fd)) = .lt := by rw [Int.compare_eq_lt]; exact h1
    by_cases h2 : an * (q * fd) < (p.natAbs : Int) * fn * ad
    · simp [Erlang.erlang.«</2», h1, h2, n1, Ordering.isLT_iff_eq_lt, Ordering.isGT_iff_eq_gt,
        Int.compare_eq_gt.mpr h2, Erlang.erlang.«/=/2»]
    · have n2 : ¬ compare ((p.natAbs : Int) * fn * ad) (an * (q * fd)) = .gt := by rw [Int.compare_eq_gt]; exact h2
      simp [Erlang.erlang.«</2», h1, h2, n1, n2, Ordering.isLT_iff_eq_lt, Ordering.isGT_iff_eq_gt, Erlang.erlang.«/=/2»]

theorem from_number_integer (m : Int) :
    Elixir.Localize.Unit.Conversion.Exact.«from_number/1» (.integer m) =
      .ok (.tuple #[.atom "ok", .tuple #[.integer m, .integer 1]]) := by
  rw [Elixir.Localize.Unit.Conversion.Exact.«from_number/1».eq_def]
  simp

theorem aligned_facts (ws u rest : Term) (h : «aligned?/2» ws (.cons u rest) = .ok (.atom "true")) :
    (ws = .nil ∧ rest = .nil) ∨ ∃ w ws', ws = .cons (.integer w) ws' ∧ «aligned?/2» ws' rest = .ok (.atom "true") := by
  cases ws <;> try simp [«aligned?/2»] at h
  case nil => cases rest <;> simp [«aligned?/2»] at h ⊢
  case cons w ws' =>
    cases w <;> simp [«aligned?/2»] at h ⊢
    exact ⟨_, _, ⟨rfl, rfl⟩, h⟩

theorem add_carry_nil (w one : Int) (f : Term) (h1 : one ≠ 0) :
    Elixir.Localize.Unit.Conversion.Mixed.«add_carry/4» (.integer w) (.integer one) f (.atom "nil") =
      .ok (.tuple #[.integer (w + one), .integer 0]) := by
  rw [Elixir.Localize.Unit.Conversion.Mixed.«add_carry/4».eq_def]
  simp [h1]

theorem add_carry_zero (w : Int) (f above : Term) :
    Elixir.Localize.Unit.Conversion.Mixed.«add_carry/4» (.integer w) (.integer 0) f above =
      .ok (.tuple #[.integer w, .integer 0]) := by
  rw [Elixir.Localize.Unit.Conversion.Mixed.«add_carry/4».eq_def]
  simp

theorem add_carry_above (w one fn fd an ad : Int) (h1 : one ≠ 0) :
    Elixir.Localize.Unit.Conversion.Mixed.«add_carry/4» (.integer w) (.integer one) (.tuple #[.integer fn, .integer fd])
        (.tuple #[.integer an, .integer ad]) =
      .ok (if ((w + one).natAbs : Int) * fn * ad < an * fd then .tuple #[.integer (w + one), .integer 0]
        else .tuple #[.integer 0, .integer one]) := by
  rw [Elixir.Localize.Unit.Conversion.Mixed.«add_carry/4».eq_def]
  have hf := fills_model (.integer (w + one)) (w + one) 1 fn fd an ad (from_number_integer (w + one))
  by_cases c : ((w + one).natAbs : Int) * fn * ad < an * fd
  · simp at hf
    simp [h1, hf, c, Lynx.Except.guard, Lynx.Term.isMember]
  · simp at hf
    simp [h1, hf, c, Lynx.Except.guard, Lynx.Term.isMember]

theorem landed_same (w : Int) (ws cs u rest above one f : Term)
    (gf : Term.getMapKeys [.atom "factor"] u = [f]) :
    «landed?/5» (.cons (.integer w) ws) (.cons (.integer w) cs) (.cons u rest) above one =
      «landed?/5» ws cs rest f one := by
  conv => lhs; rw [«landed?/5».eq_def]
  simp [gf, Lynx.Except.guard]

theorem landed_up (w one : Int) (h1 : one ≠ 0) (ws cs u rest above f : Term)
    (gf : Term.getMapKeys [.atom "factor"] u = [f]) :
    «landed?/5» (.cons (.integer w) ws) (.cons (.integer (w + one)) cs) (.cons u rest) above (.integer one) =
      Lynx.Except.andAlso («under?/3» (.integer (w + one)) f above) («zeroed?/5» ws cs rest f (.integer one)) true := by
  conv => lhs; rw [«landed?/5».eq_def]
  have ne : ¬ w + one = w := by omega
  simp [gf, Lynx.Except.guard, Except.tryWith, ne]

theorem zeroed_last (ul above one : Term) : «zeroed?/5» .nil .nil (.cons ul .nil) above one = .ok (.atom "true") := by
  rw [«zeroed?/5».eq_def]
  rfl

theorem zeroed_step (w one fn fd an ad : Int) (ws cs u rest : Term)
    (gf : Term.getMapKeys [.atom "factor"] u = [.tuple #[.integer fn, .integer fd]]) :
    «zeroed?/5» (.cons (.integer w) ws) (.cons (.integer 0) cs) (.cons u rest) (.tuple #[.integer an, .integer ad])
        (.integer one) =
      if ((w + one).natAbs : Int) * fn * ad < an * fd then .ok (.atom "false")
      else «zeroed?/5» ws cs rest (.tuple #[.integer fn, .integer fd]) (.integer one) := by
  conv => lhs; rw [«zeroed?/5».eq_def]
  by_cases c : ((w + one).natAbs : Int) * fn * ad < an * fd
  · have : ¬ an * fd ≤ ((w + one).natAbs : Int) * fn * ad := by omega
    simp [gf, c, Erlang.erlang.«abs/1», isGE_decide, Lynx.Except.andAlso, this]
  · have : an * fd ≤ ((w + one).natAbs : Int) * fn * ad := by omega
    simp [gf, c, Erlang.erlang.«abs/1», isGE_decide, Lynx.Except.andAlso, this]

theorem under_nil (n f : Term) : «under?/3» n f (.atom "nil") = .ok (.atom "true") := by
  simp [«under?/3»]

theorem under_above (n fn fd an ad : Int) :
    «under?/3» (.integer n) (.tuple #[.integer fn, .integer fd]) (.tuple #[.integer an, .integer ad]) =
      .ok (if (n.natAbs : Int) * fn * ad < an * fd then .atom "true" else .atom "false") := by
  by_cases c : (n.natAbs : Int) * fn * ad < an * fd
  · simp [«under?/3», c, Erlang.erlang.«abs/1», Erlang.erlang.«</2», Int.compare_eq_lt.mpr c]
  · have : ¬ compare ((n.natAbs : Int) * fn * ad) (an * fd) = .lt := by rw [Int.compare_eq_lt]; exact c
    simp [«under?/3», c, Erlang.erlang.«abs/1», Erlang.erlang.«</2», Ordering.isLT_iff_eq_lt, this]

/-- One added to a whole number `w` of the unit `fn / fd`: the carry lands
there, or the number fills the unit above and carries on. -/

theorem add_lands (w one fn fd : Int) (h1 : one ≠ 0) (above : Term)
    (habove : above = .atom "nil" ∨ ∃ an ad : Int, above = .tuple #[.integer an, .integer ad])
    (ws cs u rest : Term) (gf : Term.getMapKeys [.atom "factor"] u = [.tuple #[.integer fn, .integer fd]])
    (below : «zeroed?/5» ws cs rest (.tuple #[.integer fn, .integer fd]) (.integer one) = .ok (.atom "true")) :
    ∃ n c, Elixir.Localize.Unit.Conversion.Mixed.«add_carry/4» (.integer w) (.integer one)
        (.tuple #[.integer fn, .integer fd]) above = .ok (.tuple #[n, c]) ∧
      ((c = .integer 0 ∧ «landed?/5» (.cons (.integer w) ws) (.cons n cs) (.cons u rest) above (.integer one) = .ok (.atom "true")) ∨
       (c = .integer one ∧ «zeroed?/5» (.cons (.integer w) ws) (.cons n cs) (.cons u rest) above (.integer one) = .ok (.atom "true"))) := by
  rcases habove with rfl | ⟨an, ad, rfl⟩
  · refine ⟨_, _, add_carry_nil w one _ h1, Or.inl ⟨rfl, ?_⟩⟩
    rw [landed_up w one h1 _ _ _ _ _ _ gf, under_nil, below]
    rfl
  · rw [add_carry_above w one fn fd an ad h1]
    by_cases c : ((w + one).natAbs : Int) * fn * ad < an * fd
    · refine ⟨.integer (w + one), _, by simp only [c, ↓reduceIte], Or.inl ⟨rfl, ?_⟩⟩
      rw [landed_up w one h1 _ _ _ _ _ _ gf, under_above]
      simp only [c, ↓reduceIte, below]
      rfl
    · refine ⟨.integer 0, _, by simp only [c, ↓reduceIte], Or.inr ⟨rfl, ?_⟩⟩
      rw [zeroed_step w one fn fd an ad _ _ _ _ gf]
      simp only [c, ↓reduceIte, below]

theorem aligned_nil (rest : Term) (h : «aligned?/2» .nil rest = .ok (.atom "true")) : ∃ ul, rest = .cons ul .nil := by
  cases rest <;> try simp [«aligned?/2»] at h
  case cons ul rest' => cases rest' <;> simp [«aligned?/2»] at h ⊢

theorem aligned_cons_nil (w ws : Term) : «aligned?/2» (.cons w ws) .nil = .ok (.atom "false") := by
  cases w <;> simp [«aligned?/2»]

theorem carry_one_lands (units : Term) (hu : «units?/1» units = .ok (.atom "true")) (ws : Term)
    (ha : «aligned?/2» ws units = .ok (.atom "true")) (hne : ws ≠ .nil) (above : Term)
    (habove : above = .atom "nil" ∨ ∃ an ad : Int, above = .tuple #[.integer an, .integer ad])
    (one : Int) (h1 : one ≠ 0) :
    ∃ cs c, Elixir.Localize.Unit.Conversion.Mixed.«carry_one/4» ws units above (.integer one) = .ok (.tuple #[cs, c]) ∧
      ((c = .integer 0 ∧ «landed?/5» ws cs units above (.integer one) = .ok (.atom "true")) ∨
       (c = .integer one ∧ «zeroed?/5» ws cs units above (.integer one) = .ok (.atom "true"))) := by
  obtain ⟨u, rest, rfl, hu1, hrest⟩ := units_facts units hu
  obtain ⟨fn, fd, -, -, gf, -, -, -, -⟩ := unit_facts u hu1
  rcases aligned_facts ws u rest ha with ⟨rfl, -⟩ | ⟨w, ws', rfl, ha'⟩
  · exact absurd rfl hne
  · by_cases last : ws' = .nil
    · subst last
      obtain ⟨ul, rfl⟩ := aligned_nil rest ha'
      obtain ⟨n, c, hadd, hc⟩ := add_lands w one fn fd h1 above habove .nil .nil u (.cons ul .nil) gf (zeroed_last _ _ _)
      refine ⟨.cons n .nil, c, ?_, hc⟩
      rw [Elixir.Localize.Unit.Conversion.Mixed.«carry_one/4».eq_def]
      simp [gf, hadd]
    · have hr : «units?/1» rest = .ok (.atom "true") := by
        rcases hrest with rfl | hr
        · cases ws' <;> simp [«aligned?/2»] at ha'
          all_goals exact absurd rfl last
        · exact hr
      obtain ⟨u2, rest2, rfl, -, -⟩ := units_facts rest hr
      obtain ⟨w2, ws2, rfl, -⟩ : ∃ w2 ws2, ws' = .cons (.integer w2) ws2 ∧ True := by
        rcases aligned_facts ws' u2 rest2 ha' with ⟨rfl, -⟩ | ⟨w2, ws2, rfl, -⟩
        · exact absurd rfl last
        · exact ⟨w2, ws2, rfl, trivial⟩
      obtain ⟨cs', c', hcarry, hc'⟩ := carry_one_lands _ hr _ ha' last _ (Or.inr ⟨fn, fd, rfl⟩) one h1
      rcases hc' with ⟨rfl, hl⟩ | ⟨rfl, hz⟩
      · refine ⟨.cons (.integer w) cs', .integer 0, ?_, Or.inl ⟨rfl, ?_⟩⟩
        · rw [Elixir.Localize.Unit.Conversion.Mixed.«carry_one/4».eq_def]
          simp [gf, hcarry, add_carry_zero]
        · rw [landed_same w _ _ _ _ _ _ _ gf]
          exact hl
      · obtain ⟨n, c, hadd, hc⟩ := add_lands w one fn fd h1 above habove _ cs' u _ gf hz
        refine ⟨.cons n cs', c, ?_, hc⟩
        rw [Elixir.Localize.Unit.Conversion.Mixed.«carry_one/4».eq_def]
        simp [gf, hcarry, hadd]

theorem signed_facts (last : Term) (h : «signed?/1» last = .ok (.atom "true")) :
    ∃ one : Int, (one = 1 ∨ one = -1) ∧
      Term.getMapKeys [.atom "__struct__", .atom "sign"] last = [.atom "Elixir.Decimal", .integer one] ∧
      Term.getMapKeys [.atom "__struct__"] last = [.atom "Elixir.Decimal"] := by
  simp only [«signed?/1»] at h
  split at h
  · rename_i one keys
    obtain ⟨entries, rfl, -, look⟩ := Term.getMapKeys_eq_cons keys
    have ls := look (.atom "__struct__", .atom "Elixir.Decimal") (by simp)
    have h1 : one = 1 ∨ one = -1 := by
      by_cases a : one = 1
      · exact Or.inl a
      · by_cases b : one = -1
        · exact Or.inr b
        · simp [Lynx.Except.orElse, a, b] at h
    refine ⟨one, h1, keys, ?_⟩
    rw [Term.getMapKeys_single]; simp at ls; simp [ls]
  · simp at h

theorem zero_decimal : «zero?/1» (decimalMap 1 0 0) = .ok (.atom "true") := by
  simp [«zero?/1», decimalMap, Term.getMapKeys]

/-- Whether `coef * 10^exp` of the last unit `ln / ld` is at least one of the unit above, `nn / nd`. -/

abbrev fillsP (c e nn nd ln ld : Int) : Prop :=
  if 0 ≤ e then nn * ld ≤ c * 10 ^ e.toNat * ln * nd else nn * ld * 10 ^ (-e).toNat ≤ c * ln * nd

theorem last_two (units : Term) (hu : «units?/1» units = .ok (.atom "true")) (u rest : Term)
    (hur : units = .cons u rest) (hne : rest ≠ .nil) (c e : Int) :
    ∃ nn nd ln ld : Int, 0 < nn ∧ 0 < nd ∧ 0 < ln ∧ 0 < ld ∧
      Elixir.Localize.Unit.Conversion.Mixed.«last_factors/1» units =
        .ok (.tuple #[.tuple #[.integer nn, .integer nd], .tuple #[.integer ln, .integer ld]]) ∧
      «written_fills?/3» (.integer c) (.integer e) units =
        .ok (if fillsP c e nn nd ln ld then .atom "true" else .atom "false") := by
  subst hur
  obtain ⟨u', rest', he, hu1, hrest⟩ := units_facts _ hu
  injection he with h1 h2
  subst h1 h2
  obtain ⟨fn, fd, -, -, gf, -, pfn, pfd, -⟩ := unit_facts u hu1
  have hr : «units?/1» rest = .ok (.atom "true") := by
    rcases hrest with rfl | hr
    · exact absurd rfl hne
    · exact hr
  obtain ⟨u2, rest2, rfl, hu2, hrest2⟩ := units_facts rest hr
  by_cases last : rest2 = .nil
  · subst last
    obtain ⟨ln, ld, -, -, gl, -, pln, pld, -⟩ := unit_facts u2 hu2
    refine ⟨fn, fd, ln, ld, pfn, pfd, pln, pld, ?_, ?_⟩
    · rw [Elixir.Localize.Unit.Conversion.Mixed.«last_factors/1».eq_def]
      simp [gf, gl]
    · rw [«written_fills?/3».eq_def]
      have pe : ∀ k : Int, 0 ≤ k → Integer.«pow/2» (Term.integer 10) (Term.integer k) = .ok (.integer ((10 : Int) ^ k.toNat)) := by
        intro k hk
        have := pow_ten k.toNat
        rwa [Int.toNat_of_nonneg hk] at this
      by_cases e0 : 0 ≤ e
      · by_cases f : fn * ld ≤ c * 10 ^ e.toNat * ln * fd
        · simp [gf, gl, Lynx.Except.guard, isGE_decide, e0, pe e e0, fillsP, f]
        · simp [gf, gl, Lynx.Except.guard, isGE_decide, e0, pe e e0, fillsP, f]
      · by_cases f : fn * ld * 10 ^ (-e).toNat ≤ c * ln * fd
        · simp [gf, gl, Lynx.Except.guard, isGE_decide, e0, pe (-e) (by omega), fillsP, f]
        · simp [gf, gl, Lynx.Except.guard, isGE_decide, e0, pe (-e) (by omega), fillsP, f]
  · obtain ⟨nn, nd, ln, ld, a, b, c', d, hl, hw⟩ := last_two (.cons u2 rest2) hr u2 rest2 rfl last c e
    have hr2 : «units?/1» rest2 = .ok (.atom "true") := by
      rcases hrest2 with rfl | hr2
      · exact absurd rfl last
      · exact hr2
    obtain ⟨u3, rest3, rfl, -, -⟩ := units_facts rest2 hr2
    refine ⟨nn, nd, ln, ld, a, b, c', d, ?_, ?_⟩
    · rw [Elixir.Localize.Unit.Conversion.Mixed.«last_factors/1».eq_def]
      simp [hl]
    · rw [«written_fills?/3».eq_def]
      simp [hw]

theorem signed_natAbs (s X : Int) (hs : s = 1 ∨ s = -1) (hX : 0 ≤ X) : ((s * X).natAbs : Int) = X := by
  rcases hs with rfl | rfl <;> simp <;> omega

/-- `fills?/3` on a written `Decimal`. -/

theorem fills_written (s c e ln ld nn nd : Int) (hs : s = 1 ∨ s = -1) (hc : 0 ≤ c)
    (lo : -20000 ≤ e) (hi : e ≤ 20000) (pnn : 0 < nn) (pld : 0 < ld) :
    Elixir.Localize.Unit.Conversion.Mixed.«fills?/3» (decimalMap s c e) (.tuple #[.integer ln, .integer ld])
        (.tuple #[.integer nn, .integer nd]) =
      .ok (if fillsP c e nn nd ln ld then .atom "true" else .atom "false") := by
  have hf := from_number_decimal s c e lo hi
  have p10 : ∀ k : Nat, (0 : Int) < 10 ^ k := fun k => Int.pow_pos (by decide)
  have nl := Int.mul_pos pnn pld
  by_cases c0 : c = 0
  · subst c0
    simp only [↓reduceIte] at hf
    rw [fills_model _ 0 1 ln ld nn nd hf]
    have : (((0 : Int).natAbs : Int) * ln * nd < nn * (1 * ld)) := by simp; omega
    have nf : ¬ fillsP 0 e nn nd ln ld := by
      unfold fillsP
      split
      · simp; omega
      · have := Int.mul_pos nl (p10 (-e).toNat)
        simp; omega
    simp only [this, nf, ↓reduceIte]
  · by_cases neg : e < 0
    · simp only [c0, neg, ↓reduceIte] at hf
      rw [fills_model _ _ _ ln ld nn nd hf, signed_natAbs s c hs hc]
      have ne0 : ¬ 0 ≤ e := by omega
      have eqv : (c * ln * nd < nn * (10 ^ (-e).toNat * ld)) ↔ ¬ fillsP c e nn nd ln ld := by
        unfold fillsP
        simp only [ne0, ↓reduceIte]
        rw [show nn * (10 ^ (-e).toNat * ld) = nn * ld * 10 ^ (-e).toNat by grind]
        omega
      by_cases h : fillsP c e nn nd ln ld
      · have nf : ¬ _ := fun l => eqv.mp l h
        simp only [nf, h, ↓reduceIte]
      · have nf := eqv.mpr h
        simp only [nf, h, ↓reduceIte]
    · simp only [c0, neg, ↓reduceIte] at hf
      rw [fills_model _ _ _ ln ld nn nd hf, Int.mul_assoc s, signed_natAbs s _ hs (Int.mul_nonneg hc (Int.le_of_lt (p10 _)))]
      have e0 : 0 ≤ e := by omega
      have eqv : (c * 10 ^ e.toNat * ln * nd < nn * (1 * ld)) ↔ ¬ fillsP c e nn nd ln ld := by
        unfold fillsP
        simp only [e0, ↓reduceIte, Int.one_mul]
        omega
      by_cases h : fillsP c e nn nd ln ld
      · have nf : ¬ _ := fun l => eqv.mp l h
        simp only [nf, h, ↓reduceIte]
      · have nf := eqv.mpr h
        simp only [nf, h, ↓reduceIte]

theorem aligned_any_nil (ws : Term) : «aligned?/2» ws .nil = .ok (.atom "false") := by
  rw [«aligned?/2».eq_def]
  split <;> simp_all

theorem zeroed_nil_above (w ws cs units one : Term) :
    «zeroed?/5» (.cons w ws) cs units (.atom "nil") one = .ok (.atom "false") := by
  rw [«zeroed?/5».eq_def]
  simp

theorem written_fills_single (c e u : Term) : «written_fills?/3» c e (.cons u .nil) = .ok (.atom "false") := by
  rw [«written_fills?/3».eq_def]
  simp
  rw [«written_fills?/3».eq_def]
  simp

end Elixir.Localize.Unit.MixedLawsTest
