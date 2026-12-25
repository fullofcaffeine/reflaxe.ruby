#!/usr/bin/env node

// Checked inventory of every raw Ruby and print-then-reembed site in the
// compiler (docs/ruby-ast-and-semantic-lowering.md, "Raw And Print-Reembed
// Inventory").
//
// Site identity is deliberately independent of source position. An entry is
// keyed by its file, its enclosing function, its token, the trimmed text of
// its source line, and its occurrence among identical lines in that function.
// Line and column numbers are computed on every run and printed in
// diagnostics, but they are never written to the committed JSON. An edit
// elsewhere in a file therefore leaves the committed inventory byte-identical,
// and two compiler pull requests conflict in the JSON only when they change
// neighbouring sites.

const { createHash } = require("node:crypto");
const { existsSync, readFileSync, readdirSync, statSync, writeFileSync } = require("node:fs");
const { join, relative, resolve } = require("node:path");

const root = resolve(__dirname, "..", "..");
const sourceRoot = join(root, "src", "reflaxe", "ruby");
const inventoryPath = join(root, "docs", "ruby-ast-lowering-inventory.json");
const update = process.env.UPDATE_RUBY_AST_INVENTORY === "1";

const tokens = [
  "RubyRawExpr(",
  "RubyRawStatement(",
  "RubyASTPrinter.printExpr(",
  "RubyASTPrinter.printFile(",
  "RubyASTPrinter.printEmbeddedExpr(",
  "RubyASTPrinter.printEmbeddedStatements(",
  "RubyASTPrinter.printEmbeddedReceiver(",
  "printInlineExpr(",
  "printReceiver(",
  "statementToInlineRuby(",
];

const categories = [
  {
    id: "explicit-authorized-raw-ruby",
    owner: "RawInjectionPolicy and the explicit ruby.Syntax/native extension boundary",
    evidence: ["npm run test:strict-boundaries", "npm run test:ruby-extensions"],
    action: "Retain only at checked, user-authorized raw Ruby seams.",
  },
  {
    id: "validated-framework-artifact",
    owner: "Focused RailsHx artifact extractors and their compiler delegates",
    evidence: ["npm run test:rails-integration", "npm run test:rails-runtime"],
    action: "Move ordinary Ruby syntax into focused IR emitters as each Rails slice is extracted.",
  },
  {
    id: "core-lowering-migration",
    owner: "RubyCompiler core TypedExpr lowering",
    evidence: [
      "npm run test:core-subset",
      "npm run test:ruby-loop-control",
      "npm run test:ruby-unsupported-expressions",
      "npm run test:snapshots",
    ],
    action: "Replace ordinary Ruby syntax and semantic transforms with structural RubyAST slices.",
  },
  {
    id: "callable-lowering-migration",
    owner: "Ruby callable ABI and RubyCallablePlan",
    evidence: [
      "npm run test:ruby-owned-blocks",
      "npm run test:ruby-keyword-rest",
      "npm run test:ruby-callable-inheritance",
      "npm run test:ruby-callable-abi-example",
    ],
    action: "Keep decisions in the validated callable plan and migrate remaining adapter text structurally.",
  },
  {
    id: "compatibility-semantic-boundary",
    owner: "RubyHx profile and hxruby compatibility semantics",
    evidence: ["npm run test:profile-resolver", "npm run test:runtime-usage", "npm run test:unitstd-ruby"],
    action: "Retain only where target syntax is secondary to an independently tested semantic bridge.",
  },
  {
    id: "target-declaration-migration",
    owner: "RubyCompiler declaration lowering",
    evidence: ["npm run test:class-members", "npm run test:enum-adt", "npm run test:ruby-extensions"],
    action: "Add declaration nodes incrementally without changing public Ruby shape.",
  },
  {
    id: "print-reembed-debt",
    owner: "RubyAST and RubyCompiler structural lowering",
    evidence: ["npm run test:ruby-ast-inventory", "npm run test:snapshots"],
    action: "Remove print-then-reembed bridges family by family; never add one to a migrated path.",
  },
  {
    id: "ast-infrastructure",
    owner: "RubyAST, RubyASTValidator, and RubyASTPrinter",
    evidence: ["npm run test:ruby-ast"],
    action: "Retain the raw node definitions while validating structural nodes before printing.",
  },
  {
    id: "final-output-boundary",
    owner: "RubyOutputIterator",
    evidence: ["npm run test:hello-world", "npm run test:haxelib-package"],
    action: "Retain exactly one AST-to-file print at the final compiler output boundary.",
  },
];

const explicitRawFunctions = new Set([
  "compileRubyExtensionExpr",
  "compileRubyInjection",
  "compileUntypedDefaultExpr",
]);

