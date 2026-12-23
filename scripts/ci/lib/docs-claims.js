// Reads the compiler claims out of the Markdown files: the quoted error
// messages, the Haxe snippets, and the marks that connect them to a compile.
//
// The marks are HTML comments, so a reader of the rendered page does not see
// them. A mark stands on its own line before a fenced block, or directly after
// an inline code span:
//
//   <!-- error: ID [ID ...] -->        the text is what the compile of the case
//                                      ID in test/docs_diagnostics/cases.json prints
//   <!-- compile: SLOT [rejected] -->  the Haxe snippet compiles in the slot SLOT
//                                      (or, with `rejected`, each line fails)
//   <!-- source: PATH [PATH ...] -->   each line of the block is in one of the files
//   <!-- unchecked: REASON -->         nothing checks the text; the reason says why.
//                                      On its own line it also covers a table or a
//                                      paragraph, up to the next empty line
//
// An `error` mark on a Haxe block says that the block shows the mistake of the case.
//
// docs/testing-strategy.md ("Compiler Messages In The Docs") explains the marks
// to authors, and scripts/ci/docs-diagnostics-check.js uses this module.

const MARK = /<!--\s*(error|compile|source|unchecked):\s*(.*?)\s*-->/;
const FENCE = /^(\s*)(`{3,}|~{3,})\s*(\w*)/;
const CODE_SPAN = /(`+)(.+?)\1(?!`)(?:\s?<!--\s*(error|unchecked):\s*(.*?)\s*-->)?/g;
const POSITION = /[\w./-]+\.hx:\d+: (?:characters?|lines?) \d+(?:-\d+)? : /;

// Texts that Haxe 4.3.7 itself writes. The messages of this compiler are found
// from the string literals in its source: see `messageFragments`.
const HAXE_MESSAGES = [
  /\.hx:\d+: (?:characters?|lines?) /,
  /\[RHX\d{4}\] /,
  /\bhas (?:no|extra) field \w/,
  /[\w>)\]] should be (?:\w+\.)*[A-Z]\w*/,
  /Not enough arguments, expected|Too many arguments/,
  /Object requires fields? \w/,
  /Unmatched patterns: /,
  /Unknown identifier : /,
  /Type not found : /,
  /Null safety: /,
  /Unterminated markup literal/,
  /Mismatched closing tag/,
  /is not part of (?:\w+\.)*[A-Z]\w*/,
  // Messages of this compiler that begin with a name or that quotations cut.
  /\b(?:references (?:missing|unknown)|unknown option) \w/,
  /Did you mean "/,
  /^@:\w+ .*\b(?:must|requires)\b/,
  /calls a value requiring filter/,
  /Could not find a suitable overload/,
];

// The comment that starts a group of samples in a snippet which must fail.
const REJECTED_COMMENT = /^\s*\/\/ (?:Rejected\b|RHX\d{4}\b|Compile error\b|Error: ")/;

const collapse = (text) => text.replace(/\s+/g, " ").trim();

// The fixed parts of the messages in Haxe source text, long enough that a
// document which contains one quotes the message.
function messageFragments(source) {
  const fragments = [];
  for (const match of source.matchAll(/"((?:[^"\\\n]|\\.)*)"|'((?:[^'\\]|\\.)*)'/g)) {
    const text = (match[1] ?? match[2]).replace(/\\(["'\\])/g, "$1");
    for (const part of text.split(/\$\{[^}]*\}|\$\w+/)) {
      const fragment = collapse(part);
      if (!fragment.startsWith("#") && fragment.length >= 22 && fragment.split(" ").length >= 4) fragments.push(fragment);
    }
  }
  return fragments;
}

// Every claim of one Markdown file, in order. A block claim is
// `{ kind: "block", language, lines, line, section, mark }`; a span claim is
// `{ kind: "span", text, line, section, mark }`. `mark` is `{ name, value }`
// or null.
function readClaims(markdown) {
  const claims = [];
  const problems = [];
  const lines = markdown.split("\n");
  let section = 0;
  let pending = null;
  for (let index = 0; index < lines.length; index += 1) {
    const line = lines[index];
    const fence = line.match(FENCE);
    if (fence) {
      const [, indent, ticks, language] = fence;
      const body = [];
      const start = index + 1;
      index += 1;
      while (index < lines.length && !lines[index].trim().startsWith(ticks)) {
        body.push(lines[index].startsWith(indent) ? lines[index].slice(indent.length) : lines[index]);
        index += 1;
      }
      claims.push({ kind: "block", language, lines: body, line: start, section, mark: pending });
      pending = null;
      continue;
    }
    const mark = line.trim().match(new RegExp(`^${MARK.source}$`));
    if (mark) {
      if (pending) problems.push({ line: pending.line, message: "this mark has no fenced block after it." });
      pending = { name: mark[1], value: mark[2], line: index + 1 };
      continue;
    }
    if (line.trim() === "") continue;
    const covering = pending?.name === "unchecked" ? pending : null;
    if (pending && !covering) problems.push({ line: pending.line, message: "this mark must stand directly before a fenced block." });
    pending = null;
    if (covering) {
      while (index + 1 < lines.length && lines[index + 1].trim() !== "") index += 1;
      claims.push({ kind: "text", section, line: covering.line, mark: covering });
      continue;
    }
    if (/^#{1,6} /.test(line)) section += 1;
    // A code span can continue on the next line of a paragraph.
    let paragraph = line;
    const first = index + 1;
    if (!/^\s*(?:\||#)/.test(line)) {
      while (index + 1 < lines.length && lines[index + 1].trim() !== "" && !/^\s*(?:[-*|#]|\d+\. |`{3}|<!--)/.test(lines[index + 1])) {
        index += 1;
        paragraph += `\n${lines[index]}`;
      }
    }
    for (const span of paragraph.replace(/\n\s*/g, "\n").matchAll(new RegExp(CODE_SPAN.source, "gs"))) {
      const before = paragraph.slice(0, span.index).split("\n").length - 1;
      claims.push({
        kind: "span",
        text: span[2].trim(),
        line: first + before,
        section,
        mark: span[3] ? { name: span[3], value: span[4], line: first + before } : null,
      });
    }
  }
  if (pending) problems.push({ line: pending.line, message: "this mark has no fenced block after it." });
  return { claims, problems };
}

