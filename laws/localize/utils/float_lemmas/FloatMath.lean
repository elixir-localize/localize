module

@[expose] public section

/-!
The integer arithmetic of the shortest decimal of a float, apart from the
translated code. A decimal `c * 10^q` and a number of quarters `b * 2^k` are
compared as `c * N` and `b * D`, where `N = 10^q⁺ * 2^(-k)⁺` and
`D = 2^k⁺ * 10^(-q)⁺` (`pw`). With those, `lowest` and `highest` find the
coefficients whose decimals lie inside an interval, and `rounded` the one
nearest a value, ties to even.
-/

namespace Localize.FloatMath

/-- A power with a non-positive exponent taken as one, as `power/2` takes it. -/
def pw (b n : Int) : Int := if 0 < n then b ^ n.toNat else 1

theorem pw_pos {b : Int} (n : Int) (hb : 0 < b) : 0 < pw b n := by
  unfold pw; split
  · exact Int.pow_pos hb
  · decide

def above (o : Ordering) (incl : Bool) : Bool := o == .gt || (o == .eq && incl)
def below (o : Ordering) (incl : Bool) : Bool := o == .lt || (o == .eq && incl)

def lowest (a n : Int) (incl : Bool) : Int := if incl then (a + n - 1).tdiv n else a.tdiv n + 1
def highest (b n : Int) (incl : Bool) : Int := if incl then b.tdiv n else (b - 1).tdiv n

theorem compare_gt {x y : Int} : compare x y = .gt ↔ y < x := Int.compare_eq_gt
theorem compare_lt {x y : Int} : compare x y = .lt ↔ x < y := Int.compare_eq_lt
theorem compare_eq {x y : Int} : compare x y = .eq ↔ x = y := Int.compare_eq_eq

theorem above_iff (x y : Int) (incl : Bool) :
    above (compare x y) incl = true ↔ (y < x ∨ (x = y ∧ incl = true)) := by
  unfold above
  rcases Int.lt_trichotomy x y with h | h | h
  · have : compare x y = .lt := compare_lt.mpr h
    simp [this]; omega
  · have : compare x y = .eq := compare_eq.mpr h
    simp [h]
  · have : compare x y = .gt := compare_gt.mpr h
    simp [this, h]

theorem below_iff (x y : Int) (incl : Bool) :
    below (compare x y) incl = true ↔ (x < y ∨ (x = y ∧ incl = true)) := by
  unfold below
  rcases Int.lt_trichotomy x y with h | h | h
  · have : compare x y = .lt := compare_lt.mpr h
    simp [this, h]
  · have : compare x y = .eq := compare_eq.mpr h
    simp [h]
  · have : compare x y = .gt := compare_gt.mpr h
    simp [this]; omega

theorem mul_succ (c n : Int) : (c + 1) * n = c * n + n := by
  rw [Int.add_mul, Int.one_mul]

/-- The coefficients at or above `lowest` are those whose decimals are above
the lower bound `a`, or at it when it is inclusive. -/
theorem lowest_iff {a n : Int} (incl : Bool) (hn : 0 < n) (ha : 0 ≤ a) (c : Int) :
    lowest a n incl ≤ c ↔ (a < c * n ∨ (c * n = a ∧ incl = true)) := by
  unfold lowest
  cases incl
  · simp only [Bool.false_eq_true, ↓reduceIte, and_false, or_false]
    rw [Int.tdiv_eq_ediv_of_nonneg ha]
    have := @Int.ediv_lt_iff_lt_mul a c n hn
    omega
  · simp only [↓reduceIte, and_true]
    rw [Int.tdiv_eq_ediv_of_nonneg (by omega)]
    have h1 := @Int.le_ediv_iff_mul_le (c + 1) (a + n - 1) n hn
    rw [mul_succ] at h1
    constructor
    · intro hc
      by_cases hlt : (a + n - 1) / n < c
      · have h2 := (@Int.ediv_lt_iff_lt_mul (a + n - 1) c n hn).mp hlt
        omega
      · have : c = (a + n - 1) / n := by omega
        have h3 := (@Int.le_ediv_iff_mul_le c (a + n - 1) n hn).mp (by omega)
        have h4 : ¬ (c + 1 ≤ (a + n - 1) / n) := by omega
        rw [h1] at h4
        omega
    · intro hc
      have h5 : ¬ (c + 1 ≤ (a + n - 1) / n) := by rw [h1]; omega
      omega

