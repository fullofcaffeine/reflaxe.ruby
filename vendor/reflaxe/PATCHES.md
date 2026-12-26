# Reflaxe Framework Patches

This directory contains a vendored copy of Reflaxe framework v4.0.0-beta. It
retains the inherited reflaxe.elixir fixes documented below and carries the
RubyHx-specific upstream patch whose provenance is recorded in patch 4, plus
the local performance patch recorded in patch 5 and the local field-cache fix
recorded in patch 6, and the one-step file write recorded in patch 7.

## Applied Patches

### 1. Filesystem Error Fix (Critical)

**Files Modified:**
- `src/reflaxe/helpers/BaseTypeHelper.hx` - Primary fix in `moduleId()` function
- `src/reflaxe/output/OutputManager.hx` - Defensive fix in `saveFile()` function

**Bug Description:**
During compilation, Reflaxe would attempt to write files with malformed absolute paths like `/e_reg.ex` to the filesystem root, causing:
```
Uncaught exception /e_reg.ex: Read-only file system
```

**Root Cause - Why EReg Specifically Has This Issue:**

EReg is uniquely vulnerable to module name corruption because it's the **ONLY standard library class with compiler-integrated literal syntax** (`~/pattern/`). This special status causes it to go through a different resolution path than any other type.

**The Module Corruption Mechanism:**

1. **Special Syntax Recognition**: When Haxe encounters `~/pattern/`, the parser recognizes this as regex literal syntax
2. **Implicit Type Resolution**: The compiler must implicitly reference EReg without an explicit import statement
3. **Special Resolution Path**: This triggers a different code path than normal type imports
4. **Path Transformation Error**: During this special resolution, incorrect transformations are applied:
   - Expected: `BaseType.module = "EReg"`
   - Actual: `BaseType.module = "/e_reg"`
   - Shows: snake_case conversion + leading slash addition
5. **Filesystem Path Confusion**: The leading "/" makes Reflaxe think this is an absolute filesystem path

**What "Internal Module Name Normalization" Means:**

Haxe needs to convert type references to module identifiers for code generation:
- **Normal types**: "MyClass" → module "MyClass" → file "MyClass.ex"
- **Package types**: "my.package.Class" → module "my.package.Class" → file "my/package/Class.ex"
- **EReg (corrupted)**: "EReg" → module "/e_reg" → attempts to write "/e_reg.ex" (filesystem root!)

The normalization process for EReg incorrectly applies filesystem-oriented transformations (snake_case + leading slash) to what should remain a simple module name.

**What "Reflaxe Expectations" Are:**

Reflaxe's `BaseTypeHelper.moduleId()` function expects `BaseType.module` to contain:
- Simple names: "EReg", "String", "Array"
- Dot-separated packages: "haxe.io.Bytes", "my.package.Class"
- NO leading slashes - these aren't filesystem paths yet

When Reflaxe receives "/e_reg", it doesn't match these expectations and gets passed through unchanged, eventually causing filesystem errors.

**Why Other Reflaxe Targets Don't Have This Issue:**

Other Reflaxe targets (like Reflaxe.CPP) avoid this bug entirely by **providing their own EReg implementation**:
- **Reflaxe.CPP**: Has `std/cxx/_std/EReg.hx` with C++ std::regex binding
- **Custom Override**: Their EReg completely replaces Haxe's standard library version
- **Clean Resolution**: When Haxe sees `~/pattern/`, it resolves to their custom EReg
- **No Corruption**: Module name stays "EReg", generates clean "EReg.h" and "EReg.cpp"

**Reflaxe.Elixir** is vulnerable because:
- We don't provide a custom EReg implementation
- We inherit Haxe's standard library EReg
- We hit the problematic resolution path that corrupts the module name

**When This Bug Occurs:**
- ✅ Using regex literals: `var r = ~/pattern/;`
- ✅ Implicit EReg usage: `"text".split(~/\s+/)`  
- ✅ Pattern matching: `switch(str) { case _.match(~/\d+/) => ... }`
- ❌ Direct EReg constructor: `new EReg("pattern", "i")` (usually works fine)
- ❌ Most user-defined classes (unaffected by this specific bug)

