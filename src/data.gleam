//// The library of saved drawings. A drawing is a name and the source of its draw
//// function.
////
//// How it is stored in localStorage:
////   "animator/library"         JSON {"names": [...], "current": "...",
////                              "landscapes": [...]}: the drawings' names in menu
////                              order, the open one, and which ones are shown in
////                              Landscape Mode.
////   "animator/drawing/<name>"  that drawing's code, as plain text.
//// Code gets its own keys, rather than living inside the JSON, so that it is
//// stored exactly as typed: JSON would escape quotes and newlines.

import examples
import gleam/dynamic/decode
import gleam/json
import gleam/list
import gleam/result

/// The drawings in menu order, as (name, source) pairs, the name of the one
/// that is open, and the names of the drawings shown in Landscape Mode (on a
/// wide canvas). Names are unique.
pub type Library {
  Library(
    drawings: List(#(String, String)),
    current: String,
    landscapes: List(String),
  )
}

const index_key = "animator/library"

fn drawing_key(name: String) -> String {
  "animator/drawing/" <> name
}

/// The code a new landscape starts with: a sky, a sun, hills, and water.
pub const new_landscape_source = "// A landscape: x runs from -800 to 800 and y from -450 to 450.
// Paths are drawn in order, so write the scene back to front.

fn draw(shape_slider: Int) -> List(Path) {
  [
    Path(Polygon([Point(-800, -450), Point(800, -450), Point(800, 150), Point(-800, 150)], sky_blue), 0, 5, 0),
    Path(Arc(Point(400, -200), 30, 0, 360, sun_yellow), 5, 15, 60),
    Path(hills(1, 150, 200, grass_green), 10, 20, 0),
    Path(Polygon([Point(-800, 150), Point(800, 150), Point(800, 450), Point(-800, 450)], ocean_blue), 15, 25, 0),
  ]
}
"

/// The code a new drawing starts with: one line that draws in over a second.
pub const new_drawing_source = "fn draw(shape_slider: Int) -> List(Path) {
  [Path(Line(Point(-200, 0), Point(200, 0)), 0, 10, 4)]
}
"

// ── Building and changing a library ───────────────────────────────────────────

/// The starting library: every example, with the first one open.
pub fn starting_library() -> Library {
  let current = case examples.all {
    [#(name, _), ..] -> name
    [] -> ""
  }
  Library(
    drawings: examples.all,
    current: current,
    landscapes: examples.landscapes,
  )
}

/// Whether the open drawing is shown in Landscape Mode.
pub fn is_landscape(library: Library) -> Bool {
  list.contains(library.landscapes, library.current)
}

/// Turn Landscape Mode on or off for the open drawing.
pub fn set_landscape(library: Library, on: Bool) -> Library {
  let others = list.filter(library.landscapes, fn(n) { n != library.current })
  let landscapes = case on {
    True -> [library.current, ..others]
    False -> others
  }
  Library(..library, landscapes: landscapes)
}

/// The open drawing's code, or "" if the library is empty.
pub fn current_source(library: Library) -> String {
  list.key_find(library.drawings, library.current) |> result.unwrap("")
}

/// Replace the open drawing's code.
pub fn set_source(library: Library, source: String) -> Library {
  Library(
    ..library,
    drawings: list.key_set(library.drawings, library.current, source),
  )
}

/// Open the drawing called name, if there is one.
pub fn select(library: Library, name: String) -> Library {
  case list.key_find(library.drawings, name) {
    Ok(_) -> Library(..library, current: name)
    Error(Nil) -> library
  }
}

/// Open the drawing called name, first adding it to the end of the menu if
/// there isn't one. A new drawing takes the open drawing's mode: made from a
/// landscape, it is a landscape too and starts from new_landscape_source.
/// An existing drawing is left as is.
pub fn add(library: Library, name: String) -> Library {
  case list.key_find(library.drawings, name) {
    Ok(_) -> Library(..library, current: name)
    Error(Nil) -> {
      let landscape = is_landscape(library)
      let source = case landscape {
        True -> new_landscape_source
        False -> new_drawing_source
      }
      Library(
        ..library,
        drawings: list.append(library.drawings, [#(name, source)]),
        current: name,
      )
      |> set_landscape(landscape)
    }
  }
}

// ── localStorage ──────────────────────────────────────────────────────────────

/// The library saved in localStorage, or the starting library if nothing usable
/// is saved there. A name in the index whose code is missing is skipped.
pub fn load() -> Library {
  let saved = {
    use text <- result.try(storage_get(index_key))
    use #(names, current, landscapes) <- result.try(
      json.parse(text, index_decoder()) |> result.replace_error(Nil),
    )
    let drawings =
      list.filter_map(names, fn(name) {
        storage_get(drawing_key(name)) |> result.map(fn(src) { #(name, src) })
      })
    case drawings {
      [] -> Error(Nil)
      [#(first, _), ..] ->
        case list.key_find(drawings, current) {
          Ok(_) -> Ok(Library(drawings, current, landscapes))
          Error(Nil) -> Ok(Library(drawings, first, landscapes))
        }
    }
  }
  result.lazy_unwrap(saved, starting_library)
}

fn index_decoder() -> decode.Decoder(#(List(String), String, List(String))) {
  use names <- decode.field("names", decode.list(decode.string))
  use current <- decode.field("current", decode.string)
  // Libraries saved before Landscape Mode existed have no "landscapes" field.
  use landscapes <- decode.optional_field(
    "landscapes",
    [],
    decode.list(decode.string),
  )
  decode.success(#(names, current, landscapes))
}

/// Write the whole library to localStorage. It holds a handful of short
/// drawings, so rewriting all of them on each change is cheap, and it means the
/// stored copy can never be left half updated.
pub fn save(library: Library) -> Nil {
  list.each(library.drawings, fn(drawing) {
    storage_set(drawing_key(drawing.0), drawing.1)
  })
  let index =
    json.object([
      #("names", json.array(library.drawings, fn(d) { json.string(d.0) })),
      #("current", json.string(library.current)),
      #("landscapes", json.array(library.landscapes, json.string)),
    ])
  storage_set(index_key, json.to_string(index))
}

// ── localStorage (data_ffi.mjs) ───────────────────────────────────────────────

/// The string stored in localStorage under key, or an Error if there isn't one.
@external(javascript, "./data_ffi.mjs", "storageGet")
pub fn storage_get(key: String) -> Result(String, Nil)

/// Store value in localStorage under key, replacing anything already there. If that
/// isn't possible, this logs the reason to the browser console.
@external(javascript, "./data_ffi.mjs", "storageSet")
pub fn storage_set(key: String, value: String) -> Nil

// ── The new-drawing prompt (data_ffi.mjs) ─────────────────────────────────────

/// Prompt the user to name a new drawing; "" (empty string) means they
/// cancelled or left it blank.
@external(javascript, "./data_ffi.mjs", "promptDrawingName")
pub fn prompt_drawing_name() -> String
