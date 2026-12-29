// A Pyret module written in JavaScript, loaded with `import js-file("interop") as Interop`.
({
  requires: [],
  nativeRequires: ["fs", "crypto", "source-map"],
  provides: { values: { "exec": "tany", "world-function": "tany" } },
  theModule: function (runtime, namespace, uri, fs, crypto, sourceMap) {
    var calls = fs.openSync(process.env.INTEROP_CALLS, "w");
    var replies = fs.openSync(process.env.INTEROP_REPLIES, "r");
    var byte = Buffer.alloc(1);

    function send(name, line, args) {
      fs.writeSync(calls, [name, line].concat(args).join("\t") + "\n");
      var bytes = [];
      while (fs.readSync(replies, byte, 0, 1, null) === 1 && byte[0] !== 10) {
        bytes.push(byte[0]);
      }
      var reply = Buffer.from(bytes).toString("utf8");
      var tab = reply.indexOf("\t");
      var status = tab === -1 ? reply : reply.slice(0, tab);
      // Stopping here, in JavaScript, means no Pyret code can carry on after an error.
      if (status === "done") process.exit(0);
      if (status !== "ok") process.exit(1);
      return tab === -1 ? "" : reply.slice(tab + 1);
    }

    // The student's file is the last module of the built program.
    // Pyret names each compiled function after the SHA-256 of its module's address,
    // and keeps a source map for each module, which its own stack traces use.
    var main = null;
    function mainModule() {
      if (main === null) {
        main = false;
        try {
          var program = requirejs("program");
          var address = program.toLoad[program.toLoad.length - 1];
          var map = new sourceMap.SourceMapConsumer(program.staticModules[address].theMap);
          map.computeColumnSpans();
          var hash = crypto.createHash("sha256").update(address).digest("hex");
          main = { address: address, map: map, frame: "_" + hash + "__" };
        } catch (e) {}
      }
      return main;
    }

    // The same call site gives the same place in the compiled code, so each one is looked up once.
    var lines = {};
    function studentLine() {
      var module = mainModule();
      if (!module) return 0;
      // Node keeps 10 frames by default, and a call made through `each` has Pyret's own frames above it.
      var limit = Error.stackTraceLimit;
      Error.stackTraceLimit = 50;
      var frames = (new Error().stack || "").split("\n");
      Error.stackTraceLimit = limit;
      for (var i = 0; i < frames.length; i++) {
        var at = frames[i].match(/<anonymous>:([0-9]+):([0-9]+)/);
        if (!at || frames[i].indexOf(module.frame) === -1) continue;
        if (!(at[0] in lines)) {
          var found = module.map.originalPositionFor(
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

    function toText(value) {
      if (runtime.isBoolean(value)) return runtime.isPyretTrue(value) ? "true" : "false";
      return String(value);
    }

    function exec(name, line, args) {
      runtime.checkArity(3, arguments, "exec", false);
      return runtime.makeString(send(name, toText(line), runtime.ffi.toArray(args).map(toText)));
    }

    // Pyret calls the function this makes straight from the student's code,
    // so the student's line is on the JavaScript stack when it runs.
    function worldFunction(name, arity, returns) {
      runtime.checkArity(3, arguments, "world-function", false);
      return runtime.makeFunction(function () {
        runtime.checkArity(arity, arguments, name, false);
        var reply = send(name, studentLine(), Array.prototype.map.call(arguments, toText));
        if (returns === "boolean") return runtime.makeBoolean(reply === "true");
        if (returns === "number") return runtime.makeNumberFromString(reply);
        if (returns) return runtime.makeString(reply);
        return runtime.nothing;
      }, name);
    }

    send("program_started", 0, []);

    return runtime.makeModuleReturn(
      {
        "exec": runtime.makeFunction(exec, "exec"),
        "world-function": runtime.makeFunction(worldFunction, "world-function")
      },
      {}
    );
  }
})
