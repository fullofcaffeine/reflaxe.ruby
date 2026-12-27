#!/usr/bin/env node

const { existsSync, readFileSync, readdirSync } = require("node:fs");
const { join, relative, resolve } = require("node:path");
const { interpolationPaddingBytes } = require("./lib/haxe-interpolation-cost");

const root = resolve(__dirname, "..", "..");
const compilerPath = join(root, "src", "reflaxe", "ruby", "RubyCompiler.hx");
const exceptionLoweringPath = join(root, "src", "reflaxe", "ruby", "compiler", "RubyExceptionLowering.hx");
const int32LoweringPath = join(root, "src", "reflaxe", "ruby", "compiler", "RubyInt32Lowering.hx");
const loopLoweringPath = join(root, "src", "reflaxe", "ruby", "compiler", "RubyLoopLowering.hx");
const placeLoweringPath = join(root, "src", "reflaxe", "ruby", "compiler", "RubyPlaceLowering.hx");
const dynamicMethodsPath = join(root, "src", "reflaxe", "ruby", "compiler", "RubyDynamicMethods.hx");
const metadataLiteralsPath = join(root, "src", "reflaxe", "ruby", "compiler", "RubyMetadataLiterals.hx");
const symbolLiteralPath = join(root, "src", "reflaxe", "ruby", "ast", "RubySymbolLiteral.hx");
const referenceLoweringPath = join(root, "src", "reflaxe", "ruby", "compiler", "RubyReferenceLowering.hx");
const staticInitOrderPath = join(root, "src", "reflaxe", "ruby", "compiler", "RubyStaticInitOrder.hx");
const stringLoweringPath = join(root, "src", "reflaxe", "ruby", "compiler", "RubyStringLowering.hx");
const stringConcatSemanticsPath = join(root, "src", "reflaxe", "ruby", "compiler", "RubyStringConcatSemantics.hx");
const integerProofPath = join(root, "src", "reflaxe", "ruby", "compiler", "RubyIntegerProof.hx");
const reflectiveFieldSemanticsPath = join(root, "src", "reflaxe", "ruby", "compiler", "RubyReflectiveFieldSemantics.hx");
const specialCallsPath = join(root, "src", "reflaxe", "ruby", "compiler", "RubySpecialCalls.hx");
const railsCallArgumentPlanPath = join(root, "src", "reflaxe", "ruby", "rails", "RailsCallArgumentPlan.hx");
const railsActiveRecordResultLoweringPath = join(root, "src", "reflaxe", "ruby", "rails", "RailsActiveRecordResultLowering.hx");
const railsStaticReferenceLoweringPath = join(root, "src", "reflaxe", "ruby", "rails", "RailsStaticReferenceLowering.hx");
const railsRoot = join(root, "src", "reflaxe", "ruby", "rails");
const planPath = join(root, "docs", "ruby-compiler-rails-module-extraction.md");
const packagePath = join(root, "package.json");
const workflowPath = join(root, ".github", "workflows", "ci.yml");

// These ceilings move downward after extractions. Raising either one requires a
// reviewed explanation because RubyCompiler is an orchestration boundary, not a
// default home for new Rails or target-lowering responsibilities.
const MAX_ROOT_LINES = 7872;
const MAX_ROOT_FUNCTIONS = 473;

// Haxe 4.3.7 pays for each `'${expr}'` interpolation in proportion to the
// offset of the string in its file (see lib/haxe-interpolation-cost.js). This
// broad cap is the sum of those offsets over the compiler and std sources. It
// was 20.9 million bytes, about 0.9 s of every cold compile, before the
// 2026-12-09 rewrite. One million bytes is about 35 ms. Use `+` or a `$name`
// reference in a large file; do not raise the cap for a new message.
const MAX_INTERPOLATION_PADDING_BYTES = 1_000_000;

const requiredServices = [
  "RailsControllerStores.hx",
  "RailsActiveJobErrorLowering.hx",
  "RailsArtifactConstructors.hx",
  "RailsArtifactPaths.hx",
  "RailsActiveRecordResultLowering.hx",
  "RailsCableConnectionIdentifiers.hx",
  "RailsCallArgumentPlan.hx",
  "RailsColumnChecks.hx",
  "RailsColumnInfo.hx",
  "RailsColumnTypes.hx",
  "RailsControllerLifecycle.hx",
  "RailsFieldsFor.hx",
  "RailsJobLifecycle.hx",
  "RailsMailerLifecycle.hx",
  "RailsMailerPreviewArtifacts.hx",
  "RailsMigrationsCompiler.hx",
  "RailsMigrationSafety.hx",
  "RailsMigrationSyntax.hx",
  "RailsQueryCalls.hx",
  "RailsQueryColumns.hx",
  "RailsQueryExpressions.hx",
  "RailsQueryJoinCheck.hx",
  "RailsQueryOrder.hx",
  "RailsQueryRows.hx",
  "RailsRoutesCompiler.hx",
  "RailsRoutesEmitter.hx",
  "RailsRoutesExtractor.hx",
  "RailsStaticReferenceLowering.hx",
  "RailsTestAdapter.hx",
  "RailsTestArtifacts.hx",
  "RailsTestTimeLowering.hx",
  "RailsTestDeclarations.hx",
  "RailsTestHelpers.hx",
  "RailsTestRequestLowering.hx",
];

