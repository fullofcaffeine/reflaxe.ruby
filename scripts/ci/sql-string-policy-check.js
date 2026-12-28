#!/usr/bin/env node

const { readdirSync, readFileSync } = require("node:fs");
const { join, resolve } = require("node:path");

const root = resolve(__dirname, "..", "..");

const requiredDocs = [
  "docs/railshx-sql-string-policy.md",
  "docs/railshx-typed-api-production-gap-audit.md",
  "docs/railshx-escape-hatch-security-audit.md",
  "docs/railshx-query-expression-design.md",
  // The agent guidance that states the SQL/string rule. It moved from the
  // root AGENTS.md to the RailsHx std rules with the nested AGENTS.md split.
  "std/rails/AGENTS.md",
];

for (const relative of requiredDocs) {
  const content = readFileSync(join(root, relative), "utf8");
  for (const expected of [
    "typed",
    "checked",
    "escape",
  ]) {
    if (!content.toLowerCase().includes(expected)) {
      fail(`${relative} must mention ${expected} string/SQL policy class.`);
    }
  }
}

const policy = readFileSync(join(root, "docs", "railshx-sql-string-policy.md"), "utf8");
for (const expected of [
  "Typed default",
  "Checked literal",
  "Explicit escape hatch",
  "haxe.ruby-bjv.10",
  "haxe.ruby-bjv.4.1",
  "npm run test:sql-string-policy",
]) {
  if (!policy.includes(expected)) {
    fail(`SQL/string policy doc missing required content: ${expected}`);
  }
}

const expressionDesign = readFileSync(join(root, "docs", "railshx-query-expression-design.md"), "utf8");
for (const expected of [
  "Expr<TModel, TValue>",
  "Predicate<TModel>",
  "Arel is a generated Ruby backend detail",
  "Sql.unsafe",
  "haxe.ruby-6ri",
]) {
  if (!expressionDesign.includes(expected)) {
    fail(`Query expression design doc missing required content: ${expected}`);
  }
}

const canonicalRoots = [
  join(root, "examples", "active_record_model"),
  join(root, "examples", "todoapp_rails"),
];
const rawQueryPattern = /\.(where|rewhere|order|reorder|select|group|having|from|joins)\s*\(\s*["'`]/;

for (const file of hxFiles(canonicalRoots)) {
  const content = readFileSync(file, "utf8");
  const lines = content.split(/\r?\n/);
  lines.forEach((line, index) => {
    rejectRawQueryLine(file, line, index + 1);
  });
}

for (const relative of [
  "docs/railshx-sql-string-policy.md",
  "docs/railshx-query-guide.md",
  "examples/active_record_model/README.md",
  "examples/todoapp_rails/README.md",
]) {
  scanMarkdownCodeFences(join(root, relative));
}

const audit = readFileSync(join(root, "docs", "railshx-escape-hatch-security-audit.md"), "utf8");
for (const escapeName of [
  "@:railsAllowRawErb",
  "Template.external",
  "Lock.custom",
  "externalTables",
  "uncheckedRubyRoute",
  "Sql.unsafeWhere",
  "Sql.unsafeOrder",
]) {
  if (!audit.includes(escapeName)) {
    fail(`Escape hatch audit must document ${escapeName}.`);
  }
}

// Each migration operation or option that takes SQL text from the author, read from
// its declaration, so a new one cannot stay out of the audit.
const migrationApi = readFileSync(join(root, "std", "rails", "migration", "MigrationOperation.hx"), "utf8");
const sqlParameter = /\b(?:sql|rollback|up|down|expression|where)\s*:\s*String\b/;
const sqlOperations = [...migrationApi.matchAll(/^\t([A-Z]\w+)\(([^;]*)\);/gm)]
  .filter(([, , parameters]) => sqlParameter.test(parameters))
  .map(([, name]) => name);
const sqlOptionTypes = [...migrationApi.matchAll(/^typedef (\w+) = \{([\s\S]*?)^\}/gm)]
  .filter(([, , fields]) => sqlParameter.test(fields))
  .map(([, name]) => name);
for (const operation of ["ExecuteSql", "DataMigration", "AddCheckConstraint"]) {
  if (!sqlOperations.includes(operation)) {
    fail(`MigrationOperation.hx: ${operation} was not found as an operation with SQL text. Update this check with the declaration.`);
  }
}
const migrationRows = audit.split("\n").filter((line) => /^\| Migration (SQL statements|constraint expressions) \|/.test(line)).join("\n");
for (const operation of sqlOperations) {
  if (!migrationRows.includes(`\`${operation}\``) && !migrationRows.includes(`\`${operation}(`)) {
    fail(`Escape hatch audit must list the migration operation ${operation} with the SQL inputs of migrations.`);
  }
}
// The public place of each option type that has SQL text.
const sqlOptionPlaces = {
  ExclusionConstraintOptions: "`where` of an exclusion constraint",
  ChangeTableCheckConstraint: "`checkConstraints`",
  ChangeTableExclusionConstraint: "`exclusionConstraints`",
};
for (const type of sqlOptionTypes) {
  if (!sqlOptionPlaces[type] || !migrationRows.includes(sqlOptionPlaces[type])) {
    fail(`Escape hatch audit must list the SQL text of ${type}, and sqlOptionPlaces in this check must name its place.`);
  }
}
for (const file of hxFiles([join(root, "examples")])) {
  const used = readFileSync(file, "utf8").match(/\b(?:ExecuteSql|DataMigration)\s*\(/);
  if (used) {
    fail(`${relativePath(file)} uses ${used[0]}...). The audit says that no example does; use a typed operation or Backfill.`);
  }
}

function hxFiles(roots) {
  const out = [];
  for (const rootDir of roots) {
    collect(rootDir, out);
  }
  return out;
}

function collect(dir, out) {
  for (const entry of readdirSync(dir, { withFileTypes: true })) {
    const path = join(dir, entry.name);
    if (entry.isDirectory()) {
      collect(path, out);
    } else if (entry.isFile() && entry.name.endsWith(".hx")) {
      out.push(path);
    }
  }
}

function scanMarkdownCodeFences(file) {
  const lines = readFileSync(file, "utf8").split(/\r?\n/);
  let inFence = false;
  let fenceLanguage = "";
  lines.forEach((line, index) => {
    const fence = line.match(/^```(\S*)/);
    if (fence) {
      inFence = !inFence;
      fenceLanguage = inFence ? fence[1].toLowerCase() : "";
      return;
    }
    if (inFence && ["haxe", "hx", "ruby", "rb"].includes(fenceLanguage)) {
      rejectRawQueryLine(file, line, index + 1);
    }
  });
}

function rejectRawQueryLine(file, line, lineNumber) {
  if (rawQueryPattern.test(line) && !line.includes("railshx:allow-raw-sql-example")) {
    fail(`${relativePath(file)}:${lineNumber} uses a raw SQL/string query fragment. Use typed refs/builders or an explicit audited escape hatch.`);
  }
}

function relativePath(path) {
  return path.slice(root.length + 1);
}

function fail(message) {
  console.error(`[sql-string-policy] ${message}`);
  process.exit(1);
}
