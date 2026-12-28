// Loaded with `node -r` in front of Pyret's compiler, so the build sends each
// syntax and compile error as @error_raised. The compiler's modules call each
// other through their export objects, so the functions replaced here are the
// ones the compiler calls.
const fs = require("fs");
const path = require("path");
const { send } = require("./calls");
const { place } = require("./errors-place");

const compiler = path.dirname(process.argv[1]);
const A = require(path.join(compiler, "ast.js"));
const P = require(path.join(compiler, "parse-pyret.js"));
const RED = require(path.join(compiler, "render-error-display.js"));
const S = require(path.join(compiler, "shared.js"));

function isLocation(value) {
  return value && typeof value === "object" && typeof value.startLine === "number";
}

// The first location among an error's fields is the one it is about, such as
// `l` in block-ending or `newLoc` in duplicate-id. Some keep it on a node,
// such as unbound-id's `id.l`.
function mainLocation(error) {
  for (const key of Object.keys(error)) {
    const value = error[key];
    if (isLocation(value)) return value;
    if (value && typeof value === "object" && isLocation(value.l)) return value.l;
  }
  return null;
}

function message(error) {
  try {
    return RED.displayToString(error.renderReason(), String, []);
  } catch (e) {
    return error.message || "";
  }
}

function raise(kind, type, error, location) {
  send(["@error_raised", kind, ...place(location, type, message(error).trim())]);
}

const reported = new WeakSet();
const isLeft = S.isLeft;
S.isLeft = function (result) {
  const left = isLeft.apply(this, arguments);
  if (left && Array.isArray(result.v)) {
    for (const error of result.v) {
      if (!error || !error.renderReason || reported.has(error)) continue;
      reported.add(error);
      raise("compile", error.$name || "", error, mainLocation(error));
    }
  }
  return left;
};

// The run reads the student's functions from build/functions.json, to name
// the function of each frame of a runtime error.
function functions(program) {
  const found = [];
  (function walk(node) {
    if (!node || typeof node !== "object") return;
    if (Array.isArray(node)) return node.forEach(walk);
    if (node instanceof A.SFun || node instanceof A.SMethodField || node instanceof A.SLam) {
      found.push({ name: node.name || "", start: node.l.startLine, end: node.l.endLine });
    }
    for (const key of Object.keys(node)) if (key !== "l") walk(node[key]);
  })(program);
  return found;
}

const surfaceParse = P.surfaceParse;
P.surfaceParse = function (code, uri) {
  let program;
  try {
    program = surfaceParse.apply(this, arguments);
  } catch (error) {
    if (error instanceof P.PyretParseError) raise("syntax", error.kind || "", error, error.loc);
    throw error;
  }
  if (/\/main\.arr$/.test(uri)) {
    fs.writeFileSync(path.join("build", "functions.json"), JSON.stringify(functions(program)));
  }
  return program;
};