const declarationFunctions = new Set([
  "compileClassImpl",
  "compileEnumBody",
  "compileMathConstantField",
  "compileVarField",
  "declareMethod",
  "declareVariable",
  "haxeInterfaceIncludeStatements",
  "lateStatements",
  "requirePreludeStatements",
  "rubyExtensionStatements",
  "typeNameMetadata",
]);

const compatibilityFunctions = new Set([
  "compileBinaryOp",
  "compileIncrementExpr",
  "compileStdStaticCall",
  "compileStringCall",
  "lowerArrayMember",
  "lowerStringStatic",
  "rubyStringToolsHex",
  "rubyStringToolsHtmlEscape",
  "rubyStringToolsReplace",
  "staticRuntimeMethodValue",
]);

function fail(message) {
  console.error("[ruby-ast-inventory] ERROR: " + message);
  process.exit(1);
}

function haxeFiles(directory) {
  const files = [];
  for (const entry of readdirSync(directory, { withFileTypes: true })) {
    const path = join(directory, entry.name);
    if (entry.isDirectory()) {
      files.push(...haxeFiles(path));
    } else if (entry.isFile() && entry.name.endsWith(".hx")) {
      files.push(path);
    }
  }
  return files.sort();
}

function categoryFor(file, token, functionName) {
  if (file.startsWith("src/reflaxe/ruby/ast/")) {
    return "ast-infrastructure";
  }
  if (file === "src/reflaxe/ruby/RubyOutputIterator.hx" && token === "RubyASTPrinter.printFile(") {
    return "final-output-boundary";
  }
  if (
    token === "RubyASTPrinter.printExpr(" ||
    token === "RubyASTPrinter.printFile(" ||
    token === "RubyASTPrinter.printEmbeddedExpr(" ||
    token === "RubyASTPrinter.printEmbeddedStatements(" ||
    token === "RubyASTPrinter.printEmbeddedReceiver(" ||
    token === "printInlineExpr(" ||
    token === "printReceiver(" ||
    token === "statementToInlineRuby("
  ) {
    return "print-reembed-debt";
  }
  if (explicitRawFunctions.has(functionName)) {
    return "explicit-authorized-raw-ruby";
  }
  if (/(Callable|Keyword|RubyBlock|MethodValue)/.test(functionName)) {
    return "callable-lowering-migration";
  }
  if (declarationFunctions.has(functionName)) {
    return "target-declaration-migration";
  }
  if (file.startsWith("src/reflaxe/ruby/rails/")) {
    return "validated-framework-artifact";
  }
  if (
    /(Rails|ActionCable|ActionController|ActionMailer|ActiveJob|ActiveRecord|ActiveStorage|ActiveSupport|Turbo|Template)/.test(
      functionName,
    )
  ) {
    return "validated-framework-artifact";
  }
  if (compatibilityFunctions.has(functionName)) {
    return "compatibility-semantic-boundary";
  }
  return "core-lowering-migration";
}

function compareText(left, right) {
  return left < right ? -1 : left > right ? 1 : 0;
}

/**
 * Order entries by identity, never by source position, so moving a function
 * or adding a site elsewhere does not reorder unrelated entries.
 */
function compareEntries(left, right) {
  return (
    compareText(left.file, right.file) ||
    compareText(left.function, right.function) ||
    compareText(left.token, right.token) ||
    compareText(left.snippet, right.snippet) ||
    left.occurrence - right.occurrence
  );
}

/**
 * Scan one source text. Each returned site carries its stable identity and,
 * separately, its current `line`/`column`. The position is diagnostic-only:
 * `committedEntry` drops it before anything is written or compared.
 */
function scanSource(file, text) {
  const lines = text.split(/\r?\n/);
  const occurrences = new Map();
  const entries = [];
  let functionName = "<module>";

  for (let lineIndex = 0; lineIndex < lines.length; lineIndex++) {
    const line = lines[lineIndex];
    const declaration = line.match(
      /^\s*(?:(?:public|private|static|inline|override)\s+)*function\s+([A-Za-z0-9_]+)/,
    );
    if (declaration) {
      functionName = declaration[1];
    }
    const snippet = line.trim();

    for (const token of tokens) {
      let from = 0;
      while (from < line.length) {
        const column = line.indexOf(token, from);
        if (column === -1) {
          break;
        }
        const tokenName = token.slice(0, -1);
        const occurrenceKey = functionName + "\u0000" + tokenName + "\u0000" + snippet;
        const occurrence = (occurrences.get(occurrenceKey) || 0) + 1;
        occurrences.set(occurrenceKey, occurrence);
        entries.push({
          id:
            file +
            "::" +
            functionName +
            "::" +
            tokenName +
            "::" +
            createHash("sha256").update(snippet).digest("hex").slice(0, 10) +
            "::" +
            occurrence,
          file,
          function: functionName,
          token: tokenName,
          occurrence,
          category: categoryFor(file, token, functionName),
          snippet,
          line: lineIndex + 1,
          column: column + 1,
        });
        from = column + token.length;
      }
    }
  }
  return entries;
}

