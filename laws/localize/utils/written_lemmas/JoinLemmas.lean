module

public import WrittenLemmas
public import Lynx
import Lynx.Runner.Elab

@[expose] public section

/-!
The law `resolved_rounding/21`: what the options resolve to is a rounding
`number_written/11` and `integer_written/9` take. `filled_ordered` and
`bounds_ordered` keep the fraction digits in order once the currency's or the
pattern's fill them, `priority_value` is what a rounding priority chooses,
`increment_join` finds the increment given, and `resolved_rounding_holds` is
the law, by which digits apply.
-/

open Lynx

set_option linter.unusedSimpArgs false

namespace Elixir.Localize.Utils.DecimalLawsTest

open Elixir.Localize.Number.Format

/-- Fraction digits given, none negative and the least no more than the most. -/
structure Ordered (f g h : Option Int) : Prop where
  low : ∀ x, f = some x → 0 ≤ x
  high : ∀ x, g = some x → 0 ≤ x
  both : ∀ x, h = some x → 0 ≤ x
  ordered : ∀ x y, f.or h = some x → g.or h = some y → x ≤ y

theorem filled_ordered (f g h c : Option Int) (H : Ordered f g h) (hc : ∀ x, c = some x → 0 ≤ x) :
    Ordered (filled f g h c).1 (filled f g h c).2.1 (filled f g h c).2.2 := by
  obtain ⟨h1, h2, h3, h4⟩ := H
  cases f <;> cases g <;> cases h <;> cases c <;> simp [filled] at * <;> constructor <;> simp <;> omega

theorem bounds_ordered (f g h : Option Int) (dl dh : Int) (H : Ordered f g h) (h0 : 0 ≤ dl) (h1 : dl ≤ dh) :
    0 ≤ (bounds f g h dl dh).1 ∧ (bounds f g h dl dh).1 ≤ (bounds f g h dl dh).2 := by
  obtain ⟨h1, h2, h3, h4⟩ := H
  cases f <;> cases g <;> cases h <;> simp [bounds] at * <;> omega

theorem given_places (o : Option Int) (h : ∀ x, o = some x → 0 ≤ x) :
    «places_given?/1» (opt o) = .ok (.atom "true") := by
  cases o with
  | none => simp [«places_given?/1», opt, Lynx.Except.orElse, Erlang.erlang.«==/2»]
  | some x => simp [«places_given?/1», opt, Lynx.Except.orElse, Lynx.Except.andAlso, Erlang.erlang.«==/2»,
      Term.compare, Erlang.erlang.«is_integer/1», Erlang.erlang.«>=/2», isGE_decide, h x rfl, Term.true, Term.false]

theorem given_ordered (f g h : Option Int) (H : Ordered f g h) :
    «given_digits?/3» (opt f) (opt g) (opt h) = .ok (.atom "true") := by
  have order : «ordered?/2» (opt (f.or h)) (opt (g.or h)) = .ok (.atom "true") := by
    have o := H.ordered
    generalize f.or h = x at o ⊢
    generalize g.or h = y at o ⊢
    cases x <;> cases y <;>
      simp [«ordered?/2», opt, Lynx.Except.orElse, Erlang.erlang.«==/2», Term.compare, Erlang.erlang.«=</2»,
        isLE_decide, Term.true, Term.false]
    simpa using o
  simp [«given_digits?/3», given_places f H.low, given_places g H.high, given_places h H.both, given_eval, order,
    Lynx.Except.andAlso]