/-- The coefficients at or below `highest` are those whose decimals are below
the upper bound `b`, or at it when it is inclusive. -/
theorem highest_iff {b n : Int} (incl : Bool) (hn : 0 < n) (hb : 1 ≤ b) (c : Int) :
    c ≤ highest b n incl ↔ (c * n < b ∨ (c * n = b ∧ incl = true)) := by
  unfold highest
  cases incl
  · simp only [Bool.false_eq_true, ↓reduceIte, and_false, or_false]
    rw [Int.tdiv_eq_ediv_of_nonneg (by omega)]
    rw [Int.le_ediv_iff_mul_le hn]
    omega
  · simp only [↓reduceIte, and_true]
    rw [Int.tdiv_eq_ediv_of_nonneg (by omega)]
    rw [Int.le_ediv_iff_mul_le hn]
    omega

def rounded (w n : Int) : Int :=
  if 2 * w.tmod n < n then w.tdiv n
  else if 2 * w.tmod n > n then w.tdiv n + 1
  else if (w.tdiv n).tmod 2 = 0 then w.tdiv n else w.tdiv n + 1

def clamp (x lo hi : Int) : Int := if x < lo then lo else if x > hi then hi else x

theorem mul_le_of_le {a b n : Int} (h : a ≤ b) (hn : 0 < n) : a * n ≤ b * n :=
  Int.mul_le_mul_of_nonneg_right h (by omega)

