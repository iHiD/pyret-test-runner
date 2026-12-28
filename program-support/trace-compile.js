// Loaded with `node -r` in front of Pyret's compiler, so the build compiles
// a traced main.arr. The compiler's modules call each other through their
// export objects, so replacing AU.wrapToplevels here changes what
// compile-lib.js calls once main.arr has passed the well-formedness checks.
//
// Each statement of main.arr gets `worldsLine` in front of it, and each
// binding and assignment gets `worldsVar` after it. They are prim-apps, which
// compile to direct calls on the runtime (R.worldsLine("9")), so they add no
// Pyret frame. trace.js defines them on the runtime.
const path = require("path");

const compiler = path.dirname(process.argv[1]);
const A = require(path.join(compiler, "ast.js"));
const AU = require(path.join(compiler, "ast-util.js"));

// The flat form is one plain call. The other form lets worldsVar pause, which
// it needs to run a value's own _output method.
const flat = new A.PrimAppInfoC(false);
const pausable = new A.PrimAppInfoC(true);

function isStudent(l) {
  return l && typeof l.source === "string" && /\/main\.arr$/.test(l.source);
}

function lineCall(l) {
  return new A.SPrimApp(l, "worldsLine", [new A.SStr(l, String(l.startLine))], flat);
}

function varCall(l, line, name) {
  const args = [new A.SStr(l, String(line)), new A.SStr(l, name.s), new A.SId(l, name)];
  return new A.SPrimApp(l, "worldsVar", args, pausable);
}

// The names a binding introduces: `x`, or each name in `{a; b}`.
function bindNames(bind) {
  if (!bind) return [];
  if (bind instanceof A.SBind) return bind.id instanceof A.SName ? [bind.id] : [];
  if (bind instanceof A.STupleBind) {
    return bind.fields.flatMap(bindNames).concat(bind.asName ? bindNames(bind.asName) : []);
  }
  return [];
}

function varCalls(l, binds) {
  return binds.flatMap(bindNames).map((name) => varCall(l, l.startLine, name));
}

// Several statements on one line send one @line_started.
function instrumentBlock(block, prefix) {
  const stmts = prefix.slice();
  let last = null;
  for (const stmt of block.stmts) {
    walk(stmt);
    const line = stmt.l && stmt.l.startLine;
    if (line && line !== last) stmts.push(lineCall(stmt.l));
    last = line;
    stmts.push(stmt);
    // A worldsVar call gives nothing, as an assignment does, so the block keeps its value.
    if (stmt instanceof A.SLet || stmt instanceof A.SVar || stmt instanceof A.SRec) {
      stmts.push(...varCalls(stmt.l, [stmt.name]));
    } else if (stmt instanceof A.SAssign && stmt.id instanceof A.SName) {
      stmts.push(varCall(stmt.l, stmt.l.startLine, stmt.id));
    }
  }
  block.stmts = stmts;
}

// Parameters and loop variables are sent at the start of the body, on the header's line.
function instrumentBody(node, body, binds) {
  if (body instanceof A.SBlock) instrumentBlock(body, varCalls(node.l, binds));
  else walk(body);
}

function walk(node) {
  if (!node || typeof node !== "object") return;
  if (Array.isArray(node)) {
    node.forEach(walk);
    return;
  }
  if (node instanceof A.SFun || node instanceof A.SLam) {
    instrumentBody(node, node.body, node.args);
  } else if (node instanceof A.SMethod || node instanceof A.SMethodField) {
    // The first parameter is the object itself.
    instrumentBody(node, node.body, node.args.slice(1));
  } else if (node instanceof A.SFor) {
    node.bindings.forEach((binding) => walk(binding.value));
    walk(node.iterator);
    instrumentBody(node, node.body, node.bindings.map((binding) => binding.bind));
  } else if (node instanceof A.SCasesBranch) {
    instrumentBody(node, node.body, node.args.map((arg) => arg.bind));
  } else if (node instanceof A.SLetExpr) {
    node.binds.forEach((binding) => walk(binding.value));
    instrumentBody(node, node.body, node.binds.map((binding) => binding.b));
  } else if (node instanceof A.SBlock) {
    instrumentBlock(node, []);
  } else {
    for (const key of Object.keys(node)) {
      if (key !== "l") walk(node[key]);
    }
  }
}

const wrapToplevels = AU.wrapToplevels;
AU.wrapToplevels = function (program) {
  if (isStudent(program.l)) walk(program.block);
  return wrapToplevels.apply(this, arguments);
};