function scanSources(sources) {
  return sources.flatMap((source) => scanSource(source.file, source.text)).sort(compareEntries);
}

/** The committed shape of a site: its identity and classification, no position. */
function committedEntry(entry) {
  return {
    id: entry.id,
    file: entry.file,
    function: entry.function,
    token: entry.token,
    occurrence: entry.occurrence,
    category: entry.category,
    snippet: entry.snippet,
  };
}

function renderInventory(scanned) {
  return (
    JSON.stringify(
      {
        schemaVersion: 2,
        generatedBy: "scripts/ci/ruby-ast-inventory-check.js",
        issue: "https://github.com/fullofcaffeine/reflaxe.ruby/issues/20",
        scope: "src/reflaxe/ruby/**/*.hx",
        note:
          "Counts are migration-planning evidence, not a product-quality score. Category ownership and focused behavior tests are the contract. Entries are keyed by file, function, token, source text, and occurrence; line numbers are computed at check time and are not stored.",
        categories,
        entries: scanned.map(committedEntry),
      },
      null,
      2,
    ) + "\n"
  );
}

/**
 * Compare committed entries with the scanned sites by stable id.
 * `added` are source sites with no entry; `removed` are entries with no site.
 */
function compareInventory(committedEntries, scanned) {
  const committedIds = new Set(committedEntries.map((entry) => entry.id));
  const scannedIds = new Set(scanned.map((entry) => entry.id));
  return {
    added: scanned.filter((entry) => !committedIds.has(entry.id)),
    removed: committedEntries.filter((entry) => !scannedIds.has(entry.id)),
  };
}

function describeSite(entry) {
  const position = entry.line === undefined ? "" : ":" + entry.line + ":" + entry.column;
  return entry.file + position + " in " + entry.function + " (" + entry.token + "): " + entry.snippet;
}

const categoryIds = new Set(categories.map((category) => category.id));
for (const category of categories) {
  if (!category.owner || !Array.isArray(category.evidence) || category.evidence.length === 0 || !category.action) {
    fail("category " + category.id + " must record an owner, executable evidence, and an action");
  }
}

const sources = haxeFiles(sourceRoot).map((path) => ({
  file: relative(root, path).split("\\").join("/"),
  text: readFileSync(path, "utf8"),
}));
const entries = scanSources(sources);
const entryIds = new Set();
for (const entry of entries) {
	if (!categoryIds.has(entry.category)) {
		fail("unclassified source site: " + describeSite(entry));
	}
	if (entryIds.has(entry.id)) {
		fail("duplicate inventory site id: " + entry.id);
	}
	entryIds.add(entry.id);
}

for (const functionName of [
	"compileExpr",
	"compileAssignable",
	"compileRubyReceiverCall",
	"compileRubyCallableCall",
	"compileRubyInstanceMethodValue",
	"compileRubyKeywordArgs",
	"compileRubyKeywordArgValue",
	"compileRailsStatusArg",
	"compileRailsLocalsHash",
]) {
	const seams = entries.filter((entry) => entry.function === functionName);
	if (seams.length !== 0) {
		fail(functionName + " must stay fully structural; found " + seams.map((entry) => entry.token).join(", "));
	}
}

function requireIncludes(source, expected, label) {
	if (!source.includes(expected)) {
		fail(label + " is missing structural source contract: " + expected);
	}
}

function forbidIncludes(source, forbidden, label) {
	if (source.includes(forbidden)) {
		fail(label + " reintroduced migrated raw/ambient contract: " + forbidden);
	}
}

