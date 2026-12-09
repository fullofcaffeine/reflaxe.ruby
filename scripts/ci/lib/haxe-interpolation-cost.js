// Counts the typing cost of `'...${expr}...'` string interpolation in Haxe sources.
//
// Haxe 4.3.7 parses each interpolated expression from a copy of it that starts
// with as many spaces as the byte offset of the string in its file
// (`parse_expr_string` in the compiler's `parserEntry.ml`). The lexer reads
// that padding as one token, so one `${...}` costs time in proportion to its
// offset: about 33 microseconds for each kilobyte on the 2026-12 development
// machine. An expression at the end of a 300 kB file costs about 10 ms.
//
// A `$name` reference does not go through the parser and costs nothing, and
// `+` concatenation gives the same value. See "Typing cost of string
// interpolation" in docs/performance.md.

// Returns the offset of every `${` that is inside a single-quoted string.
// Comments, double-quoted strings, regular expressions and macro
// reification (`macro f(${e})`) are not interpolation and are skipped.
function interpolationOffsets(source) {
  const offsets = [];
  const length = source.length;
  let index = 0;
  while (index < length) {
    const char = source[index];
    const next = source[index + 1];
    if (char === "/" && next === "/") {
      const end = source.indexOf("\n", index);
      index = end < 0 ? length : end;
    } else if (char === "/" && next === "*") {
      const end = source.indexOf("*/", index + 2);
      index = end < 0 ? length : end + 2;
    } else if (char === "~" && next === "/") {
      index = skipDelimited(source, index + 1, "/");
    } else if (char === '"') {
      index = skipDelimited(source, index, '"');
    } else if (char === "'") {
      const end = skipDelimited(source, index, "'");
      for (let at = index + 1; at < end - 1; at += 1) {
        if (source[at] === "\\") {
          at += 1;
        } else if (source[at] === "$" && source[at + 1] === "$") {
          at += 1;
        } else if (source[at] === "$" && source[at + 1] === "{") {
          offsets.push(at);
        }
      }
      index = end;
    } else {
      index += 1;
    }
  }
  return offsets;
}

// Returns the index after the closing delimiter of the literal that opens at `start`.
function skipDelimited(source, start, delimiter) {
  let index = start + 1;
  while (index < source.length && source[index] !== delimiter) {
    index += source[index] === "\\" ? 2 : 1;
  }
  return index + 1;
}

// The sum of the offsets is the number of padding bytes that the compiler lexes.
function interpolationPaddingBytes(source) {
  return interpolationOffsets(source).reduce((sum, offset) => sum + offset, 0);
}

module.exports = { interpolationOffsets, interpolationPaddingBytes };
