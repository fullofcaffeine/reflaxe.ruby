package reflaxe.ruby.compiler;

#if macro
import haxe.macro.Context;
import reflaxe.ReflectCompiler;

/**
	Decides what a compile through the Haxe compile server (`haxe --wait`,
	`haxe --connect`) generates: always the whole program.

	Why this exists: the server keeps typed modules between compiles. Reflaxe
	then remembers that an earlier compile ran in the same server process and
	gives the target only the classes that Haxe typed again (its "build cache
	check"). That is correct for a target whose files are independent. Ruby
	output is not: `hx_loader.rb` and `run.rb` list every file in static
	initialization order, the runtime file set depends on every type's use of
	it, `.railshx/manifest.json` lists every written file, and Reflaxe only
	deletes the files of removed types after a full generation. With the
	filter on, a method body edit dropped most requires from the loader, and a
	deleted view, controller or model kept its file.

	What it does: `requireFullGeneration` runs before `ReflectCompiler.Start`
	and clears the flag in which Reflaxe remembers the earlier compile. Reflaxe
	then treats each compile as the first one: it does not add its tracking
	build macro, it passes every type to the compiler, and it deletes stale
	files. The server still saves the work that is expensive: parsing and
	typing the compiler itself and the unchanged user modules.

	Why not the Reflaxe define `reflaxe.disallow_build_cache_check`: it has
	the same effect, but Reflaxe reads it with `#if` in macro code. An
	initialization macro cannot set a define early enough for that, so each
	user would have to pass it. The flag is a private static of the vendored
	Reflaxe; `@:privateAccess` keeps the vendored copy unpatched, and a rename
	there stops this file from compiling.

	No other state needs a reset: Haxe initializes the static variables of
	macro code again for each compile unless they are `@:persistent`, and
	`npm run test:warm-server-parity` rejects `@:persistent` in this
	repository's compiler and macro code.
**/
class RubyCompileServerPolicy {
	/**
		Test-only define that keeps Reflaxe's partial generation. The output
		of a warm compile is then wrong. `npm run test:warm-server-parity`
		uses it as its negative control, to prove that the gate still sees
		the difference. Do not use it in a build.
	**/
	public static inline final UNSAFE_PARTIAL_GENERATION_DEFINE = "reflaxe_ruby_unsafe_partial_server_generation";

	/**
		Call once for each compile, before `ReflectCompiler.Start`.
	**/
	public static function requireFullGeneration():Void {
		#if !reflaxe.disallow_build_cache_check
		if (Context.defined(UNSAFE_PARTIAL_GENERATION_DEFINE)) {
			return;
		}
		// `isCachedRun` is `@:persistent`: it is the only value that survives
		// from one compile to the next in a server process.
		@:privateAccess ReflectCompiler.isCachedRun = false;
		#end
	}
}
#end