const compiler = readFileSync(join(sourceRoot, "RubyCompiler.hx"), "utf8");
const ast = readFileSync(join(sourceRoot, "ast", "RubyAST.hx"), "utf8");
const printer = readFileSync(join(sourceRoot, "ast", "RubyASTPrinter.hx"), "utf8");
const arrayIndexLowering = readFileSync(join(sourceRoot, "compiler", "RubyArrayIndexLowering.hx"), "utf8");
const castLowering = readFileSync(join(sourceRoot, "compiler", "RubyCastLowering.hx"), "utf8");
const railsStrongParams = readFileSync(join(sourceRoot, "rails", "RailsStrongParams.hx"), "utf8");
const callablePlan = readFileSync(join(sourceRoot, "compiler", "RubyCallablePlan.hx"), "utf8");
const exceptionLowering = readFileSync(join(sourceRoot, "compiler", "RubyExceptionLowering.hx"), "utf8");
const int32Lowering = readFileSync(join(sourceRoot, "compiler", "RubyInt32Lowering.hx"), "utf8");
const loopLowering = readFileSync(join(sourceRoot, "compiler", "RubyLoopLowering.hx"), "utf8");
const referenceLowering = readFileSync(join(sourceRoot, "compiler", "RubyReferenceLowering.hx"), "utf8");
const switchLowering = readFileSync(join(sourceRoot, "compiler", "RubySwitchLowering.hx"), "utf8");
const railsCallArgumentPlan = readFileSync(join(sourceRoot, "rails", "RailsCallArgumentPlan.hx"), "utf8");
const railsStaticReferenceLowering = readFileSync(join(sourceRoot, "rails", "RailsStaticReferenceLowering.hx"), "utf8");
const privateFields = readFileSync(join(sourceRoot, "compiler", "RubyPrivateFields.hx"), "utf8");
const railsActionVisibility = readFileSync(join(sourceRoot, "rails", "RailsActionVisibility.hx"), "utf8");
const memberNames = readFileSync(join(sourceRoot, "naming", "RubyMemberNames.hx"), "utf8");
const staticInitOrder = readFileSync(join(sourceRoot, "compiler", "RubyStaticInitOrder.hx"), "utf8");
const dynamicMethods = readFileSync(join(sourceRoot, "compiler", "RubyDynamicMethods.hx"), "utf8");

