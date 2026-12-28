// Loaded with `node -r` in front of the built program. Pyret's print and
// display send all their text through the runtime's stdout function, which
// this replaces, so each print is sent as @stdout_written with its line in
// place of reaching stdout.
const crypto = require("crypto");
const { send } = require("./calls");

// The source-map package is installed next to Pyret, on NODE_PATH.
const sourceMap = require("source-map");

// The student's file is the last module of the built program. Pyret names each
// compiled function after the SHA-256 of its module's address, and keeps a
// source map for each module, which its own stack traces use. The world's
// interop.js finds the line of each call the same way.
let program = null;
let main = null;
function mainModule() {
  if (main === null) {
    main = false;
    try {
      const address = program.toLoad[program.toLoad.length - 1];
      const map = new sourceMap.SourceMapConsumer(program.staticModules[address].theMap);
      map.computeColumnSpans();
      const hash = crypto.createHash("sha256").update(address).digest("hex");
      main = { address, map, frame: "_" + hash + "__" };
    } catch (e) {}
  }
  return main;
}

// The same place in the compiled code always gives the same line, so each one is looked up once.
const lines = {};
function studentLine() {
  const module = mainModule();
  if (!module) return 0;
  // Node keeps 10 frames by default, and a print inside `each` has Pyret's own frames above it.
  const limit = Error.stackTraceLimit;
  Error.stackTraceLimit = 50;
  const frames = (new Error().stack || "").split("\n");
  Error.stackTraceLimit = limit;
  for (const frame of frames) {
    const at = frame.match(/<anonymous>:([0-9]+):([0-9]+)/);
    if (!at || frame.indexOf(module.frame) === -1) continue;
    if (!(at[0] in lines)) {
      const found = module.map.originalPositionFor(
        { source: module.address, line: Number(at[1]), column: Number(at[2]) },
        sourceMap.SourceMapConsumer.LEAST_UPPER_BOUND
      );
      // A name is "<address>,<line>,<column>,<offset>,<end line>,<end column>,<end offset>".
      lines[at[0]] = found.name ? Number(found.name.split(",")[1]) || 0 : 0;
    }
    if (lines[at[0]]) return lines[at[0]];
  }
  return 0;
}

(globalThis.worldsHooks = globalThis.worldsHooks || []).push({
  started(runtime, built) {
    program = built;
    // With no calls pipe, prints reach stdout as before.
    if (!process.env.INTEROP_CALLS) return;
    // A print from the world's library has no line.
    runtime.setStdout((text) => send(["@stdout_written", studentLine() || "", text]));
  },
});