/-- The coefficient `clamp (rounded w n) lo hi` is inside `[lo, hi]`, and
neither coefficient beside it inside is nearer `w / n`, ties to even: the one
above is nearer when `w / n` is above their midpoint, `2 * w > (2c + 1) * n`. -/
theorem closest_spec {w n lo hi : Int} (hn : 0 < n) (hw : 0 ≤ w) (hlh : lo ≤ hi) :
    let c := clamp (rounded w n) lo hi
    lo ≤ c ∧ c ≤ hi ∧
      (c + 1 ≤ hi → (2 * w < (2 * c + 1) * n ∨ ((2 * c + 1) * n = 2 * w ∧ c % 2 = 0))) ∧
      (lo ≤ c - 1 → ((2 * c - 1) * n < 2 * w ∨ ((2 * c - 1) * n = 2 * w ∧ c % 2 = 0))) := by
  intro c
  have hq : w.tdiv n = w / n := Int.tdiv_eq_ediv_of_nonneg hw
  have hr : w.tmod n = w % n := Int.tmod_eq_emod_of_nonneg hw
  have hdecomp : w % n + n * (w / n) = w := Int.emod_add_mul_ediv w n
  have hm0 : 0 ≤ w % n := Int.emod_nonneg w (by omega)
  have hm1 : w % n < n := Int.emod_lt_of_pos w hn
  have hf0 : 0 ≤ w / n := Int.ediv_nonneg hw (by omega)
  generalize hf : w / n = f at *
  generalize hm : w % n = m at *
  have hfn : n * f = f * n := Int.mul_comm n f
  have two_c (x : Int) : (2 * x + 1) * n = 2 * (x * n) + n := by
    rw [Int.add_mul, Int.mul_assoc, Int.one_mul]
  have two_c' (x : Int) : (2 * x - 1) * n = 2 * (x * n) - n := by
    rw [Int.sub_mul, Int.mul_assoc, Int.one_mul]
  have succ_n : (f + 1) * n = f * n + n := mul_succ f n
  have hround : rounded w n = f ∨ rounded w n = f + 1 := by
    unfold rounded; rw [hq, hr]; split
    · exact Or.inl rfl
    · split
      · exact Or.inr rfl
      · split <;> simp
  -- What the rounding chose, against the midpoint.
  have hbelow : rounded w n = f → (2 * m < n ∨ (2 * m = n ∧ f % 2 = 0)) := by
    intro h
    unfold rounded at h; rw [hq, hr] at h
    by_cases a : 2 * m < n
    · exact Or.inl a
    · simp only [a, ↓reduceIte] at h
      by_cases b : 2 * m > n
      · simp only [b, ↓reduceIte] at h; omega
      · simp only [b, ↓reduceIte] at h
        by_cases e : f.tmod 2 = 0
        · right; rw [Int.tmod_eq_emod_of_nonneg hf0] at e; omega
        · simp only [e, ↓reduceIte] at h; omega
  have habove : rounded w n = f + 1 → (2 * m > n ∨ (2 * m = n ∧ (f + 1) % 2 = 0)) := by
    intro h
    unfold rounded at h; rw [hq, hr] at h
    by_cases a : 2 * m < n
    · simp only [a, ↓reduceIte] at h; omega
    · simp only [a, ↓reduceIte] at h
      by_cases b : 2 * m > n
      · exact Or.inl b
      · simp only [b, ↓reduceIte] at h
        by_cases e : f.tmod 2 = 0
        · simp only [e, ↓reduceIte] at h; omega
        · right; rw [Int.tmod_eq_emod_of_nonneg hf0] at e; omega
  have hcmem : lo ≤ c ∧ c ≤ hi := by
    simp only [c, clamp]; split
    · omega
    · split <;> omega
  refine ⟨hcmem.1, hcmem.2, ?_, ?_⟩
  · intro hup
    rw [two_c]
    -- `c` is the rounding, or `lo` above it.
    simp only [c, clamp] at hup ⊢
    by_cases hlo : rounded w n < lo
    · simp only [hlo, ↓reduceIte] at hup ⊢
      have : f + 1 ≤ lo := by omega
      have := mul_le_of_le this hn
      left; omega
    · simp only [hlo, ↓reduceIte] at hup ⊢
      by_cases hhi : rounded w n > hi
      · simp only [hhi, ↓reduceIte] at hup; omega
      · simp only [hhi, ↓reduceIte] at hup ⊢
        rcases hround with h | h
        · rw [h]; rcases hbelow h with b | b
          · left; omega
          · right; omega
        · rw [h, succ_n]; left; omega
  · intro hdown
    rw [two_c']
    simp only [c, clamp] at hdown ⊢
    by_cases hlo : rounded w n < lo
    · simp only [hlo, ↓reduceIte] at hdown; omega
    · simp only [hlo, ↓reduceIte] at hdown ⊢
      by_cases hhi : rounded w n > hi
      · simp only [hhi, ↓reduceIte] at hdown ⊢
        have : hi ≤ f := by omega
        have := mul_le_of_le this hn
        left; omega
      · simp only [hhi, ↓reduceIte] at hdown ⊢
        rcases hround with h | h
        · rw [h]; left; omega
        · rw [h, succ_n]; rcases habove h with b | b
          · left; omega
          · right; omega

/-- `c * 10^q` lies inside the interval `[L, H]` of quarters, scaled. -/
def Ins (N D L H : Int) (incl : Bool) (c : Int) : Prop :=
  (L * D < c * N ∨ (c * N = L * D ∧ incl = true)) ∧ (c * N < H * D ∨ (c * N = H * D ∧ incl = true))

/-- Twice the value is `8 * s` quarters; the coefficient beside `c` is nearer
it, or as near and `c` odd, as `preferred` refuses. -/
def Pref (o target : Ordering) (c : Int) : Prop := o = target ∨ (o = .eq ∧ c % 2 = 0)

def Valid (N D N' D' s L H : Int) (incl : Bool) (c : Int) : Prop :=
  0 < c ∧ Ins N D L H incl c ∧ ¬ Ins N' D' L H incl (c / 10) ∧ ¬ Ins N' D' L H incl (c / 10 + 1) ∧
    (Ins N D L H incl (c + 1) → Pref (compare ((2 * c + 1) * N) (8 * s * D)) .gt c) ∧
    (Ins N D L H incl (c - 1) → Pref (compare ((2 * c - 1) * N) (8 * s * D)) .lt c)

theorem ins_iff {N D L H : Int} (incl : Bool) (hN : 0 < N) (hL : 0 ≤ L * D) (hH : 1 ≤ H * D)
    (c : Int) :
    Ins N D L H incl c ↔ lowest (L * D) N incl ≤ c ∧ c ≤ highest (H * D) N incl := by
  rw [lowest_iff incl hN hL, highest_iff incl hN hH]
  unfold Ins
  exact Iff.rfl

/-- With a scale at least the interval's width apart, a coefficient lies
inside it. -/
theorem has_at_fine {N D L H : Int} (incl : Bool) (hN : 0 < N) (hND : N ≤ D) (hgap : L + 3 ≤ H) : ∃ c, Ins N D L H incl c := by
  refine ⟨L * D / N + 1, ?_⟩
  have h1 := (@Int.ediv_lt_iff_lt_mul (L * D) (L * D / N + 1) N hN).mp (by omega)
  have h2 : (L * D / N + 1) * N ≤ L * D + N := by
    rw [mul_succ]
    have := Int.emod_add_mul_ediv (L * D) N
    have := Int.emod_nonneg (L * D) (by omega : N ≠ 0)
    have := Int.mul_comm N (L * D / N)
    omega
  have h3 : L * D + 3 * D ≤ H * D := by
    have := Int.mul_le_mul_of_nonneg_right hgap (by omega : (0:Int) ≤ D)
    rw [Int.add_mul] at this; omega
  unfold Ins
  constructor
  · exact Or.inl h1
  · left; omega

/-- With a scale above the interval's upper bound and a positive lower bound,
no coefficient lies inside it. -/
theorem none_at_coarse {N D L H : Int} (incl : Bool) (hHN : H * D < N) (hL : 0 < L * D)
    (c : Int) : ¬ Ins N D L H incl c := by
  unfold Ins
  rintro ⟨a, b⟩
  by_cases hc : c ≤ 0
  · have : c * N ≤ 0 := Int.mul_nonpos_of_nonpos_of_nonneg hc (by omega)
    rcases a with a | ⟨a, _⟩ <;> omega
  · have : 1 * N ≤ c * N := mul_le_of_le (by omega) (by omega)
    rw [Int.one_mul] at this
    rcases b with b | ⟨b, _⟩ <;> omega

/-- The coefficient nearest the value among those inside, when some is and
none is at the next power of ten, is the shortest decimal. -/
theorem closest_valid {N D N' D' s L H : Int} (incl : Bool) (hN : 0 < N) (hD : 0 < D)
    (hL : 0 < L) (hH : 1 ≤ H) (hs : 0 ≤ s)
    (has : ∃ c, Ins N D L H incl c) (none : ∀ c, ¬ Ins N' D' L H incl c) :
    Valid N D N' D' s L H incl
      (clamp (rounded (4 * s * D) N) (lowest (L * D) N incl) (highest (H * D) N incl)) := by
  have hLD : 0 < L * D := Int.mul_pos hL hD
  have hHD : 1 ≤ H * D := by
    have := Int.mul_le_mul_of_nonneg_right hH (by omega : (0:Int) ≤ D); omega
  have hw : 0 ≤ 4 * s * D := Int.mul_nonneg (by omega) (by omega)
  obtain ⟨c0, hc0⟩ := has
  have hiff := ins_iff (L := L) (H := H) incl hN (by omega) hHD
  have hlh := (hiff c0).mp hc0
  obtain ⟨m1, m2, up, down⟩ := closest_spec hN hw (Int.le_trans hlh.1 hlh.2)
  generalize clamp (rounded (4 * s * D) N) (lowest (L * D) N incl) (highest (H * D) N incl) = c at *
  have hinside : Ins N D L H incl c := (hiff c).mpr ⟨m1, m2⟩
  have hpos : 0 < c := by
    by_cases hc : c ≤ 0
    · have : c * N ≤ 0 := Int.mul_nonpos_of_nonpos_of_nonneg hc (by omega)
      rcases hinside.1 with a | ⟨a, _⟩ <;> omega
    · omega
  have twice : 2 * (4 * s * D) = 8 * s * D := by
    rw [← Int.mul_assoc, ← Int.mul_assoc]; rfl
  refine ⟨hpos, hinside, none _, none _, ?_, ?_⟩
  · intro h
    have h' := (hiff (c + 1)).mp h
    rcases up h'.2 with a | ⟨a, b⟩
    · left; rw [← twice]; exact compare_gt.mpr a
    · right; exact ⟨compare_eq.mpr (by rw [← twice]; exact a), b⟩
  · intro h
    have h' := (hiff (c - 1)).mp h
    rcases down h'.1 with a | ⟨a, b⟩
    · left; rw [← twice]; exact compare_lt.mpr a
    · right; exact ⟨compare_eq.mpr (by rw [← twice]; exact a), b⟩

/-- The scale of `10^q` against quarters `2^k`: `c * 10^q` is compared with
`b * 2^k` as `c * Nq k q` with `b * Dq k q`. -/
def Nq (k q : Int) : Int := pw 10 q * pw 2 (-k)
def Dq (k q : Int) : Int := pw 2 k * pw 10 (-q)

theorem Nq_pos (k q : Int) : 0 < Nq k q := Int.mul_pos (pw_pos q (by decide)) (pw_pos (-k) (by decide))
theorem Dq_pos (k q : Int) : 0 < Dq k q := Int.mul_pos (pw_pos k (by decide)) (pw_pos (-q) (by decide))

/-- The place the search starts above. -/
def topPlace (k : Int) : Int := if 0 ≤ k then (k + 57).tdiv 3 else 19

/-- The place at which some coefficient is inside. -/
def bottomPlace (k : Int) : Int := if 0 ≤ k then 0 else k

theorem pw_nonpos (b n : Int) (h : n ≤ 0) : pw b n = 1 := by
  unfold pw; simp only [show ¬ 0 < n by omega, ↓reduceIte]

theorem pw_of_pos (b n : Int) (h : 0 < n) : pw b n = b ^ n.toNat := by
  unfold pw; simp only [h, ↓reduceIte]

theorem pw_nonneg_eq (b n : Int) (h : 0 ≤ n) : pw b n = b ^ n.toNat := by
  unfold pw; split
  · rfl
  · have : n = 0 := by omega
    subst this; simp

theorem top_coarse (k s : Int) (hs : s ≤ 2 ^ 53 - 1) (hs0 : 0 ≤ s) :
    (4 * s + 2) * Dq k (topPlace k) < Nq k (topPlace k) := by
  unfold Dq Nq topPlace
  by_cases hk : 0 ≤ k
  · simp only [hk, ↓reduceIte]
    rw [Int.tdiv_eq_ediv_of_nonneg (by omega)]
    have hq : 19 ≤ (k + 57) / 3 := by omega
    rw [pw_nonpos 2 (-k) (by omega), pw_nonpos 10 (-((k + 57) / 3)) (by omega),
      pw_nonneg_eq 2 k hk, pw_of_pos 10 _ (by omega), Int.mul_one, Int.mul_one]
    generalize hq' : ((k + 57) / 3).toNat = qn
    generalize hk' : k.toNat = kn
    have h3 : kn + 55 ≤ 3 * qn := by omega
    have hn : 2 ^ (55 + kn) ≤ 10 ^ qn := by
      calc 2 ^ (55 + kn) ≤ 2 ^ (3 * qn) := Nat.pow_le_pow_right (by decide) (by omega)
        _ = 8 ^ qn := by rw [Nat.pow_mul]
        _ ≤ 10 ^ qn := Nat.pow_le_pow_left (by decide) qn
    have hi : (2 : Int) ^ (55 + kn) ≤ 10 ^ qn := by exact_mod_cast hn
    rw [Int.pow_add] at hi
    have hpos : (0 : Int) < 2 ^ kn := Int.pow_pos (by decide)
    have : (4 * s + 2) * 2 ^ kn < 2 ^ 55 * 2 ^ kn :=
      Int.mul_lt_mul_of_pos_right (by omega) hpos
    omega
  · simp only [hk, ↓reduceIte]
    rw [pw_nonpos 2 k (by omega), pw_nonpos 10 (-19) (by omega), pw_of_pos 2 (-k) (by omega),
      pw_of_pos 10 19 (by omega)]
    have hpos : (1 : Int) ≤ 2 ^ (-k).toNat := Int.pow_pos (by decide)
    have : (10 : Int) ^ (19 : Int).toNat * 1 ≤ 10 ^ (19 : Int).toNat * 2 ^ (-k).toNat :=
      Int.mul_le_mul_of_nonneg_left hpos (by decide)
    simp only [Int.mul_one] at this ⊢
    have : (10 : Int) ^ (19 : Int).toNat = 10000000000000000000 := by decide
    omega

theorem bottom_fine (k : Int) : Nq k (bottomPlace k) ≤ Dq k (bottomPlace k) := by
  unfold Dq Nq bottomPlace
  by_cases hk : 0 ≤ k
  · simp only [hk, ↓reduceIte]
    rw [pw_nonpos 10 0 (by omega), pw_nonpos 2 (-k) (by omega), pw_nonpos 10 (-0) (by omega)]
    have := pw_pos k (by decide : (0:Int) < 2)
    omega
  · simp only [hk, ↓reduceIte]
    rw [pw_nonpos 10 k (by omega), pw_nonpos 2 k (by omega), pw_of_pos 2 (-k) (by omega),
      pw_of_pos 10 (-k) (by omega), Int.one_mul, Int.one_mul]
    exact_mod_cast Nat.pow_le_pow_left (by decide : 2 ≤ 10) (-k).toNat

theorem bottom_below_top (k : Int) : bottomPlace k ≤ topPlace k - 1 := by
  unfold bottomPlace topPlace
  by_cases hk : 0 ≤ k
  · simp only [hk, ↓reduceIte]; rw [Int.tdiv_eq_ediv_of_nonneg (by omega)]; omega
  · simp only [hk, ↓reduceIte]; omega

end Localize.FloatMath
