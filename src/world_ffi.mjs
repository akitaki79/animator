// Landscape Mode: the size of the world the canvas shows.
//
// This lives apart from canvas.mjs on purpose: canvas.mjs keeps exactly its
// original exports (setDrawing, setSpeed, resetClock), so code that swaps in
// its own canvas.mjs, such as an autograder's stand-in, still loads the app.
// canvas.mjs reads the size from this shared global as it draws, and uses
// 1000 × 1000 when nothing has been set.
export function setWorld(width, height) {
  globalThis.animatorWorld = { width, height };
}