const forbiddenMovedFunctions = [
  "appendRailsCreateTableMigration",
  "compileArrayCall",
  "compileDynamicMethodSetter",
  "compileNativeArrayTransform",
  "compileRailsTestRequestParamsCall",
  "compileRailsPermitSpecField",
  "compileRailsPermitSpecNested",
  "compileRailsTestMethod",
  "compileReflectCall",
  "compileRubyStringify",
  "compileStringCall",
  "compileStringStaticCall",
  "dynamicMethodValueName",
  "fieldAccessRawName",
  "isActionControllerFlashStore",
  "isActionControllerKeyValueStore",
  "printActionControllerStoreTarget",
  "railsStoreKey",
  "fullTypeName",
  "hasMeta",
  "invalidRailsRouteDecl",
  "isIdentifierCallee",
  "isPrivateImplementationPackPart",
  "isRailsCableConnectionDeclMarker",
  "isRailsCableConnectionInternalField",
  "isRailsControllerLifecycleField",
  "isRailsControllerLifecycleMarker",
  "isRailsJobLifecycleField",
  "isRailsJobLifecycleMarker",
  "isRubyBangOrPredicateMethodName",
  "isRubyIdentPart",
  "isRubyIdentStart",
  "isRubyInjectionCallee",
  "isSimpleRubySymbol",
  "isStringFieldAccess",
  "isSupportedRailsControllerFilter",
  "metadataBoolLiteral",
  "metadataStringArray",
  "metadataStringLiteral",
  "metaStringParam",
  "metaStringValue",
  "normalizeRailsMailerPreviewPath",
  "normalizeRailsTestPath",
  "privateImplementationOwnerIsClass",
  "protectedControllerFiltersByAction",
  "railsBelongsToInfo",
  "railsCableConnectionIdentifierDecl",
  "railsCableConnectionIdentifierEntries",
  "railsCableConnectionIdentifierLines",
  "railsCableConnectionIdentifiersField",
  "railsControllerActionListOption",
  "railsControllerActionSymbolOption",
  "railsControllerFilterLines",
  "railsControllerFilterOption",
  "railsControllerFilterOptions",
  "railsControllerFilters",
  "railsControllerForgeryProtectionOptions",
  "railsControllerLifecycleBoolValue",
  "railsControllerLifecycleDecl",
  "railsControllerLifecycleEntries",
  "railsControllerLifecycleField",
  "railsControllerLifecycleLines",
  "railsControllerLifecycleMethodSymbol",
  "railsControllerLifecycleOptions",
  "railsControllerLifecycleStringArray",
  "railsControllerLifecycleStringArrayValue",
  "railsControllerLifecycleStringValue",
  "railsControllerValidateFilter",
  "railsJobExceptionConstant",
  "railsJobIntOption",
  "railsJobLifecycleDecl",
  "railsJobLifecycleEntries",
  "railsJobLifecycleField",
  "railsJobLifecycleIntValue",
  "railsJobLifecycleLines",
  "railsJobLifecycleOptions",
  "railsJobLifecycleStringValue",
  "railsJobMetadataLines",
  "railsJobOptionsSuffix",
  "railsJobStringOption",
  "railsLifecycleCoversAction",
  "railsMailerPreviewOutputPath",
  "railsMigrationBody",
  "railsMigrationConfig",
  "railsMigrationForeignKeys",
  "railsMigrationOperationInfo",
  "railsMigrationOperations",
  "railsMigrationValidationContext",
  "railsRouteBool",
  "railsRouteChildren",
  "railsRouteDecl",
  "railsRouteDecls",
  "railsRouteLine",
  "railsRoutesField",
  "railsRouteString",
  "railsRouteStringAllowEmpty",
  "railsRouteStringArray",
  "railsRouteTarget",
  "railsSpecOutputPath",
  "railsTestAdapter",
  "railsTestArtifactLines",
  "railsTestBodyParam",
  "railsTestDeclFromExpr",
  "railsTestDeclsFromDefine",
  "railsTestDescription",
  "railsTestDescriptionParam",
  "railsTestIncludes",
  "railsTestOutputPath",
  "railsTestRSpecType",
  "railsTestSuperclass",
  "registerRailsMigration",
  "rubyStringToolsHex",
  "rubyStringToolsHtmlEscape",
  "rubyStringToolsReplace",
  "rubySymbolLiteral",
  "staticCallInfo",
  "typedBoolLiteral",
  "typedIntLiteral",
  "typedMigrationLiteralCode",
  "typedStringDefaultLiteral",
  "typedStringLiteral",
  "unwrapTypedExpr",
  "validateRailsMailerPreviewMethod",
  "validateRailsMailerPreviewPath",
  "validateRailsMigrationRegistry",
  "validateRailsSpecPath",
  "validateRailsTestDescription",
  "validateRailsTestMethod",
  "validateRailsTestPath",
  "wrapInPrivateImplementationOwner",
];

function fail(message) {
  console.error(`[ruby-compiler-decomposition] ERROR: ${message}`);
  process.exit(1);
}

function read(relativePath) {
  return readFileSync(join(root, relativePath), "utf8");
}

function haxeFiles(directory) {
  const files = [];
  for (const entry of readdirSync(directory, { withFileTypes: true })) {
    const path = join(directory, entry.name);
    if (entry.isDirectory()) files.push(...haxeFiles(path));
    else if (entry.isFile() && entry.name.endsWith(".hx")) files.push(path);
  }
  return files;
}

