//// Animator -- an application for program-generated drawings.

import builtins
import data.{type Library}
import drawing
import editor
import errors
import examples
import gleam/float
import gleam/int
import gleam/list
import gleam/option.{type Option, None, Some}
import gleam/result
import gleam/string
import lustre
import lustre/attribute as attr
import lustre/effect.{type Effect}
import lustre/element.{type Element}
import lustre/element/html
import landscape
import lustre/event
import parser
import render
import shape.{type Path}

/// Your app's public address, once you've deployed it in Problem 13, such as
/// "https://your-username.github.io/animator/".
pub const public_url = "https://animator-44rw.onrender.com/"

/// Set to True if you would like your app's URL included in the course gallery.
pub const include_app_in_gallery = True

/// A link to your video from Problem 14, which anyone with the link can watch.
pub const video_url = "https://drive.google.com/file/d/1WLMKn9sLMJfyYDcNB6yp7gPK8TEzlaMc/view"

/// Set to True if you would like your video included in the course gallery.
pub const include_video_in_gallery = True

/// The stroke color for every path. Path carries no color of its own.
const path_color = "#cfe3ff"

// ── Model ──────────────────────────────────────────────────────────────────────

pub type Model {
  Model(
    // The saved drawings and which one is open. The open drawing's code is what
    // the editor shows.
    library: Library,
    // Whether the code editor is shown.
    code_open: Bool,
    // The paths from the most recent code that ran successfully. Kept so that a
    // broken edit can leave the last working drawing on screen.
    paths: List(Path),
    // The message from the latest edit if it failed to parse or evaluate.
    error: Option(String),
    // The value passed to draw as shape_slider, in [0, 100].
    shape: Int,
    // The speed slider's value, as a multiple of normal speed.
    speed: Float,
    // Whether the Pause button has stopped the animation. The speed slider keeps
    // its value while paused, so Play resumes at that speed.
    paused: Bool,
  )
}

pub type Msg {
  SetCode(String)

  // The drawing library
  LibraryLoaded(Library)
  // The drawing menu's choice: a drawing's name, or "" for "New drawing…".
  ChooseDrawing(String)
  // The name typed for a new drawing, or "" if the prompt was cancelled.
  NewDrawingNamed(String)

  // Playback controls
  SetShape(Int)
  SetSpeed(Float)
  TogglePause
  Replay
  // Switch the open drawing between the square canvas and Landscape Mode.
  ToggleLandscape

  // Layout controls
  ToggleCode
}

const min_speed = -3.0

const max_speed = 3.0

// ── Init ───────────────────────────────────────────────────────────────────────

pub fn init(_flags: Nil) -> #(Model, Effect(Msg)) {
  #(
    Model(
      library: data.Library(drawings: [], current: "", landscapes: []),
      code_open: True,
      paths: [],
      error: None,
      shape: 10,
      speed: 1.0,
      paused: False,
    ),
    // Read the library from localStorage, which then opens its current drawing.
    // Reading storage is a side effect, so it happens in an Effect.
    effect.from(fn(dispatch) { dispatch(LibraryLoaded(data.load())) }),
  )
}

// Parse and evaluate a draw function at the given shape-slider value, returning
// the rendered paths on success, or a human-readable message on failure.
fn run_source(shape_slider: Int, source: String) -> Result(List(Path), String) {
  case parser.parse_program(source, builtins.global_frame()) {
    Error(msg) -> Error(msg)
    Ok(program) ->
      drawing.try_draw(shape_slider, program)
      // Convert Error(EvalError) to Error(String) with a useful error message.
      |> result.map_error(errors.error_message)
  }
}

// ── Update ─────────────────────────────────────────────────────────────────────

