//// Geometry for the Landscape Mode extension: turning curves, arcs, and hills
//// into the lists of points that the canvas draws.

import gleam/float
import gleam/int
import gleam/list
import shape.{type Point, Point}

@external(javascript, "./math_ffi.mjs", "sin")
fn sin(radians: Float) -> Float

@external(javascript, "./math_ffi.mjs", "cos")
fn cos(radians: Float) -> Float

const pi = 3.141592653589793

/// The world's size in Landscape Mode: x from -800 to 800, y from -450 to 450.
pub const wide_width = 1600.0

pub const wide_height = 900.0

/// The usual square world: x and y from -500 to 500.
pub const square_size = 1000.0

/// How many straight segments a curve is drawn with. Enough to look smooth at
/// full-canvas size while staying cheap to redraw every frame.
const curve_segments = 32

/// The points along the quadratic Bézier curve from a to b, bending toward the
/// control point c: B(t) = (1-t)²a + 2(1-t)t·c + t²b for t from 0 to 1.
pub fn curve_points(a: Point, c: Point, b: Point) -> List(Point) {
  list.map(indices(curve_segments), fn(i) {
    let t = int.to_float(i) /. int.to_float(curve_segments)
    let u = 1.0 -. t
    Point(
      u *. u *. a.x +. 2.0 *. u *. t *. c.x +. t *. t *. b.x,
      u *. u *. a.y +. 2.0 *. u *. t *. c.y +. t *. t *. b.y,
    )
  })
}

/// The points along the arc of the circle around center from angle `from` to
/// angle `to`, in degrees counterclockwise on screen. The canvas's y grows
/// downward, so going "up" (90°) means subtracting from y.
pub fn arc_points(
  center: Point,
  radius: Float,
  from: Float,
  to: Float,
) -> List(Point) {
  // About one segment per 5°, so big arcs stay smooth and small ones cheap.
  let segments = int.max(8, float.round(float.absolute_value(to -. from) /. 5.0))
  list.map(indices(segments), fn(i) {
    let degrees =
      from +. { to -. from } *. int.to_float(i) /. int.to_float(segments)
    let radians = degrees *. pi /. 180.0
    Point(center.x +. radius *. cos(radians), center.y -. radius *. sin(radians))
  })
}

/// The corners of a filled ridge of hills across the whole canvas: a smooth,
/// random top edge that sits on the line y and rises up to height above it,
/// closed off along the bottom of the canvas. The same seed always gives the
/// same ridge.
pub fn hills_points(seed: Int, y: Float, height: Float) -> List(Point) {
  // Three sine waves of different lengths, with lengths and phases picked by
  // the seed, add up to a natural-looking ridge: one long swell, medium hills,
  // and small bumps.
  let #(r1, s1) = next_random(seed)
  let #(r2, s2) = next_random(s1)
  let #(r3, s3) = next_random(s2)
  let #(r4, s4) = next_random(s3)
  let #(r5, s5) = next_random(s4)
  let #(r6, _) = next_random(s5)
  let wave = fn(x: Float, wavelength: Float, phase: Float) {
    sin(x /. wavelength *. 2.0 *. pi +. phase *. 2.0 *. pi)
  }
  let left = wide_width /. -2.0
  let right = wide_width /. 2.0
  let step = 20.0
  let count = float.round({ right -. left } /. step)
  let ridge =
    list.map(indices(count), fn(i) {
      let x = left +. int.to_float(i) *. step
      // Each wave is in [-1, 1]; the weighted sum is scaled back into [0, 1].
      let sum =
        wave(x, 900.0 +. 900.0 *. r1, r2)
        +. 0.5
        *. wave(x, 300.0 +. 300.0 *. r3, r4)
        +. 0.2
        *. wave(x, 90.0 +. 90.0 *. r5, r6)
      let rise = { sum /. 1.7 +. 1.0 } /. 2.0
      Point(x, y -. height *. rise)
    })
  // Fill down past the bottom of either canvas shape.
  let bottom = square_size /. 2.0
  list.flatten([[Point(left, bottom)], ridge, [Point(right, bottom)]])
}

// The ints from 0 to n, inclusive: one per point of an n-segment polyline.
fn indices(n: Int) -> List(Int) {
  int.range(n, -1, [], list.prepend)
}

// A small pseudo-random generator (Park–Miller), so that hills depend only on
// their seed. Returns a number in [0, 1) and the next seed. Products stay below
// 2^53, so they are exact even though JavaScript numbers are floats.
fn next_random(seed: Int) -> #(Float, Int) {
  let modulus = 2_147_483_647
  let start = case int.absolute_value(seed) % modulus {
    0 -> 1
    s -> s
  }
  let next = start * 16_807 % modulus
  #(int.to_float(next) /. int.to_float(modulus), next)
}