const compiler = readFileSync(compilerPath, "utf8");
if (!existsSync(exceptionLoweringPath)) {
  fail("required exception compiler service is missing: " + relative(root, exceptionLoweringPath));
}
if (!existsSync(int32LoweringPath)) {
  fail("required Int32 compiler service is missing: " + relative(root, int32LoweringPath));
}
if (!existsSync(loopLoweringPath)) {
  fail("required loop compiler service is missing: " + relative(root, loopLoweringPath));
}
if (!existsSync(placeLoweringPath)) {
  fail("required place compiler service is missing: " + relative(root, placeLoweringPath));
}
if (!existsSync(referenceLoweringPath)) {
  fail("required reference compiler service is missing: " + relative(root, referenceLoweringPath));
}
if (!existsSync(reflectiveFieldSemanticsPath)) {
  fail("required reflective-field compiler service is missing: " + relative(root, reflectiveFieldSemanticsPath));
}
if (!existsSync(railsCallArgumentPlanPath)) {
  fail("required Rails call-argument plan is missing: " + relative(root, railsCallArgumentPlanPath));
}
if (!existsSync(railsActiveRecordResultLoweringPath)) {
  fail("required Rails ActiveRecord result-lowering service is missing: " + relative(root, railsActiveRecordResultLoweringPath));
}
if (!existsSync(railsStaticReferenceLoweringPath)) {
  fail("required Rails static-reference service is missing: " + relative(root, railsStaticReferenceLoweringPath));
}
const exceptionLowering = readFileSync(exceptionLoweringPath, "utf8");
const int32Lowering = readFileSync(int32LoweringPath, "utf8");
const loopLowering = readFileSync(loopLoweringPath, "utf8");
const placeLowering = readFileSync(placeLoweringPath, "utf8");
const referenceLowering = readFileSync(referenceLoweringPath, "utf8");
if (!existsSync(stringLoweringPath)) {
  fail("required String compiler service is missing: " + relative(root, stringLoweringPath));
}
if (!existsSync(stringConcatSemanticsPath)) {
  fail("required String concatenation service is missing: " + relative(root, stringConcatSemanticsPath));
}
const stringConcatSemantics = readFileSync(stringConcatSemanticsPath, "utf8");
if (stringConcatSemantics.includes("reflaxe.ruby.RubyCompiler")) {
  fail("RubyStringConcatSemantics depends back on RubyCompiler; compiler services must remain one-way dependencies");
}
for (const expected of [
  "class RubyStringConcatSemantics",
  "public static function isConcat(lhs:TypedExpr, rhs:TypedExpr):Bool",
  "public static function operand(expr:TypedExpr, compile:TypedExpr->RubyExpr, stringify:TypedExpr->RubyExpr, nullText:String = \"null\"):RubyExpr",
  "public static function declare(statements:Array<TypedExpr>, index:Int):Void",
  'RubyBinary("||", compile(expr), RubyString(nullText))',
  // A String that holds a value is its own text: no HXRuby.stringify call.
  "case _ if (isPresent(value)): compile(value);",
]) {
  if (!stringConcatSemantics.includes(expected)) fail(`RubyStringConcatSemantics is missing owned concatenation contract: ${expected}`);
}
if (/\b(?:Dynamic|Any|Reflect|cast)\b/.test(stringConcatSemantics) || /RubyRaw(?:Expr|Statement)|RubyASTPrinter/.test(stringConcatSemantics)) {
  fail("RubyStringConcatSemantics introduced an unsafe broad type or raw/print boundary");
}
// The Int text proof decides on typed Haxe trees only: it builds no Ruby and
// must stay independent of the compiler that consumes it.
if (!existsSync(integerProofPath)) {
  fail("required Int text proof service is missing: " + relative(root, integerProofPath));
}
const integerProof = readFileSync(integerProofPath, "utf8");
if (integerProof.includes("reflaxe.ruby.RubyCompiler") || /RubyRaw(?:Expr|Statement)|RubyASTPrinter|reflaxe\.ruby\.ast\./.test(integerProof)) {
  fail("RubyIntegerProof depends back on RubyCompiler or builds Ruby; it must only prove typed Haxe expressions");
}
for (const expected of [
  "class RubyIntegerProof",
  "public static function reset(trustExterns:Bool):Void",
  "public static function holdsInteger(expr:TypedExpr):Bool",
  "public static function declare(statements:Array<TypedExpr>, index:Int):Void",
  "trustExternReturns && owner.isExtern && declaresInt(field.type)",
]) {
  if (!integerProof.includes(expected)) fail(`RubyIntegerProof is missing owned Int text proof contract: ${expected}`);
}
for (const expected of [
  "RubyIntegerProof.reset(!portable);",
  "RubyIntegerProof.declare(statements, index);",
  'case _ if (RubyIntegerProof.holdsInteger(value)): RubyMember(compile(value), "to_s");',
]) {
  if (!stringConcatSemantics.includes(expected)) fail(`RubyStringConcatSemantics is missing its Int text proof delegation: ${expected}`);
}
// A view that loses the grouping of a condition can show guarded content to the
// wrong user (haxe_ruby-5ef1.58). `RailsTemplateCode` owns the parentheses, and
// `templateCode` must return it for every expression form. `printTemplateExpr`
// gives plain text, which only fits a place that is delimited on both sides.
if (!compiler.includes("static function templateCode(expr:TypedExpr, scope:RailsTemplateScope):RailsTemplateCode {")) {
  fail("RubyCompiler.templateCode must return RailsTemplateCode, so that each template expression states how tightly it binds");
}
const callArguments = String.raw`\((?:[^()]|\((?:[^()]|\([^()]*\))*\))*\)`;
const looseTemplateText = [
  new RegExp(String.raw`printTemplateExpr${callArguments}\s*\+\s*"(?! %>|[,)\]}])`),
  /(?<!<%=) ?[-!~+*/%&|<>.]\s?"\s*\+\s*printTemplateExpr\(/,
  new RegExp(String.raw`printInlineExpr${callArguments}\s*\+\s*"(?:\.(?!\.)|\[)`),
];
for (const pattern of looseTemplateText) {
  const match = pattern.exec(compiler.replaceAll('"*" + printTemplateExpr(', '"" + printTemplateExpr('));
  if (match) {
    fail(`printed Ruby is joined to an operator or a receiver suffix without grouping: ${match[0].slice(0, 160)}. Use RailsTemplateCode (binary, unary, followedBy) for a template and printReceiver for ordinary code`);
  }
}
// Ordinary code and a view take the value of `/`, `%`, a shift, and an Int32
// result from one service, so they cannot differ (haxe_ruby-5ef1.59).
const arithmeticLowering = readFileSync(join(root, "src", "reflaxe", "ruby", "compiler", "RubyArithmeticLowering.hx"), "utf8");
if (/reflaxe\.ruby\.(?:RubyCompiler|rails)\b/.test(arithmeticLowering) || /RubyRaw(?:Expr|Statement)|RubyASTPrinter/.test(arithmeticLowering)) {
  fail("RubyArithmeticLowering depends on RubyCompiler or a Rails service, or uses a raw/print boundary");
}
for (const expected of [
  "RubyRuntimeHelper.MathDivide",
  "RubyNumericLowering.remainder(host.compile(lhs), host.compile(rhs))",
  "RubyInt32Lowering.shiftLeft(host.compile(lhs), host.compile(rhs))",
  "RubyInt32Lowering.shiftRight(host.compile(lhs), host.compile(rhs))",
  "RubyInt32Lowering.shiftRightUnsigned(host.compile(lhs), host.compile(rhs))",
]) {
  if (!arithmeticLowering.includes(expected)) fail(`RubyArithmeticLowering is missing its operator: ${expected}`);
}
if (!readFileSync(join(root, "src", "reflaxe", "ruby", "rails", "RailsTemplateArithmetic.hx"), "utf8").includes("RubyArithmeticLowering.binary(op, lhs, rhs, expr.t,")) {
  fail("RailsTemplateArithmetic must take the value of an operator from RubyArithmeticLowering");
}
const stringLowering = readFileSync(stringLoweringPath, "utf8");
if (stringLowering.includes("reflaxe.ruby.RubyCompiler")) {
  fail("RubyStringLowering depends back on RubyCompiler; compiler services must remain one-way dependencies");
}
for (const expected of ["class RubyStringLowering", "public static function htmlEscape(", 'allocate("escaped_html")']) {
  if (!stringLowering.includes(expected)) fail(`RubyStringLowering is missing owned String contract: ${expected}`);
}
if (/\b(?:Dynamic|Any|Reflect|cast)\b/.test(stringLowering) || /RubyRaw(?:Expr|Statement)|RubyASTPrinter/.test(stringLowering)) {
  fail("RubyStringLowering introduced an unsafe broad type or raw/print boundary");
}
// The special-call table owns which matcher may lower a call. It keeps the
// matcher order of the old chain, receives every RubyCompiler entry point and
// RailsHx matcher as a function value, and owns the core Std/Reflect/Sys/
// StringTools, String, and Array call lowerings.
if (!existsSync(specialCallsPath)) {
  fail("required special-call compiler service is missing: " + relative(root, specialCallsPath));
}
const specialCalls = readFileSync(specialCallsPath, "utf8");
if (specialCalls.includes("reflaxe.ruby.RubyCompiler") || /^\s*import\s+reflaxe\.ruby\.rails\./m.test(specialCalls)) {
  fail("RubySpecialCalls depends on RubyCompiler or a Rails service; it must receive them as function values");
}
for (const expected of [
  "class RubySpecialCalls",
  "enum RubySpecialCallKey",
  "typedef RubySpecialCallHost",
  "typedef RubySpecialCallMatchers",
  "public function lower(callee:TypedExpr, params:Array<TypedExpr>):Null<RubyExpr>",
  "candidates.sort((left, right) -> left - right);",
  "RubyStringLowering.htmlEscape(host.compileParam(params, 0),",
  "function compileStdStaticCall(info:RubyStaticCallInfo, params:Array<TypedExpr>):Null<RubyExpr>",
  "function compileArrayCall(callee:TypedExpr, params:Array<TypedExpr>):Null<RubyExpr>",
  "function compileStringCall(callee:TypedExpr, params:Array<TypedExpr>):Null<RubyExpr>",
]) {
  if (!specialCalls.includes(expected)) fail(`RubySpecialCalls is missing owned special-call contract: ${expected}`);
}
if (/\b(?:Dynamic|Any|cast)\b/.test(specialCalls) || /\bReflect\s*\./.test(specialCalls) || /\bstatic var\b/.test(specialCalls)) {
  fail("RubySpecialCalls introduced an unsafe broad type or static mutable state");
}
const reflectiveFieldSemantics = readFileSync(reflectiveFieldSemanticsPath, "utf8");
const railsCallArgumentPlan = readFileSync(railsCallArgumentPlanPath, "utf8");
const railsActiveRecordResultLowering = readFileSync(railsActiveRecordResultLoweringPath, "utf8");
const railsStaticReferenceLowering = readFileSync(railsStaticReferenceLoweringPath, "utf8");
const compilerLines = compiler.split(/\r?\n/).length - (compiler.endsWith("\n") ? 1 : 0);
const functionNames = [...compiler.matchAll(/^\s*(?:(?:public|private|static|inline|override)\s+)*function\s+([A-Za-z0-9_]+)/gm)].map((match) => match[1]);
const functionSet = new Set(functionNames);

