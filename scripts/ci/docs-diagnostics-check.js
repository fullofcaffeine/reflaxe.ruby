#!/usr/bin/env node
// Keeps the compiler claims in the docs true (haxe_ruby-z3lb.10).
//
// README.md, docs/** and examples/**/README.md show mistakes together with the
// compile error that each one causes. This check makes every such mistake in a
// copy of the source, compiles it, and compares the quoted text with what the
// compiler prints. It also compiles the correct snippets next to them. A smoke
// test cannot do this: it knows its own expected text, not the text in a guide.
//
// The marks in the Markdown and the rules for authors are in
// docs/testing-strategy.md ("Compiler Messages In The Docs").
// scripts/ci/lib/docs-claims.js reads them. The parts here:
//
//   1. test/docs_diagnostics/cases.json names each mistake as an edit of a
//      correct source tree (an example, or test/docs_diagnostics/app);
//   2. each case is a separate cold compile, because a compile stops at its
//      first error. Four compiles run at once. A compile server does not fit:
//      it does not repeat a macro warning for a module that it kept, and it
//      answers with success and no output after the directory of its last
//      compile was deleted;
//   3. a quoted message, or a snippet with rejected lines, that has no mark
//      fails the check;
//   4. the page docs/diagnostic-examples.md is written from the same compiles,
//      with `--write`. Without it, an old page fails the check.
//
// Options: `--write` updates the page; `--only ID` compiles one case and prints
// its output; `--list` prints every claim with its mark.

const { cpSync, existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } = require("node:fs");
const { dirname, join, resolve } = require("node:path");
const { spawnSync } = require("node:child_process");
const { spawnBounded, stopRunningProcesses, vendoredReflaxeSrc } = require("./lib/haxe-compile");
const claims = require("./lib/docs-claims");
const { todoappSourcesArgs } = require("../rails/lib/todoapp-sources");

const root = resolve(__dirname, "..", "..");
const casesPath = "test/docs_diagnostics/cases.json";
const pagePath = "docs/diagnostic-examples.md";
const codesPath = "lib/hxruby/diagnostic_codes.json";
const workRoot = join(root, "test", ".generated", "docs_diagnostics", `run-${process.pid}`);
const parallel = 4;
const railsDefine = "reflaxe_ruby_rails";

// Records of the past, which quote the output of their own time.
const records = [
  /^docs\/reviews\//,
  /^docs\/plan\.md$/,
  /^docs\/release-live-evidence\.md$/,
  /^docs\/testing-strategy-review-/,
  /-(?:gpt55-prompt|1\.0-review)\.md$/,
];

const args = process.argv.slice(2);
const write = args.includes("--write");
const list = args.includes("--list");
const only = args.includes("--only") ? args[args.indexOf("--only") + 1] : null;

const started = Date.now();
const problems = [];
const problem = (place, message) => problems.push(`${place}: ${message}`);
const read = (path) => readFileSync(join(root, path), "utf8");
const tracked = (...patterns) => {
  const listed = spawnSync("git", ["ls-files", "--cached", "--others", "--exclude-standard", "--", ...patterns], { cwd: root, encoding: "utf8" });
  if (listed.status !== 0) throw new Error(`git ls-files failed: ${listed.stderr}`);
  return listed.stdout.split("\n").filter((path) => path !== "" && existsSync(join(root, path)));
};

const { cases, slots } = JSON.parse(read(casesPath));
const codes = JSON.parse(read(codesPath)).codes;

// ---- Compiles -------------------------------------------------------------

function editSource(source, edit, label) {
  const parts = source.split(edit.replace);
  if (parts.length !== 2) {
    throw new Error(`${label}: "${edit.replace}" must be in the file exactly once, found ${parts.length - 1}. Update the edit in ${casesPath}.`);
  }
  return parts.join(edit.with);
}

const sourceText = (entry, file) => read(join(entry.base, file));

// The files of a case with the mistake in them.
function mistakenSources(entry) {
  const sources = new Map(Object.entries(entry.files ?? {}).map(([file, lines]) => [file, lines.join("\n")]));
  for (const edit of entry.edits ?? []) {
    sources.set(edit.file, editSource(sources.get(edit.file) ?? sourceText(entry, edit.file), edit, `${entry.id}: ${edit.file}`));
  }
  return [...sources.values()];
}

