//// The drawing Path types produced by the evaluator and rendered by the
//// animator.
////
//// The canvas maps a 1000-wide box centred on the origin onto its full size, and
//// x, y, and thickness are all in those units.

/// A point in world coordinates.
pub type Point {
  Point(x: Float, y: Float)
}

pub type Shape {
  Line(start: Point, end: Point)
  // ── Landscape Mode extension ──
  // A straight line in its own color.
  ColorLine(start: Point, end: Point, color: Color)
  // A quadratic curve from start to end that bends toward control.
  Curve(start: Point, control: Point, end: Point, color: Color)
  // Part of the circle around center, from angle from to angle to, in degrees
  // measured counterclockwise as seen on screen (0 points right, 90 points up).
  Arc(center: Point, radius: Float, from: Float, to: Float, color: Color)
  // A filled region with these corners, in order.
  Polygon(points: List(Point), color: Color)
}

/// A color as red, green, and blue parts, each from 0 to 255.
pub type Color {
  Color(r: Int, g: Int, b: Int)
}

pub type Path {
  // start and end are the times (in tenths of a second) between which the path is
  // drawn: the reveal runs linearly from nothing at start to the complete shape at
  // end. A path with end <= start appears complete the moment it starts.
  Path(shape: Shape, start: Float, end: Float, thickness: Float)
}