if (compilerLines > MAX_ROOT_LINES) {
  fail(`RubyCompiler grew to ${compilerLines} lines; orchestration ceiling is ${MAX_ROOT_LINES}`);
}
if (functionNames.length > MAX_ROOT_FUNCTIONS) {
  fail(`RubyCompiler grew to ${functionNames.length} functions; orchestration ceiling is ${MAX_ROOT_FUNCTIONS}`);
}
for (const name of forbiddenMovedFunctions) {
  if (functionSet.has(name)) fail(`moved helper ${name} was reintroduced in RubyCompiler`);
}

for (const service of requiredServices) {
  const path = join(railsRoot, service);
  if (!existsSync(path)) fail(`required Rails compiler service is missing: ${relative(root, path)}`);
}

for (const path of haxeFiles(railsRoot)) {
  const source = readFileSync(path, "utf8");
  if (/^\s*import\s+reflaxe\.ruby\.RubyCompiler\b/m.test(source) || source.includes("reflaxe.ruby.RubyCompiler")) {
    fail(`${relative(root, path)} depends back on RubyCompiler; Rails services must remain one-way dependencies`);
  }
}
if (/^\s*import\s+reflaxe\.ruby\.RubyCompiler\b/m.test(exceptionLowering) || exceptionLowering.includes("reflaxe.ruby.RubyCompiler")) {
  fail("RubyExceptionLowering depends back on RubyCompiler; compiler services must remain one-way dependencies");
}
if (/^\s*import\s+reflaxe\.ruby\.RubyCompiler\b/m.test(int32Lowering) || int32Lowering.includes("reflaxe.ruby.RubyCompiler")) {
  fail("RubyInt32Lowering depends back on RubyCompiler; compiler services must remain one-way dependencies");
}
if (/^\s*import\s+reflaxe\.ruby\.RubyCompiler\b/m.test(loopLowering) || loopLowering.includes("reflaxe.ruby.RubyCompiler")) {
  fail("RubyLoopLowering depends back on RubyCompiler; compiler services must remain one-way dependencies");
}
if (/^\s*import\s+reflaxe\.ruby\.RubyCompiler\b/m.test(placeLowering) || placeLowering.includes("reflaxe.ruby.RubyCompiler")) {
  fail("RubyPlaceLowering depends back on RubyCompiler; compiler services must remain one-way dependencies");
}
const dynamicMethods = readFileSync(dynamicMethodsPath, "utf8");
if (dynamicMethods.includes("reflaxe.ruby.RubyCompiler") || /RubyRaw(?:Expr|Statement)|RubyASTPrinter/.test(dynamicMethods)) {
  fail("RubyDynamicMethods depends back on RubyCompiler or uses a raw/print boundary");
}
if (/^\s*import\s+reflaxe\.ruby\.RubyCompiler\b/m.test(referenceLowering) || referenceLowering.includes("reflaxe.ruby.RubyCompiler")) {
  fail("RubyReferenceLowering depends back on RubyCompiler; compiler services must remain one-way dependencies");
}
if (!existsSync(staticInitOrderPath)) {
  fail("required static-init-order compiler service is missing: " + relative(root, staticInitOrderPath));
} else if (readFileSync(staticInitOrderPath, "utf8").includes("reflaxe.ruby.RubyCompiler")) {
  fail("RubyStaticInitOrder depends back on RubyCompiler; compiler services must remain one-way dependencies");
}
if (/^\s*import\s+reflaxe\.ruby\.RubyCompiler\b/m.test(reflectiveFieldSemantics) || reflectiveFieldSemantics.includes("reflaxe.ruby.RubyCompiler")) {
  fail("RubyReflectiveFieldSemantics depends back on RubyCompiler; compiler services must remain one-way dependencies");
}