pub fn update(model: Model, msg: Msg) -> #(Model, Effect(Msg)) {
  case msg {
    ToggleCode -> #(Model(..model, code_open: !model.code_open), effect.none())

    // After each keystroke in the editor, save the new code, evaluate it, and
    // redraw.
    SetCode(text) -> {
      let library = data.set_source(model.library, text)
      let #(model, draw_effect) = redraw(Model(..model, library: library))
      #(model, effect.batch([draw_effect, save(library)]))
    }

    LibraryLoaded(library) -> open_drawing(Model(..model, library: library))

    // The drawing itself doesn't change, only how much of the world the canvas
    // shows, so there is no need to redraw.
    ToggleLandscape -> {
      let library =
        data.set_landscape(model.library, !data.is_landscape(model.library))
      #(
        Model(..model, library: library),
        effect.batch([set_world(data.is_landscape(library)), save(library)]),
      )
    }

    // "New drawing…" asks for a name. window.prompt is a side effect (and blocks
    // until answered), so it runs in an Effect that reports back the name.
    ChooseDrawing("") -> #(
      model,
      effect.from(fn(dispatch) {
        dispatch(NewDrawingNamed(data.prompt_drawing_name()))
      }),
    )

    ChooseDrawing(name) -> {
      let library = data.select(model.library, name)
      let #(model, open_effect) = open_drawing(Model(..model, library: library))
      #(model, effect.batch([open_effect, save(library)]))
    }

    NewDrawingNamed(name) ->
      case string.trim(name) {
        // Cancelled: stay on the current drawing.
        "" -> #(model, effect.none())
        // data.add opens an existing drawing of that name instead of replacing it.
        name -> {
          let library = data.add(model.library, name)
          let #(model, open_effect) =
            open_drawing(Model(..model, library: library))
          #(model, effect.batch([open_effect, save(library)]))
        }
      }

    // Moving the shape slider re-runs the same code with the new value. The
    // clock isn't reset, so scrubbing a finished drawing shows each new shape
    // complete.
    SetShape(shape) -> redraw(Model(..model, shape: shape))

    // While paused the canvas stays stopped; the new speed applies on Play.
    SetSpeed(speed) -> #(
      Model(..model, speed: speed),
      case model.paused {
        True -> effect.none()
        False -> set_speed(speed)
      },
    )

    TogglePause -> {
      let model = Model(..model, paused: !model.paused)
      #(model, set_speed(current_rate(model)))
    }

    // Start the drawing over from an empty canvas. Pressing Replay means you
    // want to watch, so it also resumes a paused animation. At a speed of 0 or
    // below, time would stay stuck at the start, so it returns to normal speed.
    Replay -> {
      let speed = case model.speed >. 0.0 {
        True -> model.speed
        False -> 1.0
      }
      #(
        Model(..model, paused: False, speed: speed),
        effect.from(fn(_dispatch) {
          render.reset_clock()
          render.set_speed(speed)
        }),
      )
    }
  }
}

// Show the library's current drawing: put its code in the editor and draw it.
// Clearing paths first means a drawing that doesn't run draws nothing (rather
// than leaving the previous drawing up), and one that does starts from an empty
// canvas, since redraw restarts the clock after an empty drawing.
fn open_drawing(model: Model) -> #(Model, Effect(Msg)) {
  let #(model, draw_effect) = redraw(Model(..model, paths: []))
  #(
    model,
    effect.batch([
      editor.mount(data.current_source(model.library), SetCode),
      set_world(data.is_landscape(model.library)),
      draw_effect,
    ]),
  )
}

// Tell the canvas how big a world to show: wide in Landscape Mode, else square.
fn set_world(wide: Bool) -> Effect(Msg) {
  effect.from(fn(_dispatch) {
    case wide {
      True -> render.set_world(landscape.wide_width, landscape.wide_height)
      False -> render.set_world(landscape.square_size, landscape.square_size)
    }
  })
}

fn save(library: Library) -> Effect(Msg) {
  effect.from(fn(_dispatch) { data.save(library) })
}

// The rate the canvas should be playing at: the slider's speed unless paused.
fn current_rate(model: Model) -> Float {
  case model.paused {
    True -> 0.0
    False -> model.speed
  }
}

