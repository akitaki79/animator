//// The drawings that a browser with no saved library starts with: each one's
//// name and source.

/// The Golden Gate example's name. Its shape slider sets the time of day, so
/// the app labels the slider that way while it is open.
pub const golden_gate = "golden_gate"

/// The examples that open in Landscape Mode (a wide canvas).
pub const landscapes = [golden_gate]

pub const all = [
  #(
    golden_gate,
    "// The Golden Gate Bridge (best in Landscape Mode).
// The shape slider sets the time of day: 0 is midday, 100 is sunset.
// Paths are drawn in order, so the scene is built back to front.

fn draw(shape_slider: Int) -> List(Path) {
  let t = shape_slider
  list.flatten([
    sky(t),
    [sun(t)],
    [
      Path(hills(7, 150, 230, mix(Color(120, 150, 140), Color(120, 80, 110), t)), 8, 16, 0),
      Path(hills(3, 150, 120, mix(Color(60, 104, 70), Color(70, 46, 66), t)), 12, 20, 0),
    ],
    [water(t)],
    glints(t),
    waves(t),
    tower(-320),
    tower(320),
    deck(),
    cables(),
    suspenders(Point(-800, 40), Point(-560, 40), Point(-320, -230), 10),
    suspenders(Point(-320, -230), Point(0, 420), Point(320, -230), 24),
    suspenders(Point(320, -230), Point(560, 40), Point(800, 40), 10),
    flock(t),
  ])
  // Play the whole scene 4x faster, so it builds in about 3 seconds.
  |> list.map(fn(p) { Path(p.shape, p.start / 4, p.end / 4, p.thickness) })
}

// The color part way from a to b: 0 gives a, 100 gives b.
fn mix(a: Color, b: Color, t: Int) -> Color {
  Color(
    a.r + { b.r - a.r } * t / 100,
    a.g + { b.g - a.g } * t / 100,
    a.b + { b.b - a.b } * t / 100,
  )
}

fn rect(left: Int, top: Int, right: Int, bottom: Int) -> List(Point) {
  [Point(left, top), Point(right, top), Point(right, bottom), Point(left, bottom)]
}

// Twelve bands that blend from the top of the sky down to the horizon.
fn sky(t: Int) -> List(Path) {
  let top = mix(Color(70, 140, 215), Color(60, 70, 140), t)
  let horizon = mix(Color(180, 215, 240), Color(250, 150, 90), t)
  list.map(range(0, 12), fn(i) {
    Path(Polygon(rect(-800, -450 + i * 50, 800, -400 + i * 50), mix(top, horizon, i * 100 / 11)), 0, 8, 0)
  })
}

// A solid disc: a thick circle as wide as its radius. It sinks as t grows,
// until at sunset it is half hidden behind the hills.
fn sun(t: Int) -> Path {
  let y = -300 + 240 * t / 100
  Path(Arc(Point(430, y), 30, 90, 450, mix(sun_yellow, Color(255, 110, 60), t)), 4, 14, 60)
}

fn water(t: Int) -> Path {
  Path(Polygon(rect(-800, 150, 800, 450), mix(ocean_blue, Color(80, 50, 90), t)), 14, 22, 0)
}

// In the evening, the sun's reflection: a column of short streaks on the
// water below it that grows wider toward the shore.
fn glints(t: Int) -> List(Path) {
  case t > 40 {
    True -> {
      let color = mix(Color(255, 200, 120), Color(255, 130, 70), t)
      list.map(range(0, 7), fn(i) {
        let y = 175 + i * 38
        let half = 20 + i * 12
        Path(ColorLine(Point(430 - half, y), Point(430 + half, y), color), 18 + i, 22 + i, 6)
      })
    }
    False -> []
  }
}

fn waves(t: Int) -> List(Path) {
  let color = mix(Color(150, 200, 230), Color(250, 160, 120), t)
  list.map(range(0, 18), fn(i) {
    let x = -760 + i * 397 % 1500
    let y = 190 + i * 53 % 240
    Path(Curve(Point(x, y), Point(x + 30, y - 12), Point(x + 60, y), color), 22 + i * 2, 30 + i * 2, 3)
  })
}

// Two legs that rise out of the water, joined by crossbeams.
fn tower(x: Int) -> List(Path) {
  let legs = [
    Path(ColorLine(Point(x - 24, 260), Point(x - 24, -235), bridge_orange), 20, 40, 16),
    Path(ColorLine(Point(x + 24, 260), Point(x + 24, -235), bridge_orange), 20, 40, 16),
  ]
  let beams =
    list.map([-225, -150, -60, 30], fn(y) {
      Path(ColorLine(Point(x - 24, y), Point(x + 24, y), bridge_orange), 36, 48, 10)
    })
  list.append(legs, beams)
}

fn deck() -> List(Path) {
  [
    Path(ColorLine(Point(-800, 110), Point(800, 110), bridge_orange), 44, 56, 12),
    Path(ColorLine(Point(-800, 124), Point(800, 124), Color(120, 34, 28)), 44, 56, 5),
  ]
}

// The main cables: one deep curve between the towers and one to each shore.
fn cables() -> List(Path) {
  [
    Path(Curve(Point(-800, 40), Point(-560, 40), Point(-320, -230), bridge_orange), 56, 64, 5),
    Path(Curve(Point(-320, -230), Point(0, 420), Point(320, -230), bridge_orange), 60, 72, 5),
    Path(Curve(Point(320, -230), Point(560, 40), Point(800, 40), bridge_orange), 64, 72, 5),
  ]
}

// The point k/n of the way along the curve from a to b that bends toward c,
// using only ints: the Bezier formula with every term multiplied by n * n.
fn bezier_point(a: Point, c: Point, b: Point, k: Int, n: Int) -> Point {
  let j = n - k
  Point(
    { j * j * a.x + 2 * j * k * c.x + k * k * b.x } / { n * n },
    { j * j * a.y + 2 * j * k * c.y + k * k * b.y } / { n * n },
  )
}

// n - 1 vertical cables hanging from a main cable down to the deck. They drop
// in one after another, sweeping from left to right across the whole bridge.
fn suspenders(a: Point, c: Point, b: Point, n: Int) -> List(Path) {
  range(1, n)
  |> list.map(fn(k) { bezier_point(a, c, b, k, n) })
  |> list.filter(fn(p) { p.y < 100 })
  |> list.map(fn(p) {
    let time = 72 + { p.x + 800 } / 40
    Path(ColorLine(p, Point(p.x, 110), bridge_orange), time, time + 4, 3)
  })
}

// A V of gulls flying right. As t grows they cross the sky, climbing so they
// pass above the towers, and at sunset they become dark silhouettes.
fn flock(t: Int) -> List(Path) {
  let color = mix(Color(45, 50, 65), Color(35, 20, 45), t)
  let lead = Point(-420 + 7 * t, -310 - t / 4)
  range(0, 7)
  |> list.map(fn(i) {
    // Birds alternate sides of the V, each pair one rank further back.
    let rank = { i + 1 } / 2
    let side = case i % 2 == 0 {
      True -> 1
      False -> -1
    }
    let at = Point(lead.x - rank * 60, lead.y + side * rank * 26)
    gull(at, 24 - rank * 2, 96 + i * 3, color)
  })
  |> list.flatten
}

// A gull seen from afar: two wings that arch up from its body at `at`, the
// left wing drawn and then the right.
fn gull(at: Point, size: Int, time: Int, color: Color) -> List(Path) {
  [
    Path(Curve(Point(at.x - size, at.y - size / 4), Point(at.x - size / 2, at.y - size), at, color), time, time + 2, 3),
    Path(Curve(at, Point(at.x + size / 2, at.y - size), Point(at.x + size, at.y - size / 4), color), time + 2, time + 4, 3),
  ]
}
",
  ),
  #(
    "fan",
    "fn draw(shape_slider: Int) -> List(Path) {
  fan(30, Point(-200, -200))
}

