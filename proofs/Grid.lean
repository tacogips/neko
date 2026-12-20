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

-- Keeping a selected row visible after a resize or a shorter data set.
theorem Neko.visible (i n h old : Nat) (valid : i < n) (rows : 0 < h) :
    let top := min (min i (n - h)) (max old (i + 1 - h))
    top ≤ i ∧ i < top + h ∧ top + min n h ≤ n := by
  dsimp
  omega