for (const expected of [
	"case TArray(target, index): reflaxe.ruby.compiler.RubyArrayIndexLowering.read(target, index, compileExpr, hxrubyCall);",
	"reflaxe.ruby.compiler.RubyCastLowering.checked(inner, target, compileExpr(inner),",
	"return RubyStatementSequence(compileStatementList(RubyIdentityCarrier.statements(exprs)));",
	"RubyBegin(compileBlockValue(exprs));",
	"RubyConditional(compileExpr(cond), compileExpr(eThen), eElse == null ? RubyNil : compileExpr(eElse));",
	"return RubyExprStatement(compileSwitch(switchExpr, cases, edef, compileFunctionBody));",
	"return reflaxe.ruby.compiler.RubySwitchLowering.compile(switchExpr, cases, edef, compileExpr, compileBody, allocateSyntheticLocalName);",
	"return RubyExprStatement(applyExceptionLowering(RubyExceptionLowering.compileTry(",
	"return RubyExprStatement(applyExceptionLowering(RubyExceptionLowering.compileThrow(",
	"static function applyExceptionLowering(result:RubyExceptionLoweringResult):RubyExpr",
	"arithmeticHost(compileExpr)) ?? RubyBinary(binopToRuby(op), compileExpr(lhs), compileExpr(rhs));",
	"return RubyLoopLowering.compileFor(iteratorName, variableName, compileExpr(iterable), compileFunctionBody(body),",
	"RubyBlockSemantics.loopPassCaptures(body, null, localName), allocateSyntheticLocalName);",
	"RubyBlockSemantics.loopPassCaptures(body, v, localName));",
	"RailsStaticReferenceLowering.token(classRef.toString(), fieldRef.toString())",
	"RailsStaticReferenceLowering.token(fullTypeName(classType.pack, classType.name),",
	"RubyReferenceLowering.knownStaticValue(fullTypeName(classType.pack, classType.name), field.name)",
	"RubyPlaceLowering.read(RailsActionVisibility.reachVariable(access, place, false), hxrubyCall);",
	"RubyReferenceLowering.resolvedOwner(moduleTypeName(moduleType));",
	"return RubyExprStatement(RubyBreak);",
	"return RubyExprStatement(RubyNext);",
	"railsPermitSpecField: params -> RailsStrongParams.field(params, compileExpr)",
	"allocateSyntheticLocalName(\"hx_iter_\" + variableName + \"_\" + pos.min)",
	"var callablePlan = RubyCallablePlan.resolve(field, contract);",
	"return compileRubyCallableCall(compileExpr(target), method, params, contract);",
	"RubyPositionalArgument(compileExpr(unwrapRubyCarrier(",
	'return specialCalls.methodValue(target, access, functionType) ?? RubyCall(compileExpr(target), "method", [RubySymbol(rubyName)]);',
	"RubyKeywordRecords.literal(keyword, field.expr, value -> compileRubyKeywordArgValue(field.name, value))",
	"RailsCallArgumentPlan.classifyStatus(expr)",
	"RailsCallArgumentPlan.classifyLocals(expr)",
	"static var activeRubyCallableContext:Null<ActiveRubyCallableContext> = null;",
	"static function hxrubyCall(helper:RubyRuntimeHelper, args:Array<RubyExpr>):RubyExpr",
	"return RubyRuntimeCall(RubyRuntimePlan.select(helper), args);",
	'classBody.push(RubyDeclarationBlock("class_methods", concernClassMethods));',
	"RubyDynamicMethods.accessors(rubyFieldName(field.field.name, null, field.classType)",
]) {
	requireIncludes(compiler, expected, "RubyCompiler");
}
for (const expected of [
	"class RubySwitchLowering",
	"return RubyCase(scrutinee, branches, edef == null ? null : compileBody(edef));",
	"var equalityCase = RubyCase(null, branches, edef == null ? null : compileBody(edef));",
	'RubyBinary("==", subject, compileCaseValue(value, compileExpr))',
]) {
	requireIncludes(switchLowering, expected, "RubySwitchLowering");
}
for (const expected of [
	"class RubyExceptionLowering",
	"expr: RubyBeginRescue(body, rescues),",
	"expr: RubyRaise(constructsHaxeException(thrown) ? value : runtimeCall(RubyRuntimeHelper.ExceptionWrap, [value])),",
	"RubyRuntimeHelper.ExceptionCaught",
	"RubyRuntimeHelper.IsOfType",
	"body: [RubyExprStatement(RubyRaise())]",
]) {
	requireIncludes(exceptionLowering, expected, "RubyExceptionLowering");
}
for (const forbidden of [
	"statementToInlineRuby",
	"renderSwitch(",
	"renderTry(",
	"renderFor(",
	"loopIteratorExpression(",
	"RubyRawStatement(\"break\")",
	"RubyRawStatement(\"next\")",
	"RubyRawExpr(\"break\")",
	"RubyRawExpr(\"next\")",
	"HxException.new(",
	"directYieldBlockVariableId",
	"activeRubyKeywordCarrier",
	"withDirectYieldBlock",
	"withActiveRubyKeywordCarrier",
	'hxrubyCall("',
	"case TArray(target, index): RubyRawExpr",
	'RubyRawExpr(":\\\"\\\"")',
	'RubyRawExpr(rubySymbolLiteral(value))',
	'RubyRawExpr(rubySymbolLiteral(RubyNaming.toMethodName(value)))',
	'RubyRawExpr("(" + printParam(params, 0) + ").to_sym")',
	'RubyRawExpr("{}")',
	'return key == null ? RubyRawExpr("{(" + printParam(params, 0) + ").to_sym => " + children + "}")',
	"RubyRawExpr(reflaxe.ruby.ast.RubyASTPrinter.printExpr(compileExpr(target)))",
	"RubyRawExpr(simplifyRubyIdentityBegin(printInlineExpr(remaining[index])))",
	"RubyRawExpr(simplifyRubyIdentityBegin(printInlineExpr(param)))",
	'RubyRawExpr(printInlineExpr(target) + ".method(:"',
	"RubyRawExpr(printKeywordArgValue(",
	"RubyRawExpr(enumRubyConstantPath(",
	"RubyRawExpr(actionControllerStaticToken(",
	'RubyRawExpr("-> { " + RubyASTPrinter.printExpr(iteratorExpr)',
	'RubyRawExpr(printInlineExpr(target) + "." + fieldAccessName(access))',
	"case _: RubyRawExpr(printInlineExpr(expr))",
	"actionControllerStaticToken(",
	"staticRuntimeMethodValue(",
	// Class-level declarations are structural RubyAST nodes (haxe_ruby-0yfx.2).
	'RubyRawStatement("include "',
	'RubyRawStatement("extend ActiveSupport::Concern")',
	'RubyRawStatement("require "',
	'RubyRawStatement("require_relative "',
	'RubyRawStatement("def self.__hx_name()',
	'RubyRawStatement("def self.__hx_fields()',
	'RubyRawStatement("def self.__hx_constructs()',
	// The concern class methods and the dynamic-method accessors are structural (haxe_ruby-0yfx.8).
	'RubyRawStatement("class_methods do',
	"define_singleton_method(:",
	"instance_variable_defined?(:",
	"attr_accessor :\" + name",
	'name = "self." + name;',
	"printActiveStorageAttachableValue(",
	"printActiveStorageAttachableHash(",
	"printActionMailerAttachmentValue(",
	"printActionMailerAttachmentHash(",
	// Template Ruby is named in its own local-name scope and identity blocks
	// are recognized on the typed AST (RailsTemplateRubyScope,
	// RubyIdentityCarrier); printed text is never rewritten.
	"simplifyRubyIdentityBegin(",
	"simplifyTemplateRubyIdentityBegin(",
	"simplifyRubyCompilerLocalNames(",
	"haxeSourceLocalName(",
]) {
	forbidIncludes(compiler, forbidden, "RubyCompiler");
}
for (const expected of [
	"enum RailsStatusArgumentPlan",
	"enum RailsLocalsArgumentPlan",
	"class RailsCallArgumentPlan",
	"public static function classifyStatus(expr:TypedExpr)",
	"public static function classifyLocals(expr:TypedExpr)",
	"RailsStatusSymbol(RubyNaming.toLocalName(value))",
	"RailsLocalsProjection(source",
	'"rails.action_controller._Status.Status_Impl_"',
]) {
	requireIncludes(railsCallArgumentPlan, expected, "RailsCallArgumentPlan");
}
for (const forbidden of ["RubyRawExpr(", "RubyRawStatement(", "RubyASTPrinter.", "Dynamic", "Any", "Reflect", "cast"]) {
	forbidIncludes(railsCallArgumentPlan, forbidden, "RailsCallArgumentPlan");
}
// Index and cast guards stay structural: plain RubyIndex, a conditional, or a
// closed runtime helper call.
for (const expected of [
	"class RubyArrayIndexLowering",
	"return RubyIndex(compileExpr(target), compileExpr(index));",
	"return runtime(RubyRuntimeHelper.ArrayGet, [compileExpr(target), compileExpr(index)]);",
	"RubyIndex(receiver, raisingRuntime(RubyRuntimeHelper.ArrayWriteIndex, arguments));",
]) {
	requireIncludes(arrayIndexLowering, expected, "RubyArrayIndexLowering");
}
for (const expected of [
	"case TConst(TString(value)): RubySymbol(isExact(params[1]) ? value : keyName(value));",
	'case _: RubyCall(compileExpr(params[0]), "to_sym", []);',
	"RubySymbolHash([{key: isExact(params[2]) ? value : keyName(value), value: children}]);",
]) {
	requireIncludes(railsStrongParams, expected, "RailsStrongParams");
}
requireIncludes(castLowering, "return raisingRuntime(RubyRuntimeHelper.CheckedCast, [value, typeReference()]);", "RubyCastLowering");
// An instance variable place stays structural: `receiver.name` through
// RubyReferenceLowering, or a SendPlace (haxe_ruby-fj0j.43).
requireIncludes(privateFields, "SendPlace(receiver, name) : NativePlace(RubyReferenceLowering.member(receiver,", "RubyPrivateFields");
requireIncludes(railsActionVisibility, "case NativePlace(RubyMember(receiver, name)) if (!isSelf(receiver) && isPrivateVariableAccess(access, write)):", "RailsActionVisibility");
for (const forbidden of ["RubyRawExpr(", "RubyRawStatement(", "RubyASTPrinter."]) {
	forbidIncludes(privateFields, forbidden, "RubyPrivateFields");
	forbidIncludes(railsActionVisibility, forbidden, "RailsActionVisibility");
	forbidIncludes(memberNames, forbidden, "RubyMemberNames");
	forbidIncludes(exceptionLowering, forbidden, "RubyExceptionLowering");
	forbidIncludes(arrayIndexLowering, forbidden, "RubyArrayIndexLowering");
	forbidIncludes(castLowering, forbidden, "RubyCastLowering");
	forbidIncludes(int32Lowering, forbidden, "RubyInt32Lowering");
	forbidIncludes(loopLowering, forbidden, "RubyLoopLowering");
	forbidIncludes(referenceLowering, forbidden, "RubyReferenceLowering");
	forbidIncludes(railsStaticReferenceLowering, forbidden, "RailsStaticReferenceLowering");
}
for (const expected of [
	"class RubyReferenceLowering",
	"RubyConstantPath(path)",
	"RubyMember(receiver, name)",
	'return path == "self" ? RubyLocal("self") : constant(path);',
	'RubyCall(resolvedOwner(ownerPath), "method", [RubySymbol(rubyName)])',
	"public static function knownStaticValue",
	"public static function mathConstant",
]) {
	requireIncludes(referenceLowering, expected, "RubyReferenceLowering");
}
for (const expected of [
	"class RailsStaticReferenceLowering",
	'RubyIndex(RubyConstantPath("Mime"), RubySymbol("html"))',
	'RubyConstantPath("Mime::ALL")',
	'RubySymbol("native_app")',
]) {
	requireIncludes(railsStaticReferenceLowering, expected, "RailsStaticReferenceLowering");
}
for (const expected of [
	"RubyStatementSequence(body:Array<RubyStatement>);",
	"RubyMember(receiver:RubyExpr, name:String);",
	"RubyConstantPath(path:String);",
	"RubyCase(scrutinee:Null<RubyExpr>",
	"RubyBeginRescue(body:Array<RubyStatement>, rescues:Array<RubyRescueClause>);",
	"RubyRaise(?exception:RubyExpr);",
	"RubyBreak;",
	"RubyNext;",
	"RubyRuntimeCall(use:RubyRuntimeUse",
	"RubySymbol(value:String);",
	"RubySymbolHash(fields:Array<RubyHashField>);",
	"RubySingletonClassDecl(body:Array<RubyStatement>);",
	"RubySingletonMethodDecl(name:String, args:Array<RubyMethodParameter>, body:Array<RubyStatement>);",
	"RubyAttributeDecl(kind:RubyAttributeKind, name:String, visibility:RubyMemberVisibility);",
	"RubyVisibilityDecl(visibility:RubyMemberVisibility, name:String);",
	"RubyModuleMixinDecl(kind:RubyMixinKind, module:String);",
	"RubyRequireDecl(kind:RubyRequireKind, path:String);",
	"RubyInstanceVariable(name:String);",
	"RubyDeclarationBlock(method:String, body:Array<RubyStatement>);",
	"RubyReturnIf(value:RubyExpr, cond:RubyExpr);",
	"RubyDefineSingletonMethod(name:String, args:Array<RubyMethodParameter>, body:Array<RubyStatement>);",
]) {
	requireIncludes(ast, expected, "RubyAST");
}
for (const expected of [
	"class RubyDynamicMethods",
	'RubyReturnIf(RubyInstanceVariable(storage), RubyCall(null, "instance_variable_defined?", [RubySymbol("@" + storage)]))',
	'RubyDefineSingletonMethod(name, [RubyRestParameter("args")]',
]) {
	requireIncludes(dynamicMethods, expected, "RubyDynamicMethods");
}
for (const forbidden of ["RubyRawExpr(", "RubyRawStatement(", "RubyASTPrinter.", "reflaxe.ruby.RubyCompiler"]) {
	forbidIncludes(dynamicMethods, forbidden, "RubyDynamicMethods");
}
for (const expected of [
	"RubySingletonMethodDecl(DEFERRED_METHOD, [], assignments.concat(call))",
	"RubyKernelCallLowering.requireInClassBody(node.type, line)",
]) {
	requireIncludes(staticInitOrder, expected, "RubyStaticInitOrder");
}
forbidIncludes(staticInitOrder, 'RubyMethodDecl("self."', "RubyStaticInitOrder");
forbidIncludes(staticInitOrder, 'RubyRawStatement("require_relative \\"" + line', "RubyStaticInitOrder");
for (const expected of [
	"RubyASTValidator.validateFile(file);",
	"RubyASTValidator.validateExpr(expr);",
	"case RubyCase(scrutinee, branches, defaultBody):",
	"case RubyBeginRescue(body, rescues):",
	"case RubyRaise(exception):",
	"case RubyBreak:",
	"case RubyNext:",
	"case RubyRuntimeCall(use, args):",
	"case RubySymbol(value): rubySymbol(value);",
	"case RubyConstantPath(path): RubyConstantScope.path(path);",
	'return isSimpleRubySymbol(value) ? ":" + value : ":" + quoteRubyString(value);',
	'if (last == "!" || last == "?" || last == "=")',
	"if (!isRubyIdentPart(value.charCodeAt(i)))",
]) {
	requireIncludes(printer, expected, "RubyASTPrinter");
}
for (const expected of [
	"enum RubyOwnedBlockPlan",
	"enum RubyOwnedKeywordPlan",
	"class RubyCallablePlan",
	"validate(plan);",
]) {
	requireIncludes(callablePlan, expected, "RubyCallablePlan");
}
if (entries.filter((entry) => entry.category === "final-output-boundary").length !== 1) {
	fail("exactly one final RubyAST-to-file print boundary must remain");
}

