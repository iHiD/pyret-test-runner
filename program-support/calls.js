// Writes events to the calls pipe, in the same order as the world's calls,
// because both write each line straight away.
const fs = require("fs");

let calls = null;

function escape(text) {
  return String(text)
    .replace(/\\/g, "\\\\")
    .replace(/\t/g, "\\t")
    .replace(/\n/g, "\\n")
    .replace(/\r/g, "\\r");
}

function send(fields) {
  if (!process.env.INTEROP_CALLS) return;
  if (calls === null) calls = fs.openSync(process.env.INTEROP_CALLS, "w");
  fs.writeSync(calls, fields.map(escape).join("\t") + "\n");
}

module.exports = { send };