for (const expected of [
  "import reflaxe.ruby.compiler.RubyExceptionLowering;",
  "RubyExceptionLowering.compileTry(tryExpr, catches, compileFunctionBody",
  "RubyExceptionLowering.compileThrow(thrown, compileExpr)",
  "applyExceptionLowering(result:RubyExceptionLoweringResult)",
  "import reflaxe.ruby.compiler.RubyInt32Lowering;",
  "import reflaxe.ruby.compiler.RubyArithmeticLowering;",
  "RubyArithmeticLowering.binary(op, lhs, rhs, resultType,",
  "RailsTemplateArithmetic.binary(op, unwrapped, lhs, rhs, operand -> templateCode(operand, scope), arithmeticHost);",
  "RubyInt32Lowering.clamp(value)",
  "import reflaxe.ruby.compiler.RubyLoopLowering;",
  "return RubyLoopLowering.compileFor(iteratorName, variableName, compileExpr(iterable), compileFunctionBody(body),",
  "RubyBlockSemantics.loopPassCaptures(body, null, localName), allocateSyntheticLocalName);",
  "RubyBlockSemantics.loopPassCaptures(body, v, localName));",
  "return RubyExprStatement(RubyBreak);",
  "return RubyExprStatement(RubyNext);",
  "import reflaxe.ruby.compiler.RubyPlaceLowering;",
  "RubyPlaceLowering.assign(compilePlace(lhs), compileExpr(RubyReflectiveFieldSemantics.compoundValue(lhs, rhs)), hxrubyCall)",
  "RubyPlaceLowering.assignedValue(compilePlace(lhs), compileBinaryOp(op, RubyReflectiveFieldSemantics.compoundRead(lhs), rhs, lhs.t), hxrubyCall)",
  "RubyPlaceLowering.stepStatement(compilePlace(inner),",
  "RubyPlaceLowering.stepValue(place, delta,",
  "RubyValueTailLowering.block(exprs, valueTail, compileStatementList)",
  "import reflaxe.ruby.compiler.RubyReferenceLowering;",
  "import reflaxe.ruby.compiler.RubyDynamicMethods;",
  "import reflaxe.ruby.compiler.RubyDynamicMethods.dynamicMethodValueName;",
  "RubyReferenceLowering.knownStaticValue(fullTypeName(classType.pack, classType.name), field.name)",
  // An instance variable read or write: RubyPrivateFields builds the place
  // (`receiver.name`, RubyReferenceLowering.member) and RailsActionVisibility
  // turns it into `__send__` for a private accessor of a Rails artifact on
  // another receiver (haxe_ruby-fj0j.43).
  "RubyPrivateFields.place(access, compileExpr(target), fieldAccessName(access), false)",
  "RailsActionVisibility.reachVariable(access, RubyPrivateFields.place(access, compileExpr(target), fieldAccessName(access), true), true)",
  "RubyReferenceLowering.resolvedOwner(moduleTypeName(moduleType))",
  "import reflaxe.ruby.compiler.RubyReflectiveFieldSemantics;",
  "import reflaxe.ruby.compiler.RubyStringConcatSemantics;",
  "RubyStringConcatSemantics.operand(lhs, compileExpr, compileRubyStringifyParam, nullText)",
  "RubyStringConcatSemantics.declare(exprs, index);",
  "RubyStringConcatSemantics.reset(buildContext.isPortable());",
  "import reflaxe.ruby.compiler.RubySpecialCalls;",
  "static final specialCalls = new RubySpecialCalls({",
  "return specialCalls.lower(callee, params);",
  "RubyReflectiveFieldSemantics.isReflective(target, access, isArrayReceiverFieldAccess(target, access))",
  "RubyReflectiveFieldSemantics.holdsFunctionValue(access) ? compileFunctionValueCall(callee,",
  "import reflaxe.ruby.compiler.RubyStaticInitOrder;",
  "RubyStaticInitOrder.placement(classType, !buildContext.railsMode)",
  "RubyStaticInitOrder.finishPreludes(emittedRubyPaths, requirePreludeStatements, rubyRequireRelativePathFrom)",
  "RubyStaticInitOrder.entryFiles(lines, emittedRubyPaths, !buildContext.railsMode, didEmitMain, quoteRubyStringForCode)",
  "RubyStaticInitOrder.mainScriptStatements(isMain, !buildContext.railsMode, true)",
  "import reflaxe.ruby.rails.RailsStaticReferenceLowering;",
  "RailsStaticReferenceLowering.token(fullTypeName(classType.pack, classType.name),",
  "import reflaxe.ruby.rails.RailsActiveRecordResultLowering;",
  "RailsActiveRecordResultLowering.runtimeInitializer(",
  "import reflaxe.ruby.rails.RailsQueryCalls;",
  "RailsQueryCalls.projection(",
  "RailsQueryCalls.group(",
  "import reflaxe.ruby.rails.RailsQueryExpressions;",
  "RailsQueryExpressions.predicate(",
  "RailsQueryExpressions.comparison(",
  "import reflaxe.ruby.rails.RailsQueryJoinCheck;",
  "RailsQueryJoinCheck.call(expr)",
  "import reflaxe.ruby.rails.RailsQueryOrder;",
  "RailsQueryOrder.arguments(",
  "import reflaxe.ruby.rails.RailsCallArgumentPlan;",
  "RailsCallArgumentPlan.classifyStatus(expr)",
  "RailsCallArgumentPlan.classifyLocals(expr)",
  "import reflaxe.ruby.rails.RailsMailerPreviewArtifacts;",
  "import reflaxe.ruby.rails.RailsMigrationsCompiler;",
  "import reflaxe.ruby.ast.RubySymbolLiteral.rubySymbolLiteral;",
  "import reflaxe.ruby.compiler.RubyMetadataLiterals.fullTypeName;",
  "import reflaxe.ruby.compiler.RubyMetadataLiterals.hasMeta;",
  "import reflaxe.ruby.compiler.RubyMetadataLiterals.metaStringParam;",
  "import reflaxe.ruby.compiler.RubyMetadataLiterals.metaStringValue;",
  "import reflaxe.ruby.compiler.RubyMetadataLiterals.metadataStringLiteral;",
  "import reflaxe.ruby.compiler.RubyMetadataLiterals.staticCallInfo;",
  "import reflaxe.ruby.compiler.RubyMetadataLiterals.typedStringLiteral;",
  "import reflaxe.ruby.compiler.RubyMetadataLiterals.unwrapTypedExpr;",
  "import reflaxe.ruby.rails.RailsCableConnectionIdentifiers;",
  "import reflaxe.ruby.rails.RailsControllerLifecycle;",
  "import reflaxe.ruby.rails.RailsJobLifecycle;",
  "import reflaxe.ruby.rails.RailsRoutesCompiler;",
  "import reflaxe.ruby.rails.RailsTestArtifacts;",
  "railsMailerPreviewArtifacts.prepare(classType, buildContext.railsMode)",
  "RailsMailerPreviewArtifacts.render(plan, body)",
  "columnInfo: field -> RailsColumnTypes.info(field, expr -> metadataValueCode(expr))",
  "railsMigrations.reset();",
  "railsMigrations.prepare(classType, varFields, buildContext.railsMode, fullTypeName(classType.pack, classType.name))",
  "new RailsCableConnectionIdentifiers({",
  "isIdentifierType: isActionCableConnectionIdentifierType,",
  "identifierName: actionCableConnectionIdentifierName",
  "railsCableConnectionIdentifiers.lines(classType, varFields)",
  "railsCableConnectionIdentifiers.isInternalField(field)",
  "new RailsControllerLifecycle({metadataValueCode: expr -> metadataValueCode(expr)})",
  "RailsControllerLifecycle.declaration(varFields)",
  "validateRequiredControllerFilters(lifecycle, funcFields)",
  "lifecycle.protectedFiltersByAction(funcFields)",
  "railsControllerLifecycle.lines(classType, lifecycle)",
  "railsControllerLifecycle.metadataLines(funcFields)",
  "RailsControllerLifecycle.isLifecycleField(field)",
  "RailsJobLifecycle.lifecycleLines(varFields)",
  "RailsJobLifecycle.metadataLines(classType)",
  "RailsJobLifecycle.isLifecycleField(field)",
  "new RailsRoutesCompiler()",
  "railsRoutes.reset();",
  "railsRoutes.prepare(classType, varFields, buildContext.railsMode, fullTypeName(classType.pack, classType.name))",
  "railsTestArtifacts.prepare(classType, buildContext.railsMode)",
  "RailsTestArtifacts.render(plan, body, RailsTestArtifacts.includes(funcFields.concat(helpers), plan.adapter))",
  "RailsArtifactConstructors.check(RailsConstructedArtifact.Controller, funcFields)",
  "RailsArtifactConstructors.check(RailsConstructedArtifact.Mailer, funcFields)",
  "RailsArtifactConstructors.check(RailsConstructedArtifact.Job, funcFields)",
  "RailsArtifactConstructors.check(RailsConstructedArtifact.Channel, funcFields)",
  "RailsArtifactConstructors.check(RailsConstructedArtifact.CableConnection, funcFields)",
]) {
  if (!compiler.includes(expected)) fail(`RubyCompiler is missing typed service delegation: ${expected}`);
}
for (const expected of [
  "class RubyExceptionLowering",
  "RubyBeginRescue",
  "RubyRuntimeHelper.ExceptionCaught",
  "RubyRuntimeHelper.ExceptionWrap",
  "RubyRuntimeHelper.IsOfType",
  "coreRuntimeUseCount",
]) {
  if (!exceptionLowering.includes(expected)) fail(`RubyExceptionLowering is missing owned exception contract: ${expected}`);
}
if (/\b(?:Dynamic|Any|Reflect|cast)\b/.test(exceptionLowering)) {
  fail("RubyExceptionLowering introduced an unsafe broad type or reflection escape");
}
for (const expected of [
  "class RubyInt32Lowering",
  "RubyBinary(\"%\"",
  "RubyBinary(\"<<\"",
  "RubyBinary(\">>\"",
  "RubyCall(value, \"to_i\", [])",
]) {
  if (!int32Lowering.includes(expected)) fail(`RubyInt32Lowering is missing owned fixed-width contract: ${expected}`);
}
if (/\b(?:Dynamic|Any|Reflect|cast)\b/.test(int32Lowering) || /RubyRaw(?:Expr|Statement)|RubyASTPrinter/.test(int32Lowering)) {
  fail("RubyInt32Lowering introduced an unsafe broad type or raw/print boundary");
}
for (const expected of [
  "class RubyLoopLowering",
  "RubyStatementSequence",
  "RubyWhileStmt",
  "RubyCall(iterator, \"has_next\"",
  "RubyCall(iterator, \"next_\"",
  "RubyBreakUnless(cond)",
  "RubyCallableCall(RubyInt(\"0\"), \"step\"",
]) {
  if (!loopLowering.includes(expected)) fail(`RubyLoopLowering is missing owned loop contract: ${expected}`);
}
if (/\b(?:Dynamic|Any|Reflect|cast)\b/.test(loopLowering) || /RubyRaw(?:Expr|Statement)|RubyASTPrinter/.test(loopLowering)) {
  fail("RubyLoopLowering introduced an unsafe broad type or raw/print boundary");
}
for (const expected of [
  "class RubyPlaceLowering",
  "enum RubyPlace",
  "NativePlace(target:RubyExpr);",
  "ReflectivePlace(receiver:RubyExpr, field:String, reader:RubyRuntimeHelper);",
  "RubyRuntimeHelper.ReflectField",
  "RubyRuntimeHelper.SetField",
  "static function isRepeatable(expr:RubyExpr):Bool",
  'allocate("step_previous")',
]) {
  if (!placeLowering.includes(expected)) fail(`RubyPlaceLowering is missing owned storage-place contract: ${expected}`);
}
if (/\b(?:Dynamic|Any|Reflect|cast)\b/.test(placeLowering) || /RubyRaw(?:Expr|Statement)|RubyASTPrinter/.test(placeLowering)) {
  fail("RubyPlaceLowering introduced an unsafe broad type or raw/print boundary");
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
  if (!referenceLowering.includes(expected)) fail(`RubyReferenceLowering is missing owned structural reference contract: ${expected}`);
}
if (/\b(?:Dynamic|Any|cast)\b/.test(referenceLowering) || /\bReflect\s*\./.test(referenceLowering)
  || /RubyRaw(?:Expr|Statement)|RubyASTPrinter/.test(referenceLowering)) {
  fail("RubyReferenceLowering introduced an unsafe broad type or raw/print boundary");
}
for (const expected of [
  "class RubyReflectiveFieldSemantics",
  "case FDynamic(_): true;",
  "RubyDynamicValueSemantics.isDynamicType(expression.t)",
  "public static function holdsFunctionValue(access:FieldAccess):Bool",
]) {
  if (!reflectiveFieldSemantics.includes(expected)) {
    fail(`RubyReflectiveFieldSemantics is missing owned Dynamic-field contract: ${expected}`);
  }
}
for (const expected of [
  "class RailsStaticReferenceLowering",
  "RubyIndex(RubyConstantPath(\"Mime\"), RubySymbol(\"html\"))",
  "RubyConstantPath(\"Mime::ALL\")",
  "RubySymbol(\"native_app\")",
]) {
  if (!railsStaticReferenceLowering.includes(expected)) fail(`RailsStaticReferenceLowering is missing owned structural token contract: ${expected}`);
}
if (/\b(?:Dynamic|Any|Reflect|cast)\b/.test(railsStaticReferenceLowering)
  || /RubyRaw(?:Expr|Statement)|RubyASTPrinter/.test(railsStaticReferenceLowering)) {
  fail("RailsStaticReferenceLowering introduced an unsafe broad type or raw/print boundary");
}
for (const expected of [
  "class RailsActiveRecordResultLowering",
  "enum RailsActiveRecordGroupCountKeyKind",
  "RubyCallableCall(rows, \"map\"",
  "RubyConditional(RubyCall(row, \"is_a?\"",
  "RubyCallableCall(counts, \"each_with_object\"",
  "RubyConstantPath(mapPlan.mapClass)",
  "RubyIndex(entry, RubyInt(\"0\"))",
]) {
  if (!railsActiveRecordResultLowering.includes(expected)) {
    fail(`RailsActiveRecordResultLowering is missing owned structural result contract: ${expected}`);
  }
}
if (/\b(?:Dynamic|Any|Reflect|cast)\b/.test(railsActiveRecordResultLowering)
  || /RubyRaw(?:Expr|Statement)|RubyASTPrinter/.test(railsActiveRecordResultLowering)) {
  fail("RailsActiveRecordResultLowering introduced an unsafe broad type or raw/print boundary");
}
for (const expected of [
  "enum RailsStatusArgumentPlan",
  "enum RailsLocalsArgumentPlan",
  "class RailsCallArgumentPlan",
  "public static function classifyStatus(expr:TypedExpr)",
  "public static function classifyLocals(expr:TypedExpr)",
  "RailsStatusSymbol",
  "RailsLocalsProjection",
  '"rails.action_controller._Status.Status_Impl_"',
]) {
  if (!railsCallArgumentPlan.includes(expected)) fail(`RailsCallArgumentPlan is missing owned Rails value contract: ${expected}`);
}
if (/\b(?:Dynamic|Any|Reflect|cast)\b/.test(railsCallArgumentPlan) || /RubyRaw(?:Expr|Statement)|RubyASTPrinter/.test(railsCallArgumentPlan)) {
  fail("RailsCallArgumentPlan introduced an unsafe broad type or raw/print boundary");
}