fn set_speed(rate: Float) -> Effect(Msg) {
  effect.from(fn(_dispatch) { render.set_speed(rate) })
}

// Evaluate the open drawing at model.shape and send the result to the canvas.
// Shared by the editor and the shape slider so they treat errors the same way.
//
// The clock is mostly left alone, so the animation keeps playing (or stays
// finished) as the code is edited. The exception: an empty drawing never
// finishes, so the clock runs on without limit while one is shown (see
// drawingEndClock in canvas.mjs). Restart the clock when a drawing replaces an
// empty one, so that time doesn't skip past the new drawing's start.
fn redraw(model: Model) -> #(Model, Effect(Msg)) {
  case run_source(model.shape, data.current_source(model.library)) {
    // Parsed and evaluated: animate the new paths and clear any error.
    Ok(paths) -> #(
      Model(..model, paths: paths, error: None),
      draw(paths, model.paths == [] && paths != []),
    )
    // Broken (parse or evaluation): show the error, keep the last good
    // drawing. set_drawing is still called so every edit redraws.
    Error(msg) -> #(Model(..model, error: Some(msg)), draw(model.paths, False))
  }
}

// Hand paths to the canvas as an Effect, so update stays pure and Lustre runs
// the FFI call after the model is updated.
// If reset is True, the animation also starts over from an empty canvas.
fn draw(paths: List(Path), reset: Bool) -> Effect(Msg) {
  effect.from(fn(_dispatch) {
    case reset {
      True -> render.reset_clock()
      False -> Nil
    }
    paths
    |> list.map(render.render_path(_, path_color))
    |> render.set_drawing
  })
}

// ── View ──────────────────────────────────────────────────────────────────
//
// Two side-by-side panes: the code editor on the left and its rendered output on
// the right. The code column can be hidden to expand the right pane.

pub fn view(model: Model) -> Element(Msg) {
  let app_class = case model.code_open {
    True -> "app"
    False -> "app code-hidden"
  }
  // The code column still exists even when hidden (CSS collapses it) so the
  // mounted CodeMirror editor keeps its state across show/hide.
  html.div([attr.class(app_class)], [
    html.div([attr.class("code-col")], [
      editor.view_panel(ToggleCode),
    ]),
    view_anim(model),
  ])
}