theorem rounding_fraction (lo hi : Int) (f g h : Option Int) (h0 : 0 ≤ lo) (h1 : lo ≤ hi) (H : Ordered f g h) :
    «rounding_digits?/1» (.tuple #[.atom "fraction", .tuple #[.integer lo, .integer hi],
      .tuple #[opt f, opt g, opt h]]) = .ok (.atom "true") := by
  simp [«rounding_digits?/1», Erlang.erlang.«is_integer/1», Erlang.erlang.«=</2», isLE_decide, h0, h1,
    given_ordered f g h H, Lynx.Except.andAlso, Term.true]

theorem rounding_significant (lo hi : Int) (f g h : Option Int) (h0 : 1 ≤ lo) (h1 : lo ≤ hi)
    (H : Ordered f g h) :
    «rounding_digits?/1» (.tuple #[.atom "significant", .tuple #[.integer lo, .integer hi],
      .tuple #[opt f, opt g, opt h]]) = .ok (.atom "true") := by
  have digits := given_ordered f g h H
  simp [«rounding_digits?/1», Erlang.erlang.«is_integer/1», Erlang.erlang.«=</2», isLE_decide, h0, h1, digits,
    Lynx.Except.andAlso, Term.true]

/-- The place of the last significant digit is found for the number. -/
def Placed (n : Term) : Prop := ∀ (k : Int) (m : String), 1 ≤ k → Seven m →
  ∃ X, Rounding.«significant_rounding_magnitude/3» n (.integer k) (.atom m) = .ok (.integer X)

theorem placed_decimal (s : Int) (c : Nat) (e : Int) (hs : s = 1 ∨ s = -1) : Placed (dec s c e) := by
  intro k m h1 hm
  obtain ⟨_, _, X, _, _, h, _⟩ := magnitudes s c e k m h1 hm hs
  exact ⟨X, h⟩

theorem placed_integer (z : Int) : Placed (.integer z) := by
  intro k m h1 hm
  obtain ⟨w, _, hw⟩ := width_eval z.natAbs (by omega)
  obtain ⟨r, hr, _⟩ := integer_signed z k w m hm h1 hw
  obtain ⟨v, _, hv⟩ := width_eval (signOf z * (r : Int)).natAbs (by omega)
  refine ⟨v - 1 - (k - 1), ?_⟩
  simp [Rounding.«significant_rounding_magnitude/3», Rounding.«exact/1», hr, Rounding.«magnitude/1», Term.getMapKeys, Lynx.Except.guard,
    Erlang.erlang.«is_integer/1», Erlang.erlang.«abs/1», Term.true]
  simp [hv, Erlang.erlang.«-/2»]

/-- What a rounding priority chooses: the significant digits given or the fraction digits. -/
theorem priority_value (P m : String) (hP : P = "more_precision" ∨ P = "less_precision") (hm : Seven m)
    (a b f g h : Option Int) (dl dh : Int) (n : Term) (hn : Placed n) (hb : ∀ x, b = some x → 1 ≤ x) :
    ∃ r, Rounding.«priority_digits/6» (.atom P) (.tuple #[opt a, opt b]) (givenT f g h)
        (.tuple #[.integer dl, .integer dh]) n (.atom m) = .ok r ∧
      (r = .tuple #[.atom "significant", .integer (a.getD 1), .integer (b.getD 21)] ∨
       r = .tuple #[.atom "fraction", .integer (bounds f g h dl dh).1, .integer (bounds f g h dl dh).2]) := by
  obtain ⟨X, hX⟩ := hn (b.getD 21) m (by cases b <;> simp; exact hb _ rfl) hm
  have pair := fraction_pair_eval f g h dl dh
  generalize bounds f g h dl dh = B at pair ⊢
  rcases hP with rfl | rfl
  · by_cases w : X ≤ -B.2 <;> cases a <;> cases b <;> simp at hX <;>
      simp [Rounding.«priority_digits/6», pair, hX, Rounding.«significant_wins?/3», opt, Erlang.erlang.«-/1»,
        Erlang.erlang.«=</2», isLE_decide, w, pure, Except.pure]
  · by_cases w : -B.2 < X <;> cases a <;> cases b <;> simp at hX <;>
      simp [Rounding.«priority_digits/6», pair, hX, Rounding.«significant_wins?/3», opt, Erlang.erlang.«-/1»,
        Erlang.erlang.«>/2», gt_decide, w, pure, Except.pure]

/-- The increment the code resolves is the one `increment_given/3` names, in a form the laws take. -/
theorem increment_join (nu np N : Term) (hN : «nearest/2» nu np = .ok N)
    (given : nu = .atom "nil" ∨ «step?/2» nu np = .ok (.atom "true")) (t : Option (Int × Int))
    (ht : ∀ d u, t = some (d, u) → 0 ≤ d ∧ 1 ≤ u) (pu pp I : Term) (hp : «step?/2» pu pp = .ok (.atom "true"))
    (hI : «step/2» pu pp = .ok I) :
    ∃ y U P, Rounding.«increment/3» N (termsT t) I = .ok y ∧
      «increment_given/3» (.tuple #[nu, np]) (termsT t) (.tuple #[pu, pp]) = .ok (.tuple #[U, P]) ∧
      «step?/2» U P = .ok (.atom "true") ∧ «step/2» U P = .ok y := by
  by_cases none_given : nu = .atom "nil"
  · subst none_given
    obtain rfl : N = .atom "nil" := by simpa [«nearest/2», pure, Except.pure] using hN.symm
    rcases t with _ | ⟨d, u⟩
    · exact ⟨I, pu, pp, rfl, rfl, hp, hI⟩
    · have hu := (ht d u rfl).2
      by_cases one : u = 1
      · subst one
        exact ⟨.integer 0, .integer 0, .atom "nil", rfl, rfl, rfl, rfl⟩
      · have hnew := new3_eval 1 u (-d) (Or.inl rfl) (by omega)
        have hlt : ¬ u < 0 := by omega
        refine ⟨dec 1 u (-d), .integer u, .integer (-d), ?_, ?_, rfl, ?_⟩
        · simp [Rounding.«increment/3», termsT, one, Erlang.erlang.«-/1», hnew]
        · simp [«increment_given/3», termsT, one, Erlang.erlang.«-/1», pure, Except.pure]
        · simp [«step/2», Lynx.Except.guard, Erlang.erlang.«</2», lt_decide, hlt, hnew, Term.true, Term.false]
  · have hs := given.resolve_left none_given
    obtain ⟨J, z, p, h⟩ := step_of nu np hs
    have hz := h.units
    subst hz
    obtain rfl : N = J := by
      have := h.given
      simp only [«nearest/2»] at hN
      rw [this] at hN
      cases hN; rfl
    have some := h.some
    refine ⟨N, .integer z, np, ?_, ?_, hs, h.given⟩
    · unfold Rounding.«increment/3»; split <;> simp_all [pure, Except.pure]
    · simp [«increment_given/3», pure, Except.pure]

/-- The options always choose digits the digits laws cover. -/
theorem digits_join {e : List (Term × Term)} {a b f g h : Option Int} {N mode : Term} {m : String} {priority : Term}
    (H : Holds e a b f g h N mode priority) (n : Term) (placed : Placed n)
    (hz : Rounding.«mode/1» mode = .ok (.atom m)) (hm : Seven m)
    (hP : (priority = .atom "nil" ∨ priority = .atom "auto") ∨
      (priority = .atom "more_precision" ∨ priority = .atom "less_precision")) (p q dl dh : Int)
    (hpq : (p = 0 ∧ q = 0) ∨ (1 ≤ p ∧ p ≤ q)) (h0 : 0 ≤ dl) (h1 : dl ≤ dh)
    (ha : ∀ x, a = some x → 1 ≤ x ∧ x ≤ 21) (hb : ∀ x, b = some x → 1 ≤ x ∧ x ≤ 21)
    (hab : ∀ x y, a = some x → b = some y → x ≤ y)
    (order : ((priority = .atom "nil" ∨ priority = .atom "auto") ∧ (a ≠ none ∨ b ≠ none)) ∨ Ordered f g h) :
    ∃ D, Rounding.«digits/4» (.map e) (.tuple #[.integer p, .integer q])
      (.tuple #[.integer dl, .integer dh]) n = .ok D ∧ «rounding_digits?/1» D = .ok (.atom "true") := by
  rcases hP with hP | hP
  · by_cases sig : a ≠ none ∨ b ≠ none
    · refine ⟨_, digits_caller H hP sig p q _ n, rounding_significant (a.getD 1) (b.getD 21) none none none ?_ ?_
        ⟨by simp, by simp, by simp, by simp⟩⟩
      · cases a <;> simp; exact (ha _ rfl).1
      · cases a <;> cases b <;> simp
        · exact (hb _ rfl).1
        · exact (ha _ rfl).2
        · exact hab _ _ rfl rfl
    · obtain ⟨rfl, rfl⟩ : a = none ∧ b = none := by simpa using sig
      have or := order.resolve_left (by simp)
      rcases hpq with ⟨rfl, rfl⟩ | ⟨p1, pq⟩
      · have B := bounds_ordered _ _ _ dl dh or h0 h1
        exact ⟨_, digits_fraction H hP dl dh n, rounding_fraction _ _ _ _ _ B.1 B.2 or⟩
      · exact ⟨_, digits_pattern H hP p q (by omega) _ n, rounding_significant p q _ _ _ p1 pq or⟩
  · have or := order.resolve_left (by rcases hP with rfl | rfl <;> simp)
    have B := bounds_ordered _ _ _ dl dh or h0 h1
    have hG : (∀ x, (givenSignificant a b p q).2 = some x → 1 ≤ x) ∧
        1 ≤ (givenSignificant a b p q).1.getD 1 ∧
        (givenSignificant a b p q).1.getD 1 ≤ (givenSignificant a b p q).2.getD 21 := by
      cases a <;> cases b <;> by_cases z : p = 0 ∧ q = 0 <;> simp [givenSignificant, z] at * <;> omega
    generalize hGG : givenSignificant a b p q = G at hG
    obtain ⟨P', rfl, hP'⟩ : ∃ P', priority = .atom P' ∧ (P' = "more_precision" ∨ P' = "less_precision") := by
      rcases hP with rfl | rfl <;> exact ⟨_, rfl, by simp⟩
    obtain ⟨r, hr1, hr2⟩ := priority_value P' m hP' hm G.1 G.2 f g h dl dh n placed hG.1
    obtain ⟨x, hx, _, x1, x2⟩ := digits_priority H hP' hz p q _ n r (by rw [hGG]; exact hr1)
    rcases hr2 with hr2 | hr2
    · rw [x1 _ _ hr2] at hx
      exact ⟨_, hx, rounding_significant _ _ none none none hG.2.1 hG.2.2
        ⟨by simp, by simp, by simp, by simp⟩⟩
    · rw [x2 _ _ hr2] at hx
      exact ⟨_, hx, rounding_fraction _ _ (some _) (some _) none B.1 B.2
        ⟨by simpa using B.1, by simp; omega, by simp, by simpa using B.2⟩⟩

/-- The law, from what the options hold. -/
theorem resolved_rounding_parts (n : Term) (placed : Placed n)
    (a b f g h : Option Int) (nu np N : Term) (hN : «nearest/2» nu np = .ok N)
    (given : nu = .atom "nil" ∨ «step?/2» nu np = .ok (.atom "true")) (mode : Term) (m : String)
    (hz : Rounding.«mode/1» mode = .ok (.atom m)) (hm : Seven m) (priority : Term)
    (hP : (priority = .atom "nil" ∨ priority = .atom "auto") ∨
      (priority = .atom "more_precision" ∨ priority = .atom "less_precision"))
    (du uu : Term) (t : Option (Int × Int)) (hu : «terms/2» du uu = .ok (termsT t))
    (ht : ∀ d u, t = some (d, u) → 0 ≤ d ∧ 1 ≤ u) (k : Bool) (p q dl dh : Int)
    (hpq : (p = 0 ∧ q = 0) ∨ (1 ≤ p ∧ p ≤ q)) (h0 : 0 ≤ dl) (h1 : dl ≤ dh)
    (ha : ∀ x, a = some x → 1 ≤ x ∧ x ≤ 21) (hb : ∀ x, b = some x → 1 ≤ x ∧ x ≤ 21)
    (hab : ∀ x y, a = some x → b = some y → x ≤ y) (hf : ∀ x, f = some x → 0 ≤ x) (hg : ∀ x, g = some x → 0 ≤ x)
    (hh : ∀ x, h = some x → 0 ≤ x)
    (order : ((priority = .atom "nil" ∨ priority = .atom "auto") ∧ (a ≠ none ∨ b ≠ none)) ∨
      ∀ x y, f.or h = some x → g.or h = some y → x ≤ y)
    (pu pp I : Term) (hp : «step?/2» pu pp = .ok (.atom "true")) (hI : «step/2» pu pp = .ok I) :
    ∃ o pattern D y U P, «rounding_options/4» (.tuple #[opt a, opt b]) N mode priority = .ok o ∧
      pattern = Term.tuple #[.tuple #[.integer p, .integer q], .tuple #[.integer dl, .integer dh], I] ∧
      «resolve/5» o (givenT f g h) pattern (.tuple #[termsT t, flagT k]) n = .ok (.tuple #[D, y, .atom m]) ∧
      «rounding_digits?/1» D = .ok (.atom "true") ∧
      «increment_given/3» (.tuple #[nu, np]) (termsT t) (.tuple #[pu, pp]) = .ok (.tuple #[U, P]) ∧
      «step?/2» U P = .ok (.atom "true") ∧ «step/2» U P = .ok y := by
  obtain ⟨o, e, ho, -, -, -, -, -, H, hr⟩ := resolve_eval a b f g h t k N mode priority
    (.tuple #[.tuple #[.integer p, .integer q], .tuple #[.integer dl, .integer dh], I]) n
  obtain ⟨y, U, P, i1, i2, i3, i4⟩ := increment_join nu np N hN given t ht pu pp I hp hI
  have filled_in : (∀ x y, f.or h = some x → g.or h = some y → x ≤ y) →
      Ordered (filled f g h (defaultDigits t k)).1 (filled f g h (defaultDigits t k)).2.1
        (filled f g h (defaultDigits t k)).2.2 := fun or =>
    filled_ordered f g h _ ⟨hf, hg, hh, or⟩ (by
      intro x hx
      rcases t with _ | ⟨d, u⟩ <;> cases k <;> simp [defaultDigits] at hx
      subst hx; exact (ht d u rfl).1)
  generalize filled f g h (defaultDigits t k) = F at H filled_in
  have digits := digits_join H n placed hz hm hP p q dl dh hpq h0 h1 ha hb hab (order.imp id filled_in)
  obtain ⟨D, d1, d2⟩ := digits
  rw [parameters_eval H, i1, hz, d1] at hr
  simp only [bind, Except.bind, pure, Except.pure] at hr
  exact ⟨_, _, D, y, U, P, ho, rfl, hr, d2, i2, i3, i4⟩

theorem resolved_rounding_holds (S C X n : Term) (hn : «number/3» S C X = .ok n) (placed : Placed n)
    (a b f g h : Option Int) (nu np N : Term) (hN : «nearest/2» nu np = .ok N)
    (given : nu = .atom "nil" ∨ «step?/2» nu np = .ok (.atom "true")) (mode : Term) (m : String)
    (hz : Rounding.«mode/1» mode = .ok (.atom m)) (hm : Seven m) (priority : Term)
    (hP : (priority = .atom "nil" ∨ priority = .atom "auto") ∨
      (priority = .atom "more_precision" ∨ priority = .atom "less_precision"))
    (du uu : Term) (t : Option (Int × Int)) (hu : «terms/2» du uu = .ok (termsT t))
    (ht : ∀ d u, t = some (d, u) → 0 ≤ d ∧ 1 ≤ u) (k : Bool) (p q dl dh : Int)
    (hpq : (p = 0 ∧ q = 0) ∨ (1 ≤ p ∧ p ≤ q)) (h0 : 0 ≤ dl) (h1 : dl ≤ dh)
    (ha : ∀ x, a = some x → 1 ≤ x ∧ x ≤ 21) (hb : ∀ x, b = some x → 1 ≤ x ∧ x ≤ 21)
    (hab : ∀ x y, a = some x → b = some y → x ≤ y) (hf : ∀ x, f = some x → 0 ≤ x) (hg : ∀ x, g = some x → 0 ≤ x)
    (hh : ∀ x, h = some x → 0 ≤ x)
    (order : ((priority = .atom "nil" ∨ priority = .atom "auto") ∧ (a ≠ none ∨ b ≠ none)) ∨
      ∀ x y, f.or h = some x → g.or h = some y → x ≤ y)
    (pu pp I : Term) (hp : «step?/2» pu pp = .ok (.atom "true")) (hI : «step/2» pu pp = .ok I) :
    «resolved_rounding:ensures/21» S C X (opt a) (opt b) (opt f) (opt g) (opt h) nu np mode priority du uu (flagT k)
      (.integer p) (.integer q) (.integer dl) (.integer dh) pu pp = .ok (.atom "true") := by
  obtain ⟨o, pattern, D, y, U, P, ho, rfl, hr, d2, i2, i3, i4⟩ := resolved_rounding_parts n placed a b f g h nu np
    N hN given mode m hz hm priority hP du uu t hu ht k p q dl dh hpq h0 h1 ha hb hab hf hg hh order pu pp I hp hI
  have moded : «mode?/1» (.atom m) = .ok (.atom "true") := by
    rcases hm with rfl | rfl | rfl | rfl | rfl | rfl | rfl <;> rfl
  have same : Erlang.erlang.«=:=/2» y y = .ok (.atom "true") := by simp [Erlang.erlang.«=:=/2», Term.true]
  have final : «rounding?/2» (.tuple #[D, y, .atom m]) (.tuple #[U, P]) = .ok (.atom "true") := by
    simp [«rounding?/2», d2, moded, i3, i4, same, Lynx.Except.andAlso]
  simp only [givenT] at hr
  simp only [«resolved_rounding:ensures/21», hN, ho, hI, hu, hn, hr, i2, final, bind, Except.bind]

/-- What the law's preconditions say of the digits. -/
theorem pattern_digits_of (a b : Term) (h : «pattern_digits?/2» a b = .ok Term.true) :
    ∃ p q : Int, a = .integer p ∧ b = .integer q ∧ ((p = 0 ∧ q = 0) ∨ (1 ≤ p ∧ p ≤ q)) := by
  unfold «pattern_digits?/2» at h
  split at h
  · exact ⟨0, 0, rfl, rfl, Or.inl ⟨rfl, rfl⟩⟩
  · simp only [Term.true, Lynx.Except.andAlso_eq_true] at h
    obtain ⟨⟨⟨i1, i2⟩, h1⟩, h2⟩ := h
    obtain ⟨p, rfl⟩ := integer_of _ i1
    obtain ⟨q, rfl⟩ := integer_of _ i2
    simp [Erlang.erlang.«=</2», isLE_decide] at h1 h2
    exact ⟨p, q, rfl, rfl, Or.inr ⟨h1, h2⟩⟩

theorem ordered_of (a b : Option Int) (h : «ordered?/2» (opt a) (opt b) = .ok Term.true) :
    ∀ x y, a = some x → b = some y → x ≤ y := by
  intro x y hx hy; subst hx; subst hy
  simpa [«ordered?/2», opt, Lynx.Except.orElse, Erlang.erlang.«==/2», Term.compare, Erlang.erlang.«=</2»,
    isLE_decide, Term.true, Term.false] using h

theorem fraction_order_of (a b f g h : Option Int) (P : Term)
    (o : Lynx.Except.orElse («fraction_ignored?/3» (opt a) (opt b) P) (do
      let x ← «given/2» (opt f) (opt h)
      let y ← «given/2» (opt g) (opt h)
      «ordered?/2» x y) true = .ok Term.true) :
    ((P = .atom "nil" ∨ P = .atom "auto") ∧ (a ≠ none ∨ b ≠ none)) ∨
      ∀ x y, f.or h = some x → g.or h = some y → x ≤ y := by
  simp only [given_eval, bind, Except.bind] at o
  by_cases auto : (P = .atom "nil" ∨ P = .atom "auto") ∧ (a ≠ none ∨ b ≠ none)
  · exact Or.inl auto
  · right
    have ignored : «fraction_ignored?/3» (opt a) (opt b) P = .ok (.atom "false") := by
      by_cases hP : P = .atom "nil" ∨ P = .atom "auto"
      · obtain ⟨rfl, rfl⟩ : a = none ∧ b = none := by simpa [hP] using auto
        rcases hP with rfl | rfl <;> rfl
      · have : Term.isMember P [.atom "nil", .atom "auto"] = .atom "false" := by
          cases P <;> simp [Term.isMember] at hP ⊢
          simp [hP]
        simp [«fraction_ignored?/3», this, Lynx.Except.andAlso]
    rw [ignored] at o
    exact ordered_of _ _ (by simpa [Lynx.Except.orElse] using o)

theorem priority_cases (P : Term) (h : (Except.ok (Term.isMember P [.atom "nil", .atom "auto", .atom "more_precision",
      .atom "less_precision"]) : Except Lynx.Exception Term) = .ok (.atom "true")) :
    (P = .atom "nil" ∨ P = .atom "auto") ∨ (P = .atom "more_precision" ∨ P = .atom "less_precision") := by
  cases P with
  | atom a =>
    simp [Term.isMember] at h
    by_cases h1 : a = "nil" <;> by_cases h2 : a = "auto" <;> by_cases h3 : a = "more_precision" <;> simp_all
  | _ => simp [Term.isMember] at h

/-- An integer, or a `Decimal` of a sign, a coefficient and an exponent. -/
theorem number_of (s c : Int) (x : Option Int) (hs : s = 1 ∨ s = -1) (hc : 0 ≤ c) :
    ∃ n, «number/3» (.integer s) (.integer c) (opt x) = .ok n ∧ Placed n := by
  cases x with
  | none => exact ⟨.integer (s * c), by simp [«number/3», opt, Erlang.erlang.«*/2»], placed_integer _⟩
  | some x =>
    obtain ⟨k, rfl⟩ := Int.eq_ofNat_of_zero_le hc
    exact ⟨dec s k x, by simp [«number/3», opt, new3_eval s k x hs (by omega)], placed_decimal s k x hs⟩

theorem nearest_of (nu np : Term) (h : Lynx.Except.orElse (Erlang.erlang.«==/2» nu (.atom "nil"))
      («step?/2» nu np) = .ok Term.true) :
    (nu = .atom "nil" ∨ «step?/2» nu np = .ok (.atom "true")) ∧ ∃ N, «nearest/2» nu np = .ok N := by
  by_cases hn : nu = .atom "nil"
  · subst hn; exact ⟨Or.inl rfl, _, rfl⟩
  · have ne : Erlang.erlang.«==/2» nu (.atom "nil") = .ok Term.false := by
      cases nu <;> simp_all [Erlang.erlang.«==/2»]
    have hs : «step?/2» nu np = .ok (.atom "true") := by
      simpa [ne, Lynx.Except.orElse, Term.false, Term.true] using h
    obtain ⟨J, z, p, i⟩ := step_of nu np hs
    refine ⟨Or.inr hs, J, ?_⟩
    have hz := i.units
    subst hz
    simp [«nearest/2», i.given]

end Elixir.Localize.Utils.DecimalLawsTest