const railsMigrationSafety = readFileSync(join(railsRoot, "RailsMigrationSafety.hx"), "utf8");
for (const expected of [
  "class RailsMigrationSafety",
  "public static function requiresExplicitReversible",
  "public static function requireExplicit",
  "public static function removalIfExists",
  "public static function irreversibleReason",
  "public static function rejectMixedChangeTable",
]) {
  if (!railsMigrationSafety.includes(expected)) fail(`RailsMigrationSafety is missing owned rollback contract: ${expected}`);
}
if (/\b(?:Dynamic|Any|Reflect|cast)\b/.test(railsMigrationSafety) || /RubyRaw(?:Expr|Statement)|RubyASTPrinter/.test(railsMigrationSafety)) {
  fail("RailsMigrationSafety introduced an unsafe broad type or raw/print boundary");
}

const railsMigrationSyntax = readFileSync(join(railsRoot, "RailsMigrationSyntax.hx"), "utf8");
for (const expected of ["class RailsMigrationSyntax", "exactIndexRemoval", "exactForeignKeyRemoval", "reversible"]) {
  if (!railsMigrationSyntax.includes(expected)) fail(`RailsMigrationSyntax is missing owned rendering contract: ${expected}`);
}
if (/\b(?:Dynamic|Any|Reflect|cast)\b/.test(railsMigrationSyntax) || /RubyRaw(?:Expr|Statement)|RubyASTPrinter/.test(railsMigrationSyntax)) {
  fail("RailsMigrationSyntax introduced an unsafe broad type or raw/print boundary");
}

