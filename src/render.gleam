//// Convert each shape into a list of points called a RenderPath.

import gleam/int
import landscape
import shape.{
  type Color, type Path, type Point, Arc, ColorLine, Curve, Line, Polygon,
}

/// One path as canvas.mjs setDrawing consumes it (field by field): the
/// polyline, stroke colour/width, and the start and end times (in tenths of a second)
/// between which the reveal runs — so the renderer's clock needs no shape
/// knowledge.
pub type RenderPath {
  RenderPath(
    points: List(Point),
    thickness: Float,
    color: String,
    start: Float,
    end: Float,
  )
}

// ── The canvas (canvas.mjs) ───────────────────────────────────────────────────

/// Replace the drawing being animated in the page's
/// `<canvas id="animation-canvas">` element. If that element doesn't appear within
/// about 10 seconds, this logs an error to the browser console. This keeps the
/// current time, so a drawing that replaces a finished one appears complete. To
/// animate it from the start, also call reset_clock.
@external(javascript, "./canvas.mjs", "setDrawing")
pub fn set_drawing(paths: List(RenderPath)) -> Nil

/// Set the animation's speed, as a multiple of its normal speed: 1.0 is normal and
/// is where it starts, 0.0 pauses, and a negative rate plays it backward.
/// Time stops at the start of the drawing and when its last path finishes, so
/// playing a finished drawing again takes a call to reset_clock.
@external(javascript, "./canvas.mjs", "setSpeed")
pub fn set_speed(rate: Float) -> Nil

/// Jump the animation back to its start, where the canvas is empty.
@external(javascript, "./canvas.mjs", "resetClock")
pub fn reset_clock() -> Nil

/// Set the size of the world that the canvas shows, centred on the origin:
/// 1000 by 1000 normally, or 1600 by 900 in Landscape Mode. The canvas element
/// must have the same proportions (see the .canvas.wide class).
@external(javascript, "./world_ffi.mjs", "setWorld")
pub fn set_world(width: Float, height: Float) -> Nil

/// The thickness that marks a RenderPath as a filled region (a Polygon)
/// rather than a stroked line. canvas.mjs fills any path with a negative
/// thickness, fading it in instead of tracing it. A marker keeps RenderPath's
/// fields unchanged.
pub const fill_thickness = -1.0

pub fn render_path(path: Path, color: String) -> RenderPath {
  case path.shape {
    Line(a, b) ->
      RenderPath([a, b], path.thickness, color, path.start, path.end)
    // ── Landscape Mode extension: shapes that carry their own color ──
    ColorLine(a, b, c) ->
      RenderPath([a, b], path.thickness, css_color(c), path.start, path.end)
    Curve(a, control, b, c) ->
      RenderPath(
        landscape.curve_points(a, control, b),
        path.thickness,
        css_color(c),
        path.start,
        path.end,
      )
    Arc(center, radius, from, to, c) ->
      RenderPath(
        landscape.arc_points(center, radius, from, to),
        path.thickness,
        css_color(c),
        path.start,
        path.end,
      )
    Polygon(points, c) ->
      RenderPath(points, fill_thickness, css_color(c), path.start, path.end)
  }
}

/// A Color in the form the canvas's strokeStyle and fillStyle accept.
fn css_color(c: Color) -> String {
  "rgb("
  <> int.to_string(c.r)
  <> ", "
  <> int.to_string(c.g)
  <> ", "
  <> int.to_string(c.b)
  <> ")"
}
