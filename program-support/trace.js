// Loaded with `node -r` in front of the built program. It defines the two
// functions that trace-compile.js puts into main.arr.
const { send } = require("./calls");

const lineLimit = 10000;
let lines = 0;

(globalThis.worldsHooks = globalThis.worldsHooks || []).push({
  started(runtime) {
    runtime.worldsLine = function (line) {
      lines++;
      if (lines <= lineLimit) send(["@line_started", line]);
      else if (lines === lineLimit + 1) send(["@lines_stopped", line]);
      return runtime.nothing;
    };

    // Values are written as Pyret's torepr writes them, such as "abc" and [list: 1, 2].
    runtime.worldsVar = function (line, name, value) {
      if (lines > lineLimit) return runtime.nothing;
      return runtime.safeCall(
        () => runtime.toReprJS(value, runtime.ReprMethods._torepr),
        (text) => {
          send(["@variable_changed", line, name, text]);
          return runtime.nothing;
        },
        "worldsVar"
      );
    };
  },
});