// The migration compiler owns every `@:railsMigration` decision. It receives
// model table names and column options through RailsMigrationModelMetadata and
// returns Ruby text; the root keeps only the delegation and the file write.
const railsMigrationCompiler = readFileSync(join(railsRoot, "RailsMigrationsCompiler.hx"), "utf8");
for (const expected of [
  "class RailsMigrationsCompiler",
  "typedef RailsMigrationModelMetadata",
  "typedef RailsMigrationArtifactPlan",
  "public function reset():Void",
  "public function prepare(classType:ClassType, varFields:Array<ClassVarData>, railsMode:Bool, source:String):Null<RailsMigrationArtifactPlan>",
  "RailsMigrationSafety.requiresExplicitReversible(field.name, args.length)",
  "RailsMigrationSafety.rejectMixedChangeTable(validationOperationCount, bodyLines.length, optionsExpr)",
  "RailsMigrationSyntax.reversible(up, down)",
]) {
  if (!railsMigrationCompiler.includes(expected)) fail(`RailsMigrationsCompiler is missing owned migration contract: ${expected}`);
}
if (/\b(?:Dynamic|Any|Reflect|cast)\b/.test(railsMigrationCompiler) || /RubyRaw(?:Expr|Statement)|RubyASTPrinter/.test(railsMigrationCompiler)) {
  fail("RailsMigrationsCompiler introduced an unsafe broad type or raw/print boundary");
}
if (/\bcompileExpr\b|\bcompileStatement\b|\bstatic var\b/.test(railsMigrationCompiler)) {
  fail("RailsMigrationsCompiler must not lower general expressions or hold static mutable state");
}

// The routes compiler owns the `@:railsRoutes` marker walk. Every marker
// argument is a literal, so it lowers no expression; it returns the route file
// and manifest text, and the root keeps only the delegation and the writes.
const railsRoutesCompiler = readFileSync(join(railsRoot, "RailsRoutesCompiler.hx"), "utf8");
for (const expected of [
  "class RailsRoutesCompiler",
  "typedef RailsRoutesArtifactPlan",
  "public function reset():Void",
  "public function prepare(classType:ClassType, varFields:Array<ClassVarData>, railsMode:Bool, source:String):Null<RailsRoutesArtifactPlan>",
  "RailsRoutesExtractor.validateTopLevel(decls)",
  "RailsRoutesExtractor.validateAliases(decls)",
  "RailsRoutesEmitter.renderBody(decls)",
  "RailsRouteManifest.render(source, outputPath, source, decls)",
]) {
  if (!railsRoutesCompiler.includes(expected)) fail(`RailsRoutesCompiler is missing owned routes contract: ${expected}`);
}
if (/\b(?:Dynamic|Any|Reflect|cast)\b/.test(railsRoutesCompiler) || /RubyRaw(?:Expr|Statement)|RubyASTPrinter/.test(railsRoutesCompiler)) {
  fail("RailsRoutesCompiler introduced an unsafe broad type or raw/print boundary");
}
if (/\bcompileExpr\b|\bcompileStatement\b|\bstatic var\b/.test(railsRoutesCompiler)) {
  fail("RailsRoutesCompiler must not lower general expressions or hold static mutable state");
}
if (/\bRailsRoute(?:Decl|Target|Manifest)\b|\bRailsRoutes(?:Extractor|Emitter)\b|\bemittedRailsRoutePaths\b/.test(compiler)) {
  fail("RubyCompiler must reach the route declaration, validation, emitter, and manifest modules only through RailsRoutesCompiler");
}

