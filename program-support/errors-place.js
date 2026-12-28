// The fields of @error_raised after its kind: the line, the type, the message,
// then where the error is. Pyret counts columns from 0 and ends a location
// after its last character, so `x` at the start of line 2 is 2:0-2:1. The
// event counts columns from 1.
const path = require("path");

// Pyret names each file by its full address, such as file:///solution/main.arr:4:2-4:7.
function shorten(text) {
  return String(text).replace(/file:\/\/[^\s,:]*\/([^/\s,:]+)/g, "$1");
}

function place(location, type, message) {
  if (!location || !location.source) return ["", type, shorten(message)];
  const file = path.basename(String(location.source));
  return [
    file === "main.arr" ? location.startLine : "",
    type,
    shorten(message),
    "file", file,
    "start_column", location.startColumn + 1,
    "end_line", location.endLine,
    "end_column", location.endColumn + 1,
  ];
}

module.exports = { place, shorten };