// The right column: the canvas, with the control bar underneath it.
fn view_anim(model: Model) -> Element(Msg) {
  html.div([attr.class("anim-col")], [
    html.div([attr.class("canvas-area")], [
      view_reveal_code(model),
      html.canvas([
        attr.id("animation-canvas"),
        attr.class("canvas"),
        attr.classes([#("wide", data.is_landscape(model.library))]),
      ]),
      view_error(model.error),
    ]),
    view_controls(model),
  ])
}

fn view_controls(model: Model) -> Element(Msg) {
  let #(pause_icon, pause_title) = case model.paused {
    True -> #("▶", "Play")
    False -> #("⏸", "Pause")
  }
  html.div([attr.class("controls")], [
    view_drawing_select(model.library),
    html.button(
      [
        attr.class("icon-btn"),
        attr.attribute("title", pause_title),
        event.on_click(TogglePause),
      ],
      [html.text(pause_icon)],
    ),
    html.button(
      [
        attr.class("icon-btn"),
        attr.attribute("title", "Replay from the start"),
        event.on_click(Replay),
      ],
      [html.text("↺")],
    ),
    html.button(
      [
        attr.class("icon-btn landscape-btn"),
        attr.classes([#("active", data.is_landscape(model.library))]),
        attr.attribute("title", "Landscape Mode: a wide canvas for scenery"),
        attr.attribute("aria-pressed", case data.is_landscape(model.library) {
          True -> "true"
          False -> "false"
        }),
        event.on_click(ToggleLandscape),
      ],
      [html.text("🏞")],
    ),
    slider(
      label: shape_label(model.library),
      test_id: "shape-slider",
      min: "0",
      max: "100",
      step: "1",
      value: int.to_string(model.shape),
      readout: int.to_string(model.shape),
      on_input: fn(text) {
        SetShape(int.parse(text) |> result.unwrap(model.shape))
      },
    ),
    slider(
      label: "speed",
      test_id: "speed-slider",
      min: float.to_string(min_speed),
      max: float.to_string(max_speed),
      step: "0.1",
      value: float.to_string(model.speed),
      readout: format_speed(model.speed),
      on_input: fn(text) {
        SetSpeed(parse_number(text) |> result.unwrap(model.speed))
      },
    ),
  ])
}

// The menu of drawings, with "New drawing…" at the end (its value is "").
// Both the select's value and each option's selected flag follow the model, so
// the menu shows the open drawing.
fn view_drawing_select(library: Library) -> Element(Msg) {
  let options =
    list.map(library.drawings, fn(drawing) {
      let name = drawing.0
      html.option(
        [attr.value(name), attr.selected(name == library.current)],
        name,
      )
    })
  html.select(
    [
      attr.class("drawing-select"),
      attr.attribute("data-test-id", "drawing-select"),
      attr.attribute("title", "Drawing"),
      attr.value(library.current),
      event.on_change(ChooseDrawing),
    ],
    list.append(options, [html.option([attr.value("")], "+ New drawing…")]),
  )
}

// What the shape slider does for the open drawing. The Golden Gate uses
// shape_slider as the time of day (0 is midday, 100 is sunset), so "shape"
// would be misleading there. It is the same slider either way, so its
// data-test-id stays "shape-slider".
fn shape_label(library: Library) -> String {
  case library.current == examples.golden_gate {
    True -> "time of day"
    False -> "shape"
  }
}

// A labelled range input with its current value shown beside it.
fn slider(
  label label: String,
  test_id test_id: String,
  min min: String,
  max max: String,
  step step: String,
  value value: String,
  readout readout: String,
  on_input on_input: fn(String) -> Msg,
) -> Element(Msg) {
  html.label([attr.class("slider")], [
    html.span([attr.class("slider-label")], [html.text(label)]),
    html.input([
      attr.type_("range"),
      attr.attribute("data-test-id", test_id),
      attr.min(min),
      attr.max(max),
      attr.step(step),
      attr.value(value),
      event.on_input(on_input),
    ]),
    html.span([attr.class("slider-value")], [html.text(readout)]),
  ])
}

// A range input reports its value as text such as "2" or "-0.5". float.parse
// rejects text without a decimal point, so whole numbers go through int.parse.
fn parse_number(text: String) -> Result(Float, Nil) {
  case float.parse(text) {
    Ok(x) -> Ok(x)
    Error(Nil) -> int.parse(text) |> result.map(int.to_float)
  }
}

// The speed to one decimal place, such as "1.5×" or "-0.3×".
fn format_speed(speed: Float) -> String {
  float.to_string(int.to_float(float.round(speed *. 10.0)) /. 10.0) <> "×"
}

// A banner over the canvas describing why the latest code didn't run. Nothing
// is rendered while the code works.
fn view_error(error: Option(String)) -> Element(Msg) {
  case error {
    None -> element.none()
    Some(msg) -> html.pre([attr.class("error-banner")], [html.text(msg)])
  }
}

// The button that brings the code column back, overlaid on the top-left of the
// right pane. Nothing is rendered while the column is already showing (its own
// header holds the button that hides it).
fn view_reveal_code(model: Model) -> Element(Msg) {
  case model.code_open {
    True -> element.none()
    False ->
      html.button(
        [
          attr.class("icon-btn reveal-code"),
          attr.attribute("title", "Show code"),
          event.on_click(ToggleCode),
        ],
        [html.text("⟩")],
      )
  }
}

// ── Main ───────────────────────────────────────────────────────────────────────

pub fn main() -> Nil {
  let app = lustre.application(init, update, view)
  let assert Ok(_) = lustre.start(app, "#app", Nil)
  Nil
}