const rendered = renderInventory(entries);

/**
 * Regression proof for the identity scheme, run in memory on the real
 * RubyCompiler.hx text on every invocation. It guards the two properties the
 * committed file depends on: unrelated edits must not change the rendered
 * inventory, and a site that appears, disappears, or moves to another function
 * must be reported.
 */
function selfTestStableIdentity() {
  const compilerFile = "src/reflaxe/ruby/RubyCompiler.hx";
  const compilerSource = sources.find((source) => source.file === compilerFile);
  if (!compilerSource) {
    fail("identity self-test cannot find " + compilerFile);
  }
  const withCompilerLines = (lines) =>
    scanSources(sources.map((source) => (source === compilerSource ? { file: source.file, text: lines.join("\n") } : source)));
  const committed = entries.map(committedEntry);
  const lines = compilerSource.text.split("\n");
  const firstFunction = lines.findIndex((line) => /^\s*(?:(?:public|private|static|inline|override)\s+)*function\s+/.test(line));
  const compilerSites = entries.filter((entry) => entry.file === compilerFile);
  if (firstFunction === -1 || compilerSites.length === 0) {
    fail("identity self-test needs a function and a raw/print site in " + compilerFile);
  }
  const probe = (body) => ["", "\tstatic function inventoryIdentityProbe() {", ...body, "\t}", ""];
  const insertProbe = (base, body) => [...base.slice(0, firstFunction), ...probe(body), ...base.slice(firstFunction)];

  // 1. A blank line and an unrelated function near the top of the file.
  const shifted = withCompilerLines(insertProbe(lines, ["\t\treturn 0;"]));
  if (renderInventory(shifted) !== rendered) {
    fail("identity self-test: an unrelated function near the top of " + compilerFile + " changed the inventory");
  }
  const shiftedSites = shifted.filter((entry) => entry.file === compilerFile);
  const below = compilerSites.filter((entry) => entry.line > firstFunction);
  const shiftedLines = new Map(shiftedSites.map((entry) => [entry.id, entry.line]));
  if (below.length === 0 || below.some((entry) => shiftedLines.get(entry.id) !== entry.line + 5)) {
    fail("identity self-test: the unrelated edit did not shift the line numbers of the sites below it");
  }

  // 2. A new site without an entry.
  const added = compareInventory(committed, withCompilerLines(insertProbe(lines, ['\t\treturn RubyRawExpr("probe");'])));
  if (added.added.length !== 1 || added.removed.length !== 0 || added.added[0].function !== "inventoryIdentityProbe") {
    fail("identity self-test: a new raw site was not reported as exactly one site without an entry");
  }

  // 3. An entry whose site disappeared, and 4. a site moved to another function.
  // Use a site that is alone on its line and whose text is unique in its
  // function, so removing it cannot renumber the occurrence of a twin.
  const moved = below.find(
    (entry) =>
      !/\bfunction\s/.test(entry.snippet) &&
      compilerSites.filter((other) => other.line === entry.line).length === 1 &&
      compilerSites.filter((other) => other.function === entry.function && other.snippet === entry.snippet).length === 1,
  );
  if (!moved) {
    fail("identity self-test needs a line with exactly one uniquely worded raw/print site in " + compilerFile);
  }
  const withoutSite = [...lines.slice(0, moved.line - 1), ...lines.slice(moved.line)];
  const removed = compareInventory(committed, withCompilerLines(withoutSite));
  if (removed.added.length !== 0 || removed.removed.length !== 1 || removed.removed[0].id !== moved.id) {
    fail("identity self-test: a removed raw site was not reported as exactly one entry without a site");
  }
  const relocated = compareInventory(committed, withCompilerLines(insertProbe(withoutSite, [lines[moved.line - 1]])));
  if (
    relocated.added.length !== 1 ||
    relocated.added[0].function !== "inventoryIdentityProbe" ||
    relocated.removed.length !== 1 ||
    relocated.removed[0].id !== moved.id
  ) {
    fail("identity self-test: moving a raw site to another function was not reported");
  }
}
selfTestStableIdentity();

