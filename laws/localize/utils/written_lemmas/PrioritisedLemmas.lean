module

public import JoinLemmas
public import ScientificLemmas
public import Lynx
import Lynx.Runner.Elab

@[expose] public section

/-!
Lemmas for `scientific_prioritised/26`: the digits a rounding priority
chooses for a mantissa, at the exponent the number is written with.
-/

open Lynx

set_option linter.unusedSimpArgs false

namespace Elixir.Localize.Utils.DecimalLawsTest

open Elixir.Localize.Utils.Decimal Elixir.Localize.Number.Format

/-- The exponent of a rounded number, in the code and in the specification. -/
theorem mantissa_rounded_eval (s : Int) (n : Nat) (e k : Int) (X V D I : Term) (N w lo hi p units : Int) (fraction : Bool)
    (f g h : Option Int) (precision leading grouping padding : Int) (m : String) (hm : Seven m) (hs : s = 1 ∨ s = -1)
    (hD : MantissaDigits D N fraction lo hi f g h) (h0 : 0 ≤ precision) (hg : 0 ≤ grouping) (hp : 0 ≤ padding)
    (hu : 0 ≤ units)
    (hmr : Rounding.«magnitude_rounding/2» (.tuple #[D, I, .atom m]) X = .ok (.tuple #[D, stepT units p, .atom (swap m s)]))
    (hscaled : Rounding.«scaled_magnitude/2» X (.integer k) = .ok V) (hdec : Rounding.«to_decimal/1» V = .ok (dec 1 n e))
    (hw : «coefficient_digits/1» (.integer n) = .ok (.integer w)) :
    ∃ (T R : Term) (x : Int),
      Rounding.«rounded_mantissa/5» X (.integer k) (.tuple #[D, I, .atom m]) (.atom "nil")
        (layoutT precision leading grouping padding) = .ok (.tuple #[T, .integer x]) ∧
      «mantissa_rounded/4» (dec s n e) (.tuple #[D, .tuple #[.integer units, .integer p], .atom m]) (.integer precision)
        (shapeT leading grouping) = .ok R ∧
      «mantissa_exponent/2» R (shapeT leading grouping) = .ok (.integer x) := by
  obtain ⟨c1, e1, v1, v2⟩ : ∃ (c1 : Nat) (e1 : Int),
      «stepped/5» (dec s n e) D (.integer units) (.integer p) (.atom m) = .ok (dec s c1 e1) ∧
      (∀ layout, Rounding.«round_mantissa/4» (dec 1 n e) (.tuple #[D, stepT units p, .atom (swap m s)]) (opt none) layout =
        Rounding.«round_at_mantissa/5» (dec 1 c1 e1) (opt (if fraction || decide (units ≠ 0) then none else some hi))
          (.tuple #[D, .atom (swap m s)]) (opt none) layout) := by
    by_cases u0 : units = 0
    · subst u0
      refine ⟨n, e, by simp [«stepped/5», pure, Except.pure], fun layout => ?_⟩
      have := significant_limit_eval fraction lo hi f g h
      rw [← hD.term] at this
      simp [Rounding.«round_mantissa/4», stepT, this]
    · obtain ⟨r, e', q1, q2, -⟩ := significant_stage s n e D N w m hm hs hD.shape hw
      obtain ⟨r', x', j1, j2, j3⟩ := step_signed s r e' units p m hm hs (by omega) _ (Or.inl rfl)
      refine ⟨r', x', by simp [«stepped/5», u0, q1, j2], fun layout => ?_⟩
      have hr : Rounding.«rounded/2» (dec 1 n e) (.tuple #[D, stepT units p, .atom (swap m s)]) =
          .ok (dec 1 r' x') := by
        simp only [Rounding.«rounded/2», q2, j1, bind, Except.bind]
      simp only [stepT, u0, ↓reduceIte, dec] at hr ⊢
      simp [Rounding.«round_mantissa/4», hr, opt, u0]
  obtain ⟨r, T0, T, L, first, places, R, x, a, b, t1, t2, t3, t4, t5, z1, z2, z3, z4, z5, z6, z7, z8, z9, i, rfl⟩ :=
    scientific_tail s c1 e1 D N lo hi units fraction true f g h none precision leading grouping padding m hm hs hD h0 hg hp
  have v4 := (v2 (layoutT precision leading grouping padding)).trans t1
  clear v2 t1
  refine ⟨T0, R, i, ?_, ?_, ?_⟩
  · simp only [bind, Except.bind] at t3
    split at t3
    · simp at t3
    · rename_i q hq
      split at t3
      · simp at t3
      · rename_i u hu'
        simp only [show opt none = Term.atom "nil" from rfl] at v4 ⊢
        simp only at t2
        simp [Rounding.«rounded_mantissa/5», hmr, hscaled, hdec, v4, t2, hq, hu', t3, Lynx.Except.guard, Term.isMember,
          pure, Except.pure]
  · simp only [show opt none = Term.atom "nil" from rfl, «given_exponent/3»] at z1
    simp only [«mantissa_rounded/4», v1, z1, z2, z3, z4, bind, Except.bind]
  · simpa [«given_exponent/3», opt] using z5

theorem exponent_sign (s : Int) (c : Nat) (e : Int) (L : Term) :
    Rounding.«exponent/2» (dec s c e) L = Rounding.«exponent/2» (dec 1 c e) L := by
  have hm : Rounding.«magnitude/1» (dec s c e) = Rounding.«magnitude/1» (dec 1 c e) := by
    simp [Rounding.«magnitude/1», dec, Term.getMapKeys]
  simp only [dec] at hm
  simp [Rounding.«exponent/2», dec, Term.getMapKeys, hm]

theorem shift_signed (s c e x : Int) : Rounding.«shift/2» (dec s c e) (.integer x) = .ok (dec s c (e + x)) := by
  simp [Rounding.«shift/2», dec, Term.getMapKeys, Lynx.Except.guard, Term.isMember, Erlang.erlang.«+/2»,
    Erlang.erlang.«is_map/1», Erlang.maps.«update/3», Term.mapLookup, Term.mapPut]

/-- The number times the multiplier, with its sign. -/
theorem multiplied_eval (s : Int) (c : Nat) (k : Int) (E X : Term) (e : Int) (hs : s = 1 ∨ s = -1) (hk : 1 ≤ k)
    (hE : «exponent_or_integer?/3» E (.integer s) (.integer c) = .ok (.atom "true"))
    (hX : «number/3» (.integer s) (.integer c) E = .ok X) (he : «place_of/1» E = .ok (.integer e)) :
    (Rounding.«multiply/2» X (.integer k) >>= Rounding.«to_decimal/1») = .ok (dec s (c * k) e) := by
  have hck : 0 ≤ (c : Int) * k := Int.mul_nonneg (by omega) (by omega)
  by_cases none : E = .atom "nil"
  · subst none
    obtain rfl : e = 0 := by simpa [«place_of/1», pure, Except.pure] using he.symm
    obtain rfl : X = .integer (s * c) := by simpa [«number/3», Erlang.erlang.«*/2»] using hX.symm
    have pos : s = 1 ∨ 1 ≤ (c : Int) := by
      by_cases one : s = 1
      · exact Or.inl one
      · right
        simpa [«exponent_or_integer?/3», Lynx.Except.orElse, Erlang.erlang.«==/2», Term.compare, one, Term.true,
          Term.false, Erlang.erlang.«>=/2», isGE_decide] using hE
    have hmul : Rounding.«multiply/2» (.integer (s * c)) (.integer k) = .ok (.integer (s * c * k)) := by
      by_cases k1 : k = 1
      · subst k1; simp [Rounding.«multiply/2», pure, Except.pure]
      · simp [Rounding.«multiply/2», k1, Term.getMapKeys, Erlang.erlang.«*/2»]
    simp only [hmul, bind, Except.bind]
    have hnew := new3_eval s (c * k) 0 hs hck
    rcases hs with rfl | rfl
    · have hlt : ¬ (c : Int) * k < 0 := by omega
      simp [Rounding.«to_decimal/1», Term.getMapKeys, Lynx.Except.guard, Erlang.erlang.«is_integer/1»,
        Erlang.erlang.«</2», Lynx.Except.andAlso, lt_decide, hlt, hnew]
    · have hpos : 0 < (c : Int) * k := Int.mul_pos (by omega) (by omega)
      have hlt : -(c : Int) * k < 0 := by rw [Int.neg_mul]; omega
      have hneg : -(-(c : Int) * k) = c * k := by rw [Int.neg_mul]; omega
      simp [Rounding.«to_decimal/1», Term.getMapKeys, Lynx.Except.guard, Erlang.erlang.«is_integer/1»,
        Erlang.erlang.«</2», Lynx.Except.andAlso, lt_decide, hlt, hneg, hnew, Erlang.erlang.«-/1»]
  · obtain ⟨e', rfl⟩ : ∃ e, E = .integer e := by
      apply integer_of
      revert hE
      unfold «exponent_or_integer?/3»
      split
      · exact absurd rfl none
      · intro h; simpa [Term.true] using h
    obtain rfl : e' = e := by simpa [«place_of/1», pure, Except.pure] using he
    have hnew := new3_eval s c e' hs (by omega)
    obtain rfl : X = dec s c e' := by
      simpa [«number/3», hnew] using hX.symm
    by_cases k1 : k = 1
    · subst k1; simp [Rounding.«multiply/2», Rounding.«to_decimal/1», dec, Term.getMapKeys, pure, Except.pure, bind, Except.bind]
    · simp [Rounding.«multiply/2», Rounding.«to_decimal/1», dec, Term.getMapKeys, k1, Erlang.erlang.«*/2», Erlang.erlang.«is_map/1»,
        Erlang.maps.«update/3», Term.mapLookup, Term.mapPut, Lynx.Except.guard, pure, Except.pure, bind, Except.bind]

/-- The options the two functions are given are the same ones. -/
theorem prioritised_eval (a b f g h : Option Int) (t : Option (Int × Int)) (c : Bool) (nearest mode priority o : Term)
    (ho : «rounding_options/4» (.tuple #[opt a, opt b]) nearest mode priority = .ok o) :
    ∃ e, (∀ pattern number, «resolve/5» o (givenT f g h) pattern (.tuple #[termsT t, flagT c]) number =
        Rounding.«parameters/4» e pattern (termsT t) number) ∧
      ∀ pattern number k layout,
        «prioritised/7» o (givenT f g h) pattern (.tuple #[termsT t, flagT c]) number k layout =
          Rounding.«prioritised_scientific/6» e pattern (termsT t) number k layout := by
  simp only [«rounding_options/4», pure, Except.pure, Except.ok.injEq] at ho
  subst ho
  let o : List (Term × Term) := [(.atom "min_significant_digits", opt a),
    (.atom "max_significant_digits", opt b), (.atom "round_nearest", nearest),
    (.atom "rounding_mode", mode), (.atom "rounding_priority", priority)]
  refine ⟨.map (Term.mapPut (.atom "fractional_digits") (opt (filled f g h (defaultDigits t c)).2.2)
      (Term.mapPut (.atom "max_fractional_digits") (opt (filled f g h (defaultDigits t c)).2.1)
        (Term.mapPut (.atom "min_fractional_digits") (opt (filled f g h (defaultDigits t c)).1) o))),
    fun pattern number => ?_, fun pattern number k layout => ?_⟩
  · simp only [«resolve/5», default_digits_eval, currency_fraction_eval, bind, Except.bind]
    rfl
  · have put : ∀ (key value : Term) (entries : List (Term × Term)),
        Erlang.maps.«put/3» key value (.map entries) = .ok (.map (Term.mapPut key value entries)) := fun _ _ _ => rfl
    simp only [«prioritised/7», default_digits_eval, currency_fraction_eval, bind, Except.bind]
    simp only [givenT, put, o]

/-- The code, from what its steps return. -/
theorem prioritised_code (O G A X K L q v M0 M1 r0 r1 T : Term) (x0 x1 : Int)
    (hmul : Rounding.«multiply/2» X K = .ok q) (hdec : Rounding.«to_decimal/1» q = .ok v)
    (hexp : Rounding.«exponent/2» v L = .ok (.integer x0)) (s0 : Rounding.«shift/2» v (.integer (-x0)) = .ok M0)
    (p0 : Rounding.«parameters/4» O G A M0 = .ok r0)
    (rm : Rounding.«rounded_mantissa/5» X K r0 (.atom "nil") L = .ok (.tuple #[T, .integer x1]))
    (s1 : Rounding.«shift/2» v (.integer (-x1)) = .ok M1) (p1 : Rounding.«parameters/4» O G A M1 = .ok r1) :
    Rounding.«prioritised_scientific/6» O G A X K L = .ok (.tuple #[r1, .integer x1]) := by
  by_cases eq : x1 = x0
  · subst eq
    obtain rfl : M0 = M1 := by rw [s0] at s1; exact Except.ok.inj s1
    obtain rfl : r0 = r1 := by rw [p0] at p1; exact Except.ok.inj p1
    simp [Rounding.«prioritised_scientific/6», hmul, hdec, hexp, s0, p0, rm, Erlang.erlang.«-/1», Erlang.erlang.«==/2»,
      pure, Except.pure]
  · simp [Rounding.«prioritised_scientific/6», hmul, hdec, hexp, s0, p0, rm, s1, p1, Erlang.erlang.«-/1»,
      Erlang.erlang.«==/2», Term.compare, eq, pure, Except.pure]

/-- The specification, from what its steps return. -/
theorem prioritised_specification (O F G A W U P Q S M0 M1 D y m r1 R x0 x1 u j : Term)
    (e0 : «mantissa_exponent/2» W S = .ok x0) (h0 : «mantissa/2» W x0 = .ok M0)
    (q0 : «resolve/5» O F G A M0 = .ok (.tuple #[D, y, m])) (hu : Erlang.erlang.«abs/1» U = .ok u)
    (hj : «place_of/1» P = .ok j)
    (rm : «mantissa_rounded/4» W (.tuple #[D, .tuple #[u, j], m]) Q S = .ok R)
    (e1 : «mantissa_exponent/2» R S = .ok x1) (h1 : «mantissa/2» W x1 = .ok M1) (q1 : «resolve/5» O F G A M1 = .ok r1) :
    «scientific_prioritised?/6» (.tuple #[r1, x1]) (.tuple #[O, F, G, A]) W (.tuple #[U, P]) Q S = .ok (.atom "true") := by
  simp [«scientific_prioritised?/6», e0, h0, q0, hu, hj, rm, e1, h1, q1, equal_self]

theorem bind_ok {x : Except Lynx.Exception Term} {a : Term} {f : Term → Except Lynx.Exception Term}
    {r : Except Lynx.Exception Term} (h : x = .ok a) (k : f a = r) : (x >>= f) = r := by
  subst h; exact k

/-- The law's statement, from what its steps return. -/
theorem prioritised_statement (s c E k a b f g h nu np mode priority du uu kc p q dl dh pu pp pr le gr pa N O I A X n e W U P r : Term)
    (hN : «nearest/2» nu np = .ok N) (ho : «rounding_options/4» (.tuple #[a, b]) N mode priority = .ok O)
    (hI : «step/2» pu pp = .ok I) (hu : «terms/2» du uu = .ok A) (hX : «number/3» s c E = .ok X)
    (code : «prioritised/7» O (.tuple #[f, g, h]) (.tuple #[.tuple #[p, q], .tuple #[dl, dh], I]) (.tuple #[A, kc]) X k
      (.tuple #[pr, le, gr, pa]) = .ok r)
    (hn : Erlang.erlang.«*/2» c k = .ok n) (he : «place_of/1» E = .ok e) (hW : Elixir.Decimal.«new/3» s n e = .ok W)
    (hi : «increment_given/3» (.tuple #[nu, np]) A (.tuple #[pu, pp]) = .ok (.tuple #[U, P]))
    (spec : «scientific_prioritised?/6» r (.tuple #[O, .tuple #[f, g, h], .tuple #[.tuple #[p, q], .tuple #[dl, dh], I],
      .tuple #[A, kc]]) W (.tuple #[U, P]) pr (.tuple #[le, gr]) = .ok (.atom "true")) :
    «scientific_prioritised:ensures/26» s c E k a b f g h nu np mode priority du uu kc p q dl dh pu pp pr le gr pa =
      .ok (.atom "true") := by
  unfold «scientific_prioritised:ensures/26»
  exact bind_ok hN (bind_ok ho (bind_ok hI (bind_ok hu (bind_ok hX (bind_ok code (bind_ok hN (bind_ok ho (bind_ok hI
    (bind_ok hu (bind_ok hn (bind_ok he (bind_ok hW (bind_ok hu (bind_ok hi spec))))))))))))))

theorem scientific_prioritised_holds (s : Int) (c : Nat) (E : Term) (k : Int) (hs : s = 1 ∨ s = -1) (hk : 1 ≤ k)
    (hE : «exponent_or_integer?/3» E (.integer s) (.integer c) = .ok (.atom "true"))
    (a b f g h : Option Int) (nu np N : Term) (hN : «nearest/2» nu np = .ok N)
    (given : nu = .atom "nil" ∨ «step?/2» nu np = .ok (.atom "true")) (mode : Term) (m : String)
    (hz : Rounding.«mode/1» mode = .ok (.atom m)) (hm : Seven m) (priority : Term)
    (hP : (priority = .atom "nil" ∨ priority = .atom "auto") ∨
      (priority = .atom "more_precision" ∨ priority = .atom "less_precision"))
    (du uu : Term) (t : Option (Int × Int)) (hu : «terms/2» du uu = .ok (termsT t))
    (ht : ∀ d u, t = some (d, u) → 0 ≤ d ∧ 1 ≤ u) (kc : Bool) (p q dl dh : Int)
    (hpq : (p = 0 ∧ q = 0) ∨ (1 ≤ p ∧ p ≤ q)) (h0 : 0 ≤ dl) (h1 : dl ≤ dh)
    (ha : ∀ x, a = some x → 1 ≤ x ∧ x ≤ 21) (hb : ∀ x, b = some x → 1 ≤ x ∧ x ≤ 21)
    (hab : ∀ x y, a = some x → b = some y → x ≤ y) (hf : ∀ x, f = some x → 0 ≤ x) (hg : ∀ x, g = some x → 0 ≤ x)
    (hh : ∀ x, h = some x → 0 ≤ x)
    (order : ((priority = .atom "nil" ∨ priority = .atom "auto") ∧ (a ≠ none ∨ b ≠ none)) ∨
      ∀ x y, f.or h = some x → g.or h = some y → x ≤ y)
    (pu pp I : Term) (hp : «step?/2» pu pp = .ok (.atom "true")) (hI : «step/2» pu pp = .ok I)
    (precision leading grouping padding : Term) (hL : «layout?/4» precision leading grouping padding = .ok (.atom "true")) :
    «scientific_prioritised:ensures/26» (.integer s) (.integer c) E (.integer k) (opt a) (opt b) (opt f) (opt g) (opt h)
      nu np mode priority du uu (flagT kc) (.integer p) (.integer q) (.integer dl) (.integer dh) pu pp
      precision leading grouping padding = .ok (.atom "true") := by
  obtain ⟨pr, le, gr, pa, rfl, rfl, rfl, rfl, hx, hy, hw, hv⟩ := layout_of _ _ _ _ hL
  obtain ⟨e, he⟩ : ∃ e : Int, «place_of/1» E = .ok (.integer e) := by
    obtain ⟨X, V, e, -, n2, -⟩ := number_eval s c k E (.atom "nil") (.integer 0) 0 0 m hm hs hk (by rfl) hE
    exact ⟨e, n2⟩
  obtain ⟨X, hX⟩ : ∃ X, «number/3» (.integer s) (.integer c) E = .ok X := by
    obtain ⟨X, V, e, n1, -⟩ := number_eval s c k E (.atom "nil") (.integer 0) 0 0 m hm hs hk (by rfl) hE
    exact ⟨X, n1⟩
  obtain ⟨n, hn⟩ := Int.eq_ofNat_of_zero_le (show (0 : Int) ≤ c * k from Int.mul_nonneg (by omega) (by omega))
  obtain ⟨width, -, w2⟩ := width_eval n (by omega)
  have value := multiplied_eval s c k E X e hs hk hE hX he
  rw [hn] at value
  obtain ⟨x0, y1, y2, -⟩ := exponent_eval s n e pr le gr pa hw
  rw [← exponent_sign s n e _] at y1
  have resolved := fun x : Int => resolved_rounding_parts (dec s n (e - x)) (placed_decimal s n (e - x) hs) a b f g h nu np N
    hN given mode m hz hm priority hP du uu t hu ht kc p q dl dh hpq h0 h1 ha hb hab hf hg hh order pu pp I hp hI
  obtain ⟨o, pattern, D, y, U, P, ho, rfl, r1, r2, r3, r4, r5⟩ := resolved x0
  obtain ⟨opts, same, prioritised⟩ := prioritised_eval a b f g h t kc N mode priority o ho
  obtain ⟨J, z, j, increment⟩ := step_of U P r4
  obtain rfl : J = y := by have := increment.given; rw [r5] at this; exact (Except.ok.inj this).symm
  obtain ⟨M, fraction, lo, hi, f', g', h', digits⟩ := mantissa_digits_of D (by simpa [Term.true] using r2)
  obtain ⟨X', V, e', n1, n2, n3, n4, n5⟩ := number_eval s c k E D J z.natAbs j m hm hs hk increment.exact hE
  obtain rfl : X' = X := by rw [hX] at n1; exact (Except.ok.inj n1).symm
  obtain rfl : e' = e := by rw [he] at n2; simpa using n2.symm
  rw [hn] at n5
  obtain ⟨T, R, x1, m1, m2, m3⟩ := mantissa_rounded_eval s n e' k X' V D J M width lo hi j z.natAbs fraction f' g' h'
    pr le gr pa m hm hs digits hx hw hv (by omega) n3 n4 n5 w2
  obtain ⟨o', pattern', D', y', -, -, ho', rfl, q1, -⟩ := resolved x1
  obtain rfl : o' = o := by rw [ho] at ho'; exact (Except.ok.inj ho').symm
  have habsu : Erlang.erlang.«abs/1» U = .ok (.integer z.natAbs) := by rw [increment.units]; simp [Erlang.erlang.«abs/1»]
  have hnew := new3_eval s n e' hs (by omega)
  have mantissas : ∀ x : Int, «mantissa/2» (dec s n e') (.integer x) = .ok (dec s n (e' - x)) := by
    intro x
    have := new3_eval s n (e' - x) hs (by omega)
    simp [«mantissa/2», dec, Term.getMapKeys, Erlang.erlang.«-/2»] at this ⊢
    exact this
  have p1 := same (.tuple #[.tuple #[.integer p, .integer q], .tuple #[.integer dl, .integer dh], I]) (dec s n (e' - x0))
  have p2 := same (.tuple #[.tuple #[.integer p, .integer q], .tuple #[.integer dl, .integer dh], I]) (dec s n (e' - x1))
  rw [r1] at p1
  rw [q1] at p2
  have code : «prioritised/7» o' (givenT f g h) (.tuple #[.tuple #[.integer p, .integer q], .tuple #[.integer dl, .integer dh], I])
      (.tuple #[termsT t, flagT kc]) X' (.integer k) (layoutT pr le gr pa) =
      .ok (.tuple #[.tuple #[D', y', .atom m], .integer x1]) := by
    rw [prioritised]
    generalize hq : Rounding.«multiply/2» X' (.integer k) = q at value
    cases q with
    | error _ => simp [bind, Except.bind] at value
    | ok q =>
      simp only [bind, Except.bind] at value
      exact prioritised_code _ _ _ _ _ _ q _ _ _ _ _ T x0 x1 hq value y1 (shift_signed s n e' (-x0)) p1.symm m1
        (shift_signed s n e' (-x1)) p2.symm
  have spec : «scientific_prioritised?/6» (.tuple #[.tuple #[D', y', .atom m], .integer x1])
      (.tuple #[o', givenT f g h, .tuple #[.tuple #[.integer p, .integer q], .tuple #[.integer dl, .integer dh], I],
        .tuple #[termsT t, flagT kc]]) (dec s n e') (.tuple #[U, P]) (.integer pr) (shapeT le gr) = .ok (.atom "true") := by
    exact prioritised_specification _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ y2 (mantissas x0) r1 habsu increment.place m2 m3
      (mantissas x1) q1
  have hmul : Erlang.erlang.«*/2» (.integer c) (.integer k) = .ok (.integer n) := by
    simp [Erlang.erlang.«*/2», hn]
  exact prioritised_statement _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ hN ho hI hu hX
    code hmul he hnew r3 spec

end Elixir.Localize.Utils.DecimalLawsTest
