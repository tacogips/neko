namespace Neko

-- A row-major array has exactly width * height cells.
theorem address (x y w h : Nat) (hx : x < w) (hy : y < h) :
    y * w + x < h * w := by
  have h1 := Nat.mul_le_mul_right w (show y + 1 ≤ h from hy)
  rw [Nat.add_mul, Nat.one_mul] at h1
  omega

theorem split (w requested : Nat) :
    min w requested + (w - min w requested) = w := by omega

theorem wide (x right width : Nat) (end_ok : right ≤ width) (fits : x + 2 ≤ right) :
    x < width ∧ x + 1 < width := by omega

-- An update is acknowledged only after all writes succeed. Failure forces
-- the next attempt to repaint even cells unchanged since the last success.
def patch {α : Type} [DecidableEq α] (old next : α) (dirty : Bool) : Option α :=
  if dirty || old != next then some next else none

theorem clean {α : Type} [DecidableEq α] (old next : α) :
    patch old next false = none ↔ old = next := by simp [patch]

theorem reconstruct {α : Type} [DecidableEq α] (old next : α) (dirty : Bool) :
    (patch old next dirty).getD old = next := by
  by_cases same : old = next <;> simp [patch, same] <;> cases dirty <;> simp

theorem repair {α : Type} [DecidableEq α] (old next actual : α) :
    (patch old next true).getD actual = next := by simp [patch]

end Neko

-- The stored selection, stored origin, and returned half-open interval.
def Neko.visible_signed_state (selected count rows first : Int) : Int × Int × Int × Int :=
  if count ≤ 0 then (0, 0, 0, 0)
  else
    let i := min (max selected 0) (count - 1)
    if rows ≤ 0 then (i, first, 0, 0)
    else
      let length := min count rows
      let top := min (max first (max 0 (i + 1 - length))) (min i (count - length))
      (i, top, top, top + length)

theorem Neko.visible_signed_transition (selected count rows first : Int) :
    let (selection, origin, lo, hi) := Neko.visible_signed_state selected count rows first
    (count ≤ 0 → selection = 0 ∧ origin = 0 ∧ lo = 0 ∧ hi = 0) ∧
    (0 < count → rows ≤ 0 →
      selection = min (max selected 0) (count - 1) ∧
      0 ≤ selection ∧ selection < count ∧ origin = first ∧ lo = 0 ∧ hi = 0) ∧
    (0 < count → 0 < rows →
      selection = min (max selected 0) (count - 1) ∧
      0 ≤ selection ∧ selection < count ∧ origin = lo ∧
      0 ≤ lo ∧ lo ≤ selection ∧ selection < hi ∧ hi ≤ count ∧
      hi - lo = min count rows ∧ 0 < hi - lo ∧
      (max 0 (selection + 1 - min count rows) ≤ first →
       first ≤ min selection (count - min count rows) → origin = first)) := by
  by_cases hc : count ≤ 0
  · simp [Neko.visible_signed_state, hc]
    omega
  · by_cases hr : rows ≤ 0
    · simp [Neko.visible_signed_state, hc, hr]
      omega
    · simp [Neko.visible_signed_state, hc, hr]
      omega