const regenerate = "run UPDATE_RUBY_AST_INVENTORY=1 npm run test:ruby-ast-inventory and review the classified diff";

if (update) {
  writeFileSync(inventoryPath, rendered);
  console.log("[ruby-ast-inventory] updated " + relative(root, inventoryPath) + " with " + entries.length + " sites");
  process.exit(0);
}

if (!existsSync(inventoryPath)) {
  fail("missing " + relative(root, inventoryPath) + "; " + regenerate);
}
const committedText = readFileSync(inventoryPath, "utf8");
if (committedText !== rendered) {
  // Explain the difference by site before failing, with current positions.
  let committed = null;
  try {
    committed = JSON.parse(committedText);
  } catch (error) {
    fail(relative(root, inventoryPath) + " is not valid JSON (" + error.message + "); " + regenerate);
  }
  if (committed.schemaVersion !== 2 || !Array.isArray(committed.entries)) {
    fail("inventory uses an old schema; " + regenerate);
  }
  const difference = compareInventory(committed.entries, entries);
  for (const entry of difference.added) {
    console.error("[ruby-ast-inventory] source site without an inventory entry: " + describeSite(entry));
  }
  for (const entry of difference.removed) {
    console.error("[ruby-ast-inventory] inventory entry without a source site: " + describeSite(entry));
  }
  if (difference.added.length === 0 && difference.removed.length === 0) {
    fail("inventory sites match, but categories, owners, evidence, classification, or ordering differ; " + regenerate);
  }
  fail(
    "inventory is stale: " +
      difference.added.length +
      " source site(s) without an entry, " +
      difference.removed.length +
      " entry(ies) without a source site (an edited site line counts as one of each); " +
      regenerate,
  );
}

const sourceStat = statSync(sourceRoot);
if (!sourceStat.isDirectory()) {
  fail("Ruby compiler source root is not a directory");
}

console.log("[ruby-ast-inventory] OK: " + entries.length + " classified raw/print-reembed sites");