// Copies the source tree of a case to its own directory, makes the mistake,
// and compiles there, so the compiler prints the paths of the repository.
async function compile(entry) {
  const directory = join(workRoot, entry.id);
  const base = join(directory, entry.base);
  cpSync(join(root, entry.base), base, { recursive: true });
  const put = (path, text) => {
    mkdirSync(dirname(path), { recursive: true });
    writeFileSync(path, text);
  };
  for (const edit of entry.edits ?? []) {
    const path = join(base, edit.file);
    writeFileSync(path, editSource(readFileSync(path, "utf8"), edit, `${entry.id}: ${edit.file}`));
  }
  for (const [file, lines] of Object.entries(entry.files ?? {})) put(join(base, file), `${lines.join("\n")}\n`);
  for (const [file, lines] of Object.entries(entry.output ?? {})) put(join(directory, "out", file), `${lines.join("\n")}\n`);
  const result = await spawnBounded("haxe", [
    "-D", "ruby_output=out",
    "-D", "reflaxe_runtime",
    ...(entry.rails === false ? [] : ["-D", railsDefine]),
    ...(entry.defines ?? []).flatMap((define) => ["-D", define]),
    "-cp", join(root, "src"),
    "-cp", entry.base,
    "-cp", vendoredReflaxeSrc,
    "--macro", "reflaxe.ruby.CompilerBootstrap.Start()",
    "--macro", "reflaxe.ruby.CompilerInit.Start()",
    // The todoapp has no main class.
    ...(entry.main || existsSync(join(base, "Main.hx")) ? ["-main", entry.main ?? "Main"] : todoappSourcesArgs(entry.base)),
  ], { cwd: directory });
  rmSync(directory, { force: true, recursive: true });
  // eslint-disable-next-line no-control-regex
  const text = `${result.stdout}${result.stderr}`.replace(/\x1b\[[0-9;]*m/g, "")
    .replaceAll(`${root}/`, "").replaceAll(`${entry.base}/`, "");
  return { status: result.status, text };
}

async function compileAll(entries) {
  const results = new Map();
  const queue = [...entries];
  await Promise.all(Array.from({ length: parallel }, async () => {
    for (let entry = queue.shift(); entry; entry = queue.shift()) {
      try {
        results.set(entry.id, await compile(entry));
      } catch (error) {
        problem(casesPath, error.message);
      }
    }
  }));
  return results;
}

const position = new RegExp(`^\\s*${claims.POSITION.source}`, "gm");
const withoutPositions = (text) => text.replace(position, "");
// Haxe repeats the position on each line that continues a message.
const joinContinuations = (text) => text.replace(new RegExp(`\\n\\s*${claims.POSITION.source}(?=\\.\\.\\. )`, "g"), "\n");

function printed(entry, quote, output) {
  const plain = quote.replaceAll(`${entry.base}/`, "").replaceAll("src_haxe/", "");
  return claims.quoteMatches(plain, claims.POSITION.test(plain) ? joinContinuations(output) : withoutPositions(output));
}

const indent = (text) => text.trim().split("\n").map((line) => `      ${line}`).join("\n");

// ---- Claims ---------------------------------------------------------------

const documents = tracked("README.md", "docs/*.md", "examples/*.md")
  .filter((path) => path !== pagePath && !path.includes("/build/") && !records.some((pattern) => pattern.test(path)));
const fragments = tracked("src/*.hx", "std/*.hx").flatMap((path) => claims.messageFragments(read(path)));
const byId = new Map(cases.map((entry) => [entry.id, entry]));
const used = new Set();
const counts = { messages: 0, snippets: 0, excerpts: 0, unchecked: [], open: 0 };
const quotations = [];
const samples = [];

for (const path of documents) {
  const found = claims.readClaims(read(path));
  for (const entry of found.problems) problem(`${path}:${entry.line}`, entry.message);
  const isQuote = (claim) => (claim.kind === "span"
    ? claims.isMessage(claim.text, fragments)
    : ["", "text", "json"].includes(claim.language) && claims.isMessage(claim.lines.join("\n"), fragments));
  const errorSections = new Set(found.claims.filter((claim) => claim.mark?.name === "error" || (!claim.mark && isQuote(claim))).map((claim) => claim.section));
  for (const claim of found.claims) {
    const place = `${path}:${claim.line}`;
    const haxe = claim.kind === "block" && claim.language === "haxe";
    if (list && claim.mark) console.log(`${place}: ${claim.mark.name}: ${claim.mark.value}`);
    if (!claim.mark) {
      if (isQuote(claim)) {
        problem(place, `a compiler message without a mark: ${claims.collapse(claim.kind === "span" ? claim.text : claim.lines.join(" ")).slice(0, 110)}\n`
          + `      Add a case to ${casesPath} and put <!-- error: ID --> ${claim.kind === "span" ? "directly after the code span" : "on the line before the block"}.`);
      } else if (haxe && claim.lines.some((line) => claims.REJECTED_COMMENT.test(line))) {
        problem(place, "a snippet with rejected lines has no mark. Put <!-- compile: SLOT --> on the line before the block.");
      } else if (haxe && errorSections.has(claim.section)) {
        problem(place, "a Haxe snippet in a section that quotes a compiler message has no mark. Put <!-- source: PATH -->, <!-- compile: SLOT -->, or <!-- unchecked: REASON --> on the line before the block.");
      } else if (haxe) {
        counts.open += 1;
      }
      continue;
    }
    const { name, value } = claim.mark;
    if (name === "unchecked") {
      if (value.length < 15) problem(place, "an unchecked mark needs a reason.");
      counts.unchecked.push(`${place}: ${value}`);
    } else if (name === "error") {
      const ids = value.split(/[\s,]+/);
      const unknown = ids.filter((id) => !byId.has(id));
      if (unknown.length > 0) {
        problem(place, `no case has the id ${unknown.join(", ")} in ${casesPath}.`);
        continue;
      }
      if (haxe) {
        ids.forEach((id) => used.add(id));
        for (const line of claims.missingExcerptLines(claim.lines, ids.flatMap((id) => mistakenSources(byId.get(id))))) {
          problem(place, `the case ${ids.join(" ")} does not compile this line: ${line.trim()}`);
        }
        counts.excerpts += 1;
        continue;
      }
      const messages = claims.quotedMessages(claim, ids.length);
      if (messages.length !== ids.length) {
        problem(place, `the mark names ${ids.length} cases, but the block quotes ${messages.length} messages.`);
        continue;
      }
      ids.forEach((id, index) => {
        used.add(id);
        quotations.push({ place, id, quote: messages[index] });
      });
      counts.messages += ids.length;
    } else if (name === "source") {
      const paths = value.split(/\s+/);
      const absent = paths.filter((file) => !existsSync(join(root, file)));
      if (absent.length > 0) {
        problem(place, `the source mark names a missing file: ${absent.join(", ")}.`);
        continue;
      }
      for (const line of claims.missingExcerptLines(claim.lines, paths.map(read))) {
        problem(place, `this line is not in ${paths.join(" or ")} (in this order): ${line.trim()}`);
      }
      counts.excerpts += 1;
    } else {
      const [slotName, ...flags] = value.split(/\s+/);
      const slot = slots[slotName];
      if (!slot || flags.some((flag) => flag !== "rejected")) {
        problem(place, `unknown compile mark "${value}". The slots are: ${Object.keys(slots).join(", ")}.`);
        continue;
      }
      const parts = claims.snippetSamples(claim.lines, flags.includes("rejected"));
      const slotCase = (part, texts) => ({
        ...part,
        id: `snippet-${samples.length + 1}`,
        place: `${path}:${claim.line + part.offset + 1}`,
        base: slot.base,
        slot,
        text: texts.join("\n"),
        edits: [{ file: slot.file, replace: slot.replace, with: texts.join("\n") }, ...(slot.edits ?? [])],
      });
      const accepted = parts.filter((part) => !part.rejected);
      // The correct samples compile together, except when each one returns.
      if (accepted.length > 0 && !slot.separate) samples.push(slotCase(accepted[0], accepted.flatMap((part) => part.lines)));
      for (const part of parts) if (part.rejected || slot.separate) samples.push(slotCase(part, part.lines));
      counts.snippets += 1;
    }
  }
}

// The `Try it:` comments in the examples name an edit and its error too. A
// comment cannot hold a mark, so the case names the file and the text, and
// `prints` when the text describes the error in other words.
const tryIt = new Map();
for (const entry of cases) {
  for (const { file, text, prints } of entry.tryIt ?? []) {
    used.add(entry.id);
    tryIt.set(file, (tryIt.get(file) ?? 0) + 1);
    const comments = existsSync(join(root, file))
      ? claims.collapse(read(file).split("\n").map((line) => line.replace(/^\s*(?:\/\/|\*)\s?/, "")).join(" ")) : "";
    if (!comments.includes(claims.collapse(text))) problem(file, `the case ${entry.id} expects this text in a "Try it" comment: ${text}`);
    quotations.push({ place: file, id: entry.id, quote: prints ?? text });
    counts.messages += 1;
  }
}
for (const file of tracked("examples/*.hx").filter((path) => !path.includes("/build/"))) {
  const written = (read(file).match(/Try it: (?!the README)/g) ?? []).length;
  const checked = tryIt.get(file) ?? 0;
  if (written !== checked) {
    problem(file, `${written} "Try it:" comments, but ${checked} checked texts. Add a "tryIt" entry to a case in ${casesPath}.`);
  }
}

// ---- The page of examples ---------------------------------------------------

// The first diagnostic of the output that has the text, with the lines that
// continue it and without positions, which move when a source file changes.
function diagnostic(entry, output) {
  const messages = [];
  for (const line of joinContinuations(output).split("\n")) {
    if (claims.POSITION.test(line) || messages.length === 0) messages.push(line.replace(position, ""));
    else if (line.trim() !== "") messages[messages.length - 1] += `\n${line}`;
  }
  const wanted = entry.show ?? (entry.code?.startsWith("RHX2") ? `[${entry.code}]` : "");
  return (messages.find((message) => message.includes(wanted)) ?? messages[0]).replace(/^Warning : /, "").trim();
}

// The whole lines that an edit changes, before and after.
function changedLines(entry, edit) {
  const before = sourceText(entry, edit.file);
  const at = before.indexOf(edit.replace);
  const start = before.lastIndexOf("\n", at) + 1;
  const end = at + edit.replace.length;
  const stop = edit.replace.endsWith("\n") ? end : before.indexOf("\n", end);
  const strip = (text) => {
    const lines = text.split("\n").filter((line) => line.trim() !== "");
    const depth = Math.min(...lines.map((line) => line.match(/^\s*/)[0].length));
    return lines.map((line) => line.slice(depth));
  };
  const right = before.slice(start, stop);
  return { right: strip(right), wrong: strip(right.split(edit.replace).join(edit.with)) };
}

function examplesPage(results) {
  const shown = cases.filter((entry) => entry.title && results.has(entry.id));
  const names = new Map(codes.map((entry) => [entry.code, entry]));
  const lines = [
    "# Diagnostic Examples",
    "",
    "<!-- Generated by scripts/ci/docs-diagnostics-check.js --write. Do not edit. -->",
    "",
    "Each entry is one mistake, the message that the compiler prints for it, and",
    "the correct code. `npm run test:docs-diagnostics` makes every mistake in a copy",
    "of the named source, compiles it, and fails when this page differs, so the",
    `messages are those of this version. The page is generated from`,
    `[\`${casesPath}\`](../${casesPath}).`,
    "",
    "For the meaning of each code, read [Diagnostic Codes](diagnostic-codes.md#codes).",
    "In a message, a line that starts with `...` continues the line before it.",
    "",
  ];
  const example = (entry) => {
    const block = [entry.title, "", `Source: \`${entry.base}\`${entry.warning ? ". This is a warning." : ""}`, ""];
    const fence = (language, label, body) => block.push(label, "", `\`\`\`${language}`, ...body, "```", "");
    for (const edit of entry.edits ?? []) {
      const { wrong } = changedLines(entry, edit);
      fence("haxe", `The mistake, in \`${edit.file}\`:`, wrong.length > 0 ? wrong : ["// (the line is missing)"]);
    }
    if (entry.rails === false && entry.code) block.push(`The mistake: the build has no \`-D ${railsDefine}\`.`, "");
    for (const file of Object.keys(entry.files ?? {})) fence("haxe", `The mistake, in \`${file}\`:`, entry.files[file]);
    for (const file of Object.keys(entry.output ?? {})) block.push(`The output directory already has the file \`${file}\`.`, "");
    fence("text", "The message:", [diagnostic(entry, results.get(entry.id).text)]);
    if (entry.fix) block.push(`Correct: ${entry.fix}`, "");
    else for (const edit of entry.edits ?? []) {
      const { right } = changedLines(entry, edit);
      fence("haxe", entry.edits.length > 1 ? `Correct, in \`${edit.file}\`:` : "Correct:", right.length > 0 ? right : ["// (delete the line)"]);
    }
    return block;
  };
  lines.push("## Errors With A Code", "");
  for (const { code, name } of codes) {
    const entries = shown.filter((entry) => entry.code === code);
    if (entries.length === 0) continue;
    lines.push(`### ${code}: ${name}`, "");
    for (const entry of entries) lines.push(...example(entry));
  }
  const missing = codes.filter(({ code }) => !shown.some((entry) => entry.code === code));
  if (missing.length > 0) {
    lines.push("### Codes Without An Example", "", "These codes need more than one compile to show, or come from a Rake task:", "");
    for (const { code, name } of missing) lines.push(`- \`${code}\` (\`${name}\`)`);
    lines.push("");
  }
  lines.push("## Errors Without A Code", "");
  for (const entry of shown.filter((candidate) => !names.has(candidate.code))) {
    const [title, ...rest] = example(entry);
    lines.push(`### ${title.replace(/\.$/, "")}`, ...rest);
  }
  return `${lines.join("\n").trimEnd()}\n`;
}

// ---- Run --------------------------------------------------------------------

process.on("exit", () => {
  stopRunningProcesses();
  rmSync(workRoot, { force: true, recursive: true });
});
for (const signal of ["SIGINT", "SIGTERM"]) process.on(signal, () => process.exit(1));

async function main() {
  if (new Set(cases.map((entry) => entry.id)).size !== cases.length) problem(casesPath, "two cases have one id.");
  if (only) {
    const entry = byId.get(only) ?? samples.find((sample) => sample.id === only || sample.place === only);
    if (!entry) throw new Error(`no case ${only}`);
    const result = await compile(entry);
    console.log(`${result.text}\nstatus ${result.status}`);
    return;
  }
  const results = await compileAll([...cases, ...samples]);
  for (const entry of cases) {
    const result = results.get(entry.id);
    if (!result) continue;
    const failed = result.status !== 0;
    if (failed === (entry.warning === true)) {
      problem(casesPath, `${entry.id}: the compile must ${entry.warning ? "pass with a warning" : "fail"}, but its status is ${result.status}.\n${indent(result.text)}`);
    }
    if (entry.code?.startsWith("RHX2") && !result.text.includes(`[${entry.code}]`)) {
      problem(casesPath, `${entry.id}: the compiler does not print [${entry.code}]. It prints:\n${indent(result.text)}`);
    }
    if (!used.has(entry.id) && !entry.title) problem(casesPath, `${entry.id}: no document quotes this case. Remove it, or give it a title for ${pagePath}.`);
  }
  for (const { place, id, quote } of quotations) {
    const result = results.get(id);
    if (result && !printed(byId.get(id), quote, result.text)) {
      problem(place, `the compiler no longer prints this message (case ${id}).\n    The text says:\n${indent(quote)}\n    The compiler prints:\n${indent(result.text)}`);
    }
  }
  for (const sample of samples) {
    const result = results.get(sample.id);
    if (!result) continue;
    const here = result.text.split("\n").filter((line) => line.startsWith(`${sample.slot.file}:`)).join("\n");
    if (!sample.rejected) {
      if (result.status !== 0 || /Warning : /.test(here)) {
        problem(sample.place, `this snippet must compile without a warning, but the compiler prints:\n${indent(result.text)}\n    for:\n${indent(sample.text)}`);
      }
    } else if (sample.code ? !here.includes(`[${sample.code}]`) : result.status === 0 || here === "" || (sample.message && !here.includes(sample.message))) {
      problem(sample.place, `the snippet says that the compiler rejects this line${sample.code ? ` with ${sample.code}` : ""}, but its status is ${result.status} and it prints:\n${indent(result.text || "(nothing)")}\n    for:\n${indent(sample.text)}`);
    }
  }
  if (results.size === cases.length + samples.length) {
    const page = examplesPage(results);
    if (write) writeFileSync(join(root, pagePath), page);
    else if (!existsSync(join(root, pagePath)) || read(pagePath) !== page) {
      problem(pagePath, "the page differs from the compiler output. Run: node scripts/ci/docs-diagnostics-check.js --write");
    }
  }
  const seconds = ((Date.now() - started) / 1000).toFixed(1);
  if (list) for (const entry of counts.unchecked) console.log(`unchecked: ${entry}`);
  if (problems.length > 0) {
    for (const entry of problems) console.error(`[docs-diagnostics] ${entry}`);
    console.error(`[docs-diagnostics] FAILED: ${problems.length} problems, ${results.size} compiles in ${seconds}s`);
    process.exitCode = 1;
    return;
  }
  console.log(`[docs-diagnostics] OK: ${counts.messages} quoted messages, ${counts.snippets} compiled snippets, ${counts.excerpts} source excerpts, `
    + `${counts.unchecked.length} marked unchecked, ${counts.open} Haxe snippets outside the rule; ${results.size} compiles in ${seconds}s`);
}

main().catch((error) => {
  console.error(`[docs-diagnostics] ${error.message}`);
  process.exitCode = 1;
});