const isMessage = (text, fragments) =>
  HAXE_MESSAGES.some((pattern) => pattern.test(text)) || fragments.some((fragment) => collapse(text).includes(fragment));

// The messages that a block quotes. `count` is the number of cases in its mark:
// with one case the block is one quotation, and with more each line is one.
function quotedMessages(claim, count) {
  if (claim.kind === "span") return [claim.text];
  if (claim.language === "json") {
    // A `FORMAT=json` document: rebuild the compiler line from its fields.
    return JSON.parse(claim.lines.join("\n")).diagnostics
      .map((entry) => `${entry.file}:${entry.line}: characters ${entry.column}-${entry.endColumn} : ${entry.message}`);
  }
  // `[hxruby]` lines come from the Rake tasks: test/diagnostics_test.rb owns them.
  const lines = claim.lines.filter((line) => line.trim() !== "" && !line.startsWith("[hxruby]"));
  if (count <= 1) return [lines.join("\n")];
  const messages = [];
  for (const line of lines) {
    if (messages.length > 0 && /^(?:\s|\.\.\.)/.test(line)) messages[messages.length - 1] += `\n${line}`;
    else messages.push(line);
  }
  return messages;
}

// Splits a snippet into samples. A sample is a line at the left edge with the
// lines that belong to it. A comment opens a group: the samples after
// `// Rejected`, `// RHX2041`, `// Compile error: "..."` or `// Error: "..."`
// must fail, and the samples after any other comment must compile.
function snippetSamples(lines, allRejected) {
  const samples = [];
  let expected = allRejected ? { rejected: true } : { rejected: false };
  let current = null;
  let pastComment = false;
  lines.forEach((line, offset) => {
    if (line.trim() === "") return;
    if (/^\/\//.test(line)) {
      if (allRejected) return;
      const code = line.match(/^\/\/ (RHX\d{4})\b/)?.[1] ?? null;
      const message = line.match(/^\/\/ (?:Compile error|Error): "([^"]+)"/)?.[1] ?? null;
      const rejected = REJECTED_COMMENT.test(line);
      // The second line of a comment does not end the group.
      if (rejected || !pastComment) expected = { rejected, code, message };
      pastComment = true;
      return;
    }
    const continues = /^\s/.test(line) || /^(?:[}\])]|<\/)/.test(line);
    if (current && continues && !pastComment) {
      current.lines.push(line);
    } else {
      current = { ...expected, lines: [line], offset };
      samples.push(current);
    }
    pastComment = false;
  });
  return samples;
}

// Does `output` contain `quote`? White space is free, and `…` or `...` in the
// quotation stands for text that it leaves out.
function quoteMatches(quote, output) {
  const parts = collapse(quote).split(/\s*(?:…|\.\.\.)\s*/).filter((part) => part !== "");
  if (parts.join("").length < 8) return false;
  const text = collapse(output);
  let from = 0;
  for (const part of parts) {
    const at = text.indexOf(part, from);
    if (at < 0) return false;
    from = at + part.length;
  }
  return true;
}

// The lines of an excerpt that none of the files has. Lines keep their order
// in each file, comments are free, and `…`, `...` and `/* ... */` leave text out.
function missingExcerptLines(lines, sources) {
  const files = sources.map((source) => ({ lines: source.split("\n").map(collapse), at: 0 }));
  return lines.filter((raw) => {
    const line = collapse(raw);
    if (line === "" || line.startsWith("//") || /^(?:…|\.\.\.)$/.test(line)) return false;
    const pattern = line.split(/\s*(?:\/\*\s*\.\.\.\s*\*\/|…)\s*/)
      .map((part) => part.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")).join(".*");
    const whole = new RegExp(`^${pattern}(?: //.*)?$`);
    for (const file of files) {
      const found = file.lines.findIndex((candidate, index) => index >= file.at && whole.test(candidate));
      if (found >= 0) {
        file.at = found + 1;
        return false;
      }
    }
    return true;
  });
}

module.exports = { POSITION, REJECTED_COMMENT, collapse, isMessage, messageFragments, missingExcerptLines, quoteMatches, quotedMessages, readClaims, snippetSamples };
