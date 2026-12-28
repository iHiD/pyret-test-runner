// Loaded with `node -r` in front of the built program. When the program
// fails, handalone.js calls `failed`, which sends @error_raised and one
// @error_frame_added for each place in main.arr and the world's files that
// led to the error, innermost first.
const fs = require("fs");
const path = require("path");
const { send } = require("./calls");
const { place } = require("./errors-place");

// build-program.sh writes each of the student's functions with its first and last line.
function readFunctions() {
  try {
    return JSON.parse(fs.readFileSync(path.join("build", "functions.json"), "utf8"));
  } catch (e) {
    return [];
  }
}

// The innermost function around a line of main.arr. A lam has no name.
function functionAt(functions, line) {
  let found = null;
  for (const f of functions) {
    if (f.start <= line && line <= f.end && (!found || f.end - f.start < found.end - found.start)) found = f;
  }
  return found ? found.name : "";
}

// A frame of Pyret's stack is [address, line, column, character, end line, end column, end character].
// Frames of Pyret's own modules have no line.
function frames(stack) {
  return (stack || [])
    .filter((frame) => Array.isArray(frame) && typeof frame[1] === "number" && /\.arr$/.test(String(frame[0])))
    .map((frame) => ({ source: frame[0], startLine: frame[1], startColumn: frame[2], endLine: frame[4], endColumn: frame[5] }));
}

(globalThis.worldsHooks = globalThis.worldsHooks || []).push({
  failed(runtime, exn, message) {
    if (!runtime.isPyretException(exn)) {
      send(["@error_raised", "runtime", "", (exn && exn.name) || "", (exn && exn.message) || String(exn)]);
      return;
    }
    const value = exn.exn;
    const type = runtime.isObject(value) && value.$name ? value.$name : "";
    const all = frames(exn.pyretStack);
    const inMain = all.filter((frame) => path.basename(String(frame.source)) === "main.arr");
    // The error is about the innermost place in main.arr, which can be below a library's frames.
    send(["@error_raised", "runtime", ...place(inMain[0] || all[0], type, message.trim())]);
    const functions = readFunctions();
    for (const frame of all) {
      const file = path.basename(String(frame.source));
      send(["@error_frame_added", frame.startLine, file, file === "main.arr" ? functionAt(functions, frame.startLine) : ""]);
    }
  },
});