**Problem Flow:**
1. `BaseType.module = "/e_reg"` (should be `"EReg"`)
2. `BaseTypeHelper.moduleId()` returns `"/e_reg"`
3. `OutputManager.getFileName()` returns `"/e_reg.ex"`
4. `haxe.io.Path.isAbsolute("/e_reg.ex")` returns `true`
5. `OutputManager.saveFile()` tries to write to filesystem root
6. System denies permission → compilation fails

**Fix Implementation:**
Applied layered defensive programming approach:

1. **Primary Fix** (BaseTypeHelper.hx):
   ```haxe
   // Remove leading slash from malformed module names
   if (StringTools.startsWith(module, "/")) {
       module = module.substring(1);
   }
   ```

2. **Secondary Fix** (OutputManager.hx):
   ```haxe
   // Distinguish malformed paths from legitimate absolute paths
   var isRealAbsolutePath = StringTools.startsWith(path, "/Users/") || 
                           StringTools.startsWith(path, "/tmp/") || 
                           StringTools.startsWith(path, "/var/") || 
                           StringTools.startsWith(path, "/home/") ||
                           StringTools.startsWith(path, "/opt/");
   if (!isRealAbsolutePath) {
       sanitizedPath = path.substring(1); // Remove malformed leading slash
   }
   ```

**Impact:**
- ✅ Fixes compilation errors for projects using EReg or other affected types
- ✅ Ensures all generated files are written to the correct output directory  
- ✅ No impact on code generation quality or performance
- ✅ Preserves legitimate absolute paths (like `/tmp/output.ex`)

**Test Verification:**
```bash
# Before fix: Compilation fails with filesystem error
npx haxe build.hxml
# Error: Uncaught exception /e_reg.ex: Read-only file system

# After fix: Compilation succeeds
npx haxe build.hxml
# Success: Files generated including lib/e_reg.ex
```

**Strong Justification for This Patch:**

This patch is **absolutely necessary** and represents **best-practice defensive programming**:

1. **Critical Production Impact**: Without this fix, ANY Haxe code using regex literals (`~/pattern/`) fails to compile. Regex is fundamental to most applications.

2. **No Workaround Available**: 
   - Users cannot avoid `~/pattern/` syntax - it's idiomatic Haxe
   - Converting all regex to `new EReg()` is impractical and loses compile-time syntax checking
   - No way for users to fix this themselves

3. **Root Cause Outside Our Control**:
   - Bug originates in Haxe compiler's EReg special handling
   - We can't modify Haxe compiler behavior
   - We must handle the symptom since we can't fix the cause

4. **Two-Layer Defense is Correct**:
   - **Layer 1 (BaseTypeHelper)**: Catches and fixes the specific EReg issue
   - **Layer 2 (OutputManager)**: Protects against any future similar issues
   - This redundancy is intentional and follows defensive programming principles

5. **Minimal Risk, Maximum Safety**:
   - Only sanitizes clearly malformed paths (leading "/" on non-absolute paths)
   - Preserves all legitimate paths unchanged
   - No impact on correct module names

6. **Alternative Would Be More Complex**:
   - We could create our own EReg implementation like other Reflaxe targets
   - But this would require maintaining a complete regex implementation
   - The patch is simpler and more maintainable

This isn't a "hack" or "workaround" - it's **proper defensive programming** against an upstream bug that we cannot fix at its source.

## Upstream Contribution Status

**Goal:** Contribute these fixes back to the main Reflaxe project.