// The shared literal helpers are the one copy of the small pure readers that
// the root and the Rails services used to duplicate. They must stay pure:
// no error reporting, no state, and no dependency on the root.
for (const [label, path, contract] of [
  [
    "RubyMetadataLiterals",
    metadataLiteralsPath,
    [
      "class RubyMetadataLiterals",
      "public static function unwrapTypedExpr(expr:TypedExpr):TypedExpr",
      "public static function typedStringLiteral(expr:TypedExpr):Null<String>",
      "public static function metadataStringLiteral(expr:haxe.macro.Expr):Null<String>",
      "public static function hasMeta(meta:Null<haxe.macro.Type.MetaAccess>, name:String):Bool",
      "public static function metaStringValue(meta:Null<haxe.macro.Type.MetaAccess>, name:String):Null<String>",
      "public static function metaStringParam(meta:Null<haxe.macro.Type.MetaAccess>, name:String, index:Int):Null<String>",
      "public static function fullTypeName(pack:Array<String>, name:String):String",
      "public static function staticCallInfo(callee:TypedExpr):Null<{owner:String, name:String}>",
      "public static function fieldAccessRawName(access:haxe.macro.Type.FieldAccess):String",
    ],
  ],
  [
    "RubySymbolLiteral",
    symbolLiteralPath,
    ["class RubySymbolLiteral", "public static function rubySymbolLiteral(value:String):String", "RubyStringLiteral.quote(value)"],
  ],
]) {
  if (!existsSync(path)) fail(`required shared literal helper is missing: ${relative(root, path)}`);
  const source = readFileSync(path, "utf8");
  for (const expected of contract) {
    if (!source.includes(expected)) fail(`${label} is missing shared helper contract: ${expected}`);
  }
  if (source.includes("reflaxe.ruby.RubyCompiler")) fail(`${label} depends back on RubyCompiler; shared helpers must remain one-way dependencies`);
  if (/\b(?:Dynamic|Any|Reflect|cast)\b/.test(source) || /RubyRaw(?:Expr|Statement)|RubyASTPrinter/.test(source)) {
    fail(`${label} introduced an unsafe broad type or raw/print boundary`);
  }
  if (/\bContext\.|\bstatic var\b/.test(source)) fail(`${label} must stay pure: no diagnostics and no static mutable state`);
}
// A Rails service must import the shared helpers instead of keeping a copy.
for (const path of haxeFiles(railsRoot)) {
  const source = readFileSync(path, "utf8");
  if (/static function (?:unwrap|unwrapTypedExpr|typedStringLiteral|metadataStringLiteral|metadataStringParam|metaStringParam|hasMeta|fieldAccessRawName)\(/.test(source)
    || /static function fullTypeName\(pack:/.test(source)) {
    fail(`${relative(root, path)} keeps a private copy of a RubyMetadataLiterals helper; import the shared one`);
  }
}

// The job lifecycle module owns the ActiveJob class-macro lines of a
// `@:railsJob` class. Every input is a literal, so it is stateless and static.
const railsJobLifecycle = readFileSync(join(railsRoot, "RailsJobLifecycle.hx"), "utf8");
for (const expected of [
  "class RailsJobLifecycle",
  "public static function lifecycleLines(varFields:Array<ClassVarData>):Array<String>",
  "public static function metadataLines(classType:ClassType):Array<String>",
  "public static function isLifecycleField(field:ClassVarData):Bool",
  '"rails.active_job.LifecycleDecl"',
]) {
  if (!railsJobLifecycle.includes(expected)) fail(`RailsJobLifecycle is missing owned job lifecycle contract: ${expected}`);
}
// The cable identifier module owns the `identified_by` lines of a
// `@:railsCableConnection` class. The root passes in the two identifier rules
// that connection method bodies also use.
const railsCableConnectionIdentifiers = readFileSync(join(railsRoot, "RailsCableConnectionIdentifiers.hx"), "utf8");
for (const expected of [
  "class RailsCableConnectionIdentifiers",
  "typedef RailsCableConnectionIdentifierFacts",
  "final isIdentifierType:haxe.macro.Type->Bool;",
  "final identifierName:TypedExpr->String;",
  "public function lines(classType:ClassType, varFields:Array<ClassVarData>):Array<String>",
  "public function isInternalField(field:ClassVarData):Bool",
  '"rails.action_cable.ConnectionDecl"',
]) {
  if (!railsCableConnectionIdentifiers.includes(expected)) {
    fail(`RailsCableConnectionIdentifiers is missing owned identifier contract: ${expected}`);
  }
}
// The controller lifecycle module owns the filter, forgery-protection, and
// rescue class-macro lines of a `@:railsController` class. It reads the
// `lifecycle` block one time into a typed record, which the root's strict
// required-filter check also reads. The root passes in the one metadata rule
// that the legacy filter metadata shares with other class macros.
const railsControllerLifecycle = readFileSync(join(railsRoot, "RailsControllerLifecycle.hx"), "utf8");
for (const expected of [
  "class RailsControllerLifecycle {",
  "class RailsControllerLifecycleDecl {",
  "typedef RailsControllerLifecycleEntry",
  "typedef RailsControllerLifecycleFacts",
  "final metadataValueCode:haxe.macro.Expr->String;",
  "public static function declaration(varFields:Array<ClassVarData>):RailsControllerLifecycleDecl",
  "public static function isLifecycleField(field:ClassVarData):Bool",
  "public function lines(classType:ClassType, lifecycle:RailsControllerLifecycleDecl):Array<String>",
  "public function metadataLines(funcFields:Array<ClassFuncData>):Array<String>",
  "public function each(visit:RailsControllerLifecycleEntry->Void):Void",
  "public function protectedFiltersByAction(funcFields:Array<ClassFuncData>):Map<String, Map<String, Bool>>",
  '"rails.action_controller.LifecycleDecl"',
]) {
  if (!railsControllerLifecycle.includes(expected)) {
    fail(`RailsControllerLifecycle is missing owned controller lifecycle contract: ${expected}`);
  }
}
for (const [label, source] of [
  ["RailsJobLifecycle", railsJobLifecycle],
  ["RailsCableConnectionIdentifiers", railsCableConnectionIdentifiers],
  ["RailsControllerLifecycle", railsControllerLifecycle],
]) {
  if (/\b(?:Dynamic|Any|Reflect|cast)\b/.test(source) || /RubyRaw(?:Expr|Statement)|RubyASTPrinter/.test(source)) {
    fail(`${label} introduced an unsafe broad type or raw/print boundary`);
  }
  if (/\bcompileExpr\b|\bcompileStatement\b|\bstatic var\b/.test(source)) {
    fail(`${label} must not lower general expressions or hold static mutable state`);
  }
}

for (const service of ["RailsMailerPreviewArtifacts.hx", "RailsTestArtifacts.hx"]) {
  const source = readFileSync(join(railsRoot, service), "utf8");
  if (/\b(?:Dynamic|Any|Reflect|cast)\b/.test(source)) {
    fail(`${service} introduced an unsafe broad type or reflection escape`);
  }
}

const plan = readFileSync(planPath, "utf8");
for (const expected of [
  "RailsArtifactPaths",
  "RailsActiveRecordResultLowering",
  "RailsCableConnectionIdentifiers",
  "RailsCallArgumentPlan",
  "RailsControllerLifecycle",
  "RailsJobLifecycle",
  "RubyMetadataLiterals",
  "RubySpecialCalls",
  "RubySymbolLiteral",
  "RailsMailerPreviewArtifacts",
  "RailsMigrationsCompiler",
  "RailsMigrationSafety",
  "RailsRoutesCompiler",
  "RailsRoutesEmitter",
  "RailsRoutesExtractor",
  "RailsTestArtifacts",
  "Dependency And Root-Growth Guard",
  "Per-Step Regression Contract",
]) {
  if (!plan.includes(expected)) fail(`responsibility map is missing ${expected}`);
}

const interpolationPadding = [join(root, "src"), join(root, "std")]
  .flatMap(haxeFiles)
  .map((file) => ({ file: relative(root, file), bytes: interpolationPaddingBytes(readFileSync(file, "utf8")) }))
  .filter((entry) => entry.bytes > 0)
  .sort((left, right) => right.bytes - left.bytes);
const interpolationPaddingTotal = interpolationPadding.reduce((sum, entry) => sum + entry.bytes, 0);
if (interpolationPaddingTotal > MAX_INTERPOLATION_PADDING_BYTES) {
  const worst = interpolationPadding.slice(0, 5).map((entry) => `${entry.file} (${entry.bytes})`).join(", ");
  fail(`string interpolation padding grew to ${interpolationPaddingTotal} bytes; the cap is ${MAX_INTERPOLATION_PADDING_BYTES}. Replace '\${expr}' with + concatenation or a $name reference in: ${worst}`);
}

const packageJson = JSON.parse(readFileSync(packagePath, "utf8"));
if (packageJson.scripts["test:ruby-loop-control"] !== "node scripts/ci/loop-control-smoke.js") {
  fail("package.json must expose the structural loop-control contract");
}
if (!packageJson.scripts.test.includes("npm run test:ruby-loop-control")) {
  fail("the full npm test gate must run the structural loop-control contract");
}
if (packageJson.scripts["test:ruby-structural-references"] !== "node scripts/ci/structural-reference-smoke.js") {
  fail("package.json must expose the structural-reference contract");
}
if (!packageJson.scripts.test.includes("npm run test:ruby-structural-references")) {
  fail("the full npm test gate must run the structural-reference contract");
}
if (packageJson.scripts["test:ruby-compiler-decomposition"] !== "node scripts/ci/ruby-compiler-decomposition-check.js") {
  fail("package.json must expose the decomposition guard");
}
if (!packageJson.scripts.test.includes("npm run test:ruby-compiler-decomposition")) {
  fail("the full npm test gate must run the decomposition guard");
}
// CI runs every npm test lane through the shard runner, which refuses to start
// when scripts/ci/test-shards.json and npm test list different lanes.
if (!readFileSync(workflowPath, "utf8").includes("run: node scripts/ci/run-test-shard.js --shard")) {
  fail("canonical CI must run the npm test lanes through scripts/ci/run-test-shard.js");
}

console.log(`[ruby-compiler-decomposition] OK: ${compilerLines}/${MAX_ROOT_LINES} lines, ${functionNames.length}/${MAX_ROOT_FUNCTIONS} functions, ${interpolationPaddingTotal}/${MAX_INTERPOLATION_PADDING_BYTES} interpolation padding bytes, one-way typed compiler and Rails services`);