fn fan(n: Int, start: Point) -> List(Path) {
  case n > 0 {
    True -> [Path(Line(start, Point(n * 10, 200)), 0, 30, 3), ..fan(n - 1, start)]
    False -> []
  }
}
",
  ),
  #(
    "square_spiral",
    "fn draw(shape_slider: Int) -> List(Path) {
  let turns = 20 + shape_slider / 4
  spiral(Point(0, 0), Point(1, 0), 0, turns)
}

fn spiral(p: Point, d: Point, i: Int, n: Int) -> List(Path) {
  case i == n {
    True -> []
    False -> {
      let len = { i / 2 + 1 } * 24
      let q = Point(p.x + d.x * len, p.y + d.y * len)
      [
        Path(Line(p, q), i * 3, i * 3 + 3, 3),
        ..spiral(q, Point(0 - d.y, d.x), i + 1, n)
      ]
    }
  }
}
",
  ),
  #(
    "string_art",
    "fn draw(shape_slider: Int) -> List(Path) {
  let n = 8 + shape_slider / 10
  list.flatten([
    quadrant(1, 1, n, 0),
    quadrant(-1, 1, n, n + 1),
    quadrant(-1, -1, n, { n + 1 } * 2),
    quadrant(1, -1, n, { n + 1 } * 3),
  ])
}

fn quadrant(sx: Int, sy: Int, n: Int, base: Int) -> List(Path) {
  strings(0, sx, sy, n, base)
}

fn strings(i: Int, sx: Int, sy: Int, n: Int, base: Int) -> List(Path) {
  case i > n {
    True -> []
    False -> {
      let a = Point(sx * 420 * i / n, 0)
      let b = Point(0, sy * 420 * { n - i } / n)
      let t = { base + i } * 2
      [Path(Line(a, b), t, t + 8, 2), ..strings(i + 1, sx, sy, n, base)]
    }
  }
}
",
  ),
  #(
    "tree",
    "fn draw(shape_slider: Int) -> List(Path) {
  let depth = 4 + shape_slider / 20
  branch(Point(0, 420), Point(0, -220), 0, depth)
}

fn branch(p: Point, d: Point, level: Int, depth: Int) -> List(Path) {
  case level == depth {
    True -> []
    False -> {
      let q = Point(p.x + d.x, p.y + d.y)
      let left = Point({ d.x - d.y } / 2, { d.y + d.x } / 2)
      let right = Point({ d.x + d.y } / 2, { d.y - d.x } / 2)
      [
        Path(Line(p, q), level * 4, level * 4 + 4, depth - level),
        ..list.append(
          branch(q, left, level + 1, depth),
          branch(q, right, level + 1, depth),
        )
      ]
    }
  }
}
",
  ),
]