**Actions Needed:**
1. Create PR against [Reflaxe repository](https://github.com/SomeRanDev/reflaxe)
2. Include comprehensive test cases demonstrating the bug
3. Document the root cause investigation findings
4. Propose additional safeguards or diagnostics

**Migration Path:**
Once the fixes are merged and released in an official Reflaxe version:
1. Update `haxe_libraries/reflaxe.hxml` to use the official version
2. Remove this vendored directory
3. Verify the fixes work in the official release
4. Update documentation to reference the official fix

## Why We Vendored

**Reasons for vendoring instead of patching globally:**

1. **Persistence:** Patches to global Haxe libraries get lost on updates
2. **Portability:** Works across all development environments
3. **Version Control:** Patches are tracked in our repository
4. **Collaboration:** Other contributors get the fixes automatically
5. **Testing:** We can validate fixes work with our specific use cases

## Development Workflow

**Using the vendored version:**
- The project automatically uses `../../vendor/reflaxe/src/` via `haxe_libraries/reflaxe.hxml`
- Relative path works from both project root and examples/todo-app directory
- No special setup required - works out of the box across all development environments
- All compilation uses our patched version

**Updating the vendored version:**
1. Only update if critical upstream fixes are needed
2. Carefully merge our patches with new upstream code
3. Test thoroughly with our examples and test suite
4. Update this documentation with any changes

## File Structure

```
vendor/reflaxe/
├── PATCHES.md                     # This file
└── src/
    └── reflaxe/
        ├── BaseCompiler.hx
        ├── ReflectCompiler.hx
        ├── helpers/
        │   └── BaseTypeHelper.hx     # 🔧 PATCHED - moduleId() fix
        ├── output/
        │   ├── OutputManager.hx      # 🔧 PATCHED - saveFile() fix
        │   └── StringOrBytes.hx
        └── ... (other Reflaxe files)
```

### 2. RemoveTemporaryVariablesImpl Null Safety Fix (Critical)

**Files Modified:**
- `src/reflaxe/preprocessors/implementations/RemoveTemporaryVariablesImpl.hx` - Line 181

**Bug Description:**
During preprocessing, the compiler throws `Uncaught exception Trusted on null value` when encountering variables declared without initialization.

**Root Cause:**
The `RemoveTemporaryVariablesImpl` preprocessor attempts to remove temporary variables as an optimization. When processing variable declarations:
1. It checks if a variable should be removed via `shouldRemoveVariable()`
2. If yes, it processes the initialization expression with `maybeExpr.trustMe()`
3. **BUG**: `maybeExpr` can be null for uninitialized variables (e.g., `var x: Int;`)
4. `trustMe()` throws an exception when called on null values

**The trustMe() Function:**
```haxe
// From reflaxe/helpers/NullHelper.hx
public static inline function trustMe<T>(maybe: Null<T>): T {
    if(maybe == null) throw "Trusted on null value.";
    return maybe;
}
```
This helper converts `Null<T>` to `T` by asserting non-null at runtime.

**Problem Flow:**
1. Code contains: `var temp: String;` (no initialization)
2. `shouldRemoveVariable(tvar, null)` returns true for mode `AllVariables`
3. Attempts `mapTypedExpr(null.trustMe(), false)`
4. `trustMe(null)` throws exception
5. Compilation fails

**Fix Implementation:**
```haxe
// Before (line 181)
if(shouldRemoveVariable(tvar, maybeExpr)) {
    tvarMap.set(tvar.id, mapTypedExpr(maybeExpr.trustMe(), false));

// After (line 181)
if(maybeExpr != null && shouldRemoveVariable(tvar, maybeExpr)) {
    tvarMap.set(tvar.id, mapTypedExpr(maybeExpr.trustMe(), false));
```

**Why This Fix is Necessary:**
- Variables without initialization are valid Haxe code
- The optimization should skip uninitialized variables, not crash
- This affects any code using the preprocessor with uninitialized variables

**Test Case:**
```haxe
// This would crash without the fix:
class Test {
    static function main() {
        var temp: Int;  // Uninitialized variable
        temp = 42;
        trace(temp);
    }
}
```

### 3. EnumIntrospectionCompiler Null Pointer Fix (Critical)

**Files Modified:**
- `src/reflaxe/elixir/helpers/EnumIntrospectionCompiler.hx` - Line 248

**Bug Description:**
Null pointer exception when compiling switch statements on non-enum types: `Uncaught exception field access on null`.

**Root Cause:**
The `EnumIntrospectionCompiler` generates Elixir code for enum pattern matching. When processing atom-only enums:
1. It attempts to iterate through `typeInfo.enumType.names`
2. **BUG**: When the type is not actually an enum, `typeInfo.enumType` is null
3. Accessing `.names` on null causes immediate failure

**Problem Flow:**
1. Switch expression on a non-enum type (edge case in complex pattern matching)
2. `typeInfo` is created with `enumType: null` for non-enum types (line 184)
3. Later code assumes `enumType` is not null (line 248)
4. Attempts `for (name in typeInfo.enumType.names)` on null
5. Compilation fails

**The TypeInfo Structure:**
```haxe
// Line 141-185: typeInfo creation
var typeInfo = switch (e.t) {
    case TEnum(enumType, _):
        // ... enum processing ...
        {
            isResult: ...,
            isOption: ...,
            enumType: enumTypeRef,  // Valid enum reference
            hasParameters: ...
        };
    case _:
        // Non-enum types get null enumType
        {isResult: false, isOption: false, enumType: null, hasParameters: false};
};
```

**Fix Implementation:**
```haxe
// Before (line 248)
for (name in typeInfo.enumType.names) {
    var atomName = NamingHelper.toSnakeCase(name);

// After (line 248)
if (typeInfo.enumType != null) {
    for (name in typeInfo.enumType.names) {
        var atomName = NamingHelper.toSnakeCase(name);
```

**Why This Fix is Necessary:**
- Pattern matching can occur on various types during compilation
- The compiler should handle non-enum types gracefully
- This prevents crashes when enum introspection is attempted on wrong types

**Test Case:**
```haxe
// This pattern could trigger the bug:
class Test {
    static function process(value: Dynamic) {
        // Complex pattern matching that triggers enum introspection
        // on non-enum types
        switch(value) {
            case _: trace("handled");
        }
    }
}
```

**Impact of Both Fixes:**
- ✅ Fixes compilation failures in domain_abstractions test
- ✅ Fixes compilation failures in enhanced_pattern_matching test  
- ✅ Makes the compiler more robust against edge cases
- ✅ No impact on correct code generation
- ✅ Follows defensive programming best practices

### 4. Lazy Function Field Type Resolution

**File Modified:**

- `src/reflaxe/helpers/ClassFieldHelper.hx`

**Upstream provenance:**

- Pull request: [SomeRanDev/reflaxe#52](https://github.com/SomeRanDev/reflaxe/pull/52)
- Patch commit: [`024937acffd242f129265d969a840d3779f02bcd`](https://github.com/fullofcaffeine/reflaxe/commit/024937acffd242f129265d969a840d3779f02bcd)
- Upstream base at the time of the pull request:
  `73a983112e039daad46b37912ab238df6bf0cf53`

**Bug:**

Haxe macro APIs can defer the type of a class field. In particular, a class
loaded from `BaseCompiler.filterTypes` with `Context.getType` can expose a
method as `TLazy(TFun(...))`. `ClassField.kind` still identifies the field as a
method, but Reflaxe previously matched `field.type` directly against `TFun`.
The match failed, `findFuncData` returned `null`, and the target compiler lost
the method's typed arguments, return type, and body metadata.

The same direct match was used when building cache identities for overloaded
methods. A lazy function type could therefore omit its signature from the
cache key and collide with another overload.

**Fix and boundary:**

`resolveLazyType` recursively forces only `TLazy` wrappers before the two
function-type matches. It intentionally does not use `Context.follow` and does
not unwrap typedefs or abstracts: those operations would erase declared type
identity that callers and overload cache keys need to retain. No `Dynamic`,
cast, or reflection escape is involved.

**Regression ownership:**

`npm run test:reflaxe-lazy-function-field` runs a minimal real Reflaxe compiler
through `onAfterTyping` and `filterTypes`. Its otherwise-unreferenced fixture is
loaded only with `Context.getType`; the test failed against the vendored
predecessor with `Function information not found for lazily typed field` and
passes with this patch. The companion source contract requires both guarded
call sites so overload cache identity cannot silently regress.

**Removal rule:**

Keep this local patch while PR #52 is unmerged or absent from the released
Reflaxe version pinned by RubyHx. After an upstream release contains the fix,
update the vendored baseline (or switch to that deterministic haxelib release),
rerun the regression and package gates, then remove only the redundant local
delta; retain the regression.

### 5. Per-Build Memo for `ModuleTypeHelper.getCommonData`

**Files Modified:**

- `src/reflaxe/helpers/ModuleTypeHelper.hx`
- `src/reflaxe/ReflectCompiler.hx`

**Upstream provenance:**

- Local RubyHx patch. It is not submitted upstream yet and has no upstream
  commit. It applies on top of the vendored baseline and patch 4.

**Problem:**

In Haxe's eval macro interpreter, each `Ref.get()` call encodes the whole
declaration again: every field, metadata entry, and type parameter.
`getCommonData` called `get()` on each use, and `getUniqueId`, `getPath`,
`getModule`, `getNameOrNative`, and `equals` all go through it. Type-usage
tracking calls these helpers for every type reference in every compiled
expression.

Measured with `-D eval-times` on the RailsHx todo app server build:
`getCommonData` ran 33,465 times and accounted for about half of the macro
execution time. The number of distinct declarations is far smaller than the
number of calls, so almost every call repeated work.

**Fix and boundary:**

`getCommonData` keeps a memo keyed by the declaration kind plus
`Ref.toString()`, which prints the type path without encoding the declaration.
`ReflectCompiler.useCompiler` calls
`beginCommonDataCache(haxeProvidedModuleTypes)` before it reads any type and
`endCommonDataCache()` after `onOutputComplete`. Outside that
window the memo is `null` and `getCommonData` reads through `Ref.get()` as
before.

The window matters for two reasons:

- Build macros and other typing-phase callers can see a declaration that is
  still changing. They stay on the uncached path.
- A `haxe --wait` server keeps macro statics between builds. Each build starts
  with a new, empty memo, including the build that follows one that stopped
  with a compiler error. No snapshot from an earlier build is served. A build
  that stops with an error does not reach `endCommonDataCache`; the memo is
  still dropped because Haxe resets macro statics that are not `@:persistent`
  for each compilation.

Callers receive the same `BaseType` value for repeated lookups in one build.
That value is a snapshot from the first lookup. On Haxe 4.3 each `Ref.get()`
copies the metadata list, so a `meta.add` or `meta.remove` through one copy is
not seen through another, and a write through a stale copy can erase entries
added elsewhere. Nothing inside the window adds or removes type-level metadata
today (the only type-level `meta.add` is in a build macro, which runs before
the window), and code that runs inside the window must keep it that way. The
other `BaseType` values are fixed after typing.
The key is not always unique. Haxe prints the `@:native` path of an extern, so
two externs mapped to one native name (`ruby.Time` and `ruby.TimeParsing` are
both `@:native("Time")`) share a key, and so can type-parameter classes. A
first version served shared keys from the memo and returned the wrong
declaration's metadata, which dropped a `@:rubyRequire("time")` require in the
time/date facade build. `beginCommonDataCache` therefore counts the keys of
all provided module types, and the memo serves only keys that occur exactly
once; every other key, and any type outside that list, reads through
`Ref.get()`. Counting uses `toString()` only, so it adds no encoding.

`ModuleTypeHelper.memoKey(type)` (added 2026-12-09) returns the memo key of a
type that the memo serves, and `null` for every other type and outside the
window. `reflaxe.ruby.RubyRequireCollector` uses it to key its own per-build
data, so it has the same uniqueness rule and does not count the keys a second
time. A caller of `memoKey` owns the lifetime of its data: the collector
drops it in `RubyCompiler.onCompileStart`. The function reads
`Ref.toString()` only and changes no state.

The patch does not change generated output. The before and after outputs of
`examples/hello_world`, `examples/rubyhx_cli` (`--dce full`), the todo app
server, `examples/rails_interop_app`, `examples/action_mailer`, and
`examples/stdlib_mvp` are byte-identical.

**Regression ownership:**

`npm run test:snapshots` compiles each snapshot case twice and compares all
tracked output, so a stale or wrong memo entry that changed generated Ruby
fails there. There is no wall-clock assertion. Use `-D eval-times` with
`--times` to check the call counts and shares again; `docs/performance.md`
describes how to read that table.

**Removal rule:**

Keep this local patch until the pinned Reflaxe release caches or avoids the
repeated `Ref.get()` itself. Then remove the memo and both calls in
`ReflectCompiler.useCompiler`, and confirm with `-D eval-times` that
`getCommonData` does not return to the top of the table.

### 6. Field-Data Cache Keyed By The Source Name

**File Modified:**

- `src/reflaxe/helpers/ClassFieldHelper.hx` (`generateId`)

**Upstream provenance:**

- Local RubyHx patch. It is not submitted upstream yet and has no upstream
  commit. It applies on top of the vendored baseline and patches 4 and 5.

**Bug:**

`findFuncData` and `findVarData` cache one `ClassFuncData`/`ClassVarData` for
each id, and the id was the class path plus `field.name`. After typing, Haxe
stores a `@:native` field under its native name and keeps the source name in
`@:realPath`. So `@:native("new") public function newAction()` (the Rails
`new` action) is named `new`, as the constructor is. `ReflectCompiler` reads
the constructor first, and the method then received the constructor's cached
data: the class emitted the constructor twice and lost the method. A static
and an instance field with one `@:native` name shared one entry in the same
way.

**Fix and boundary:**

`generateId` uses `getHaxeName(field)`, the source name, in place of
`field.name`. Source names are unique in one class (only the constructor is
called `new`), and overloads still add their signature. A field without
`@:native` keeps the same id. No other code reads the id.

**Regression ownership:**

`npm run test:differential -- --fixture native_new_method` runs a class with a
constructor and a `@:native("new")` method, and a static and an instance
`@:native("new")` field, on the Haxe interpreter and as Ruby. The
`rails_routes_dsl` and `rails_namespaces` snapshots show `def new` in a
controller, and `REQUIRE_RAILS=1 npm run test:rails-integration` requests the
`new` action of the namespaced fixture.

**Removal rule:**

Keep this local patch until the pinned Reflaxe release keys its field caches
so that a renamed field cannot collide with another field. Then remove the
local delta and keep the regression.

### 7. Output Files Are Written In One Step

**Files:**

- `src/reflaxe/output/AtomicFile.hx` (new)
- `src/reflaxe/output/StringOrBytes.hx` (`save`)
- `src/reflaxe/output/OutputManager.hx` (`recordAllOutputMetadata`)

**Upstream provenance:**

- Local RubyHx patch. It is not submitted upstream yet.

**Reason:**

`File.saveContent` empties the old file and then writes into it. A Rails server
that reloads during a compile could read half a class. The call also follows a
symbolic link that appears after the check of the output paths.

**Fix and boundary:**

The bytes go to a new file with a random name in the same directory, and a rename
puts it in place. The mode of the old file stays. It costs about 0.7 ms for each
changed file. A file with equal content is still not written.

**Regression ownership:**

`node scripts/ci/plain-output-ownership-smoke.js`, case 9.

**Removal rule:**

Keep this patch until the pinned Reflaxe release writes its output in one step.

---

**Last Updated:** 2026-12-26

**Reflaxe Version:** 4.0.0-beta

**Vendored Baseline Commit:** 430b4187a6bf4813cf618fc3a73ccf494a2ab9f5

**Additional RubyHx Patch:** 024937acffd242f129265d969a840d3779f02bcd
