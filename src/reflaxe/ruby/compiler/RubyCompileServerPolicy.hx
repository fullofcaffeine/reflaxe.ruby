package reflaxe.ruby.compiler;

#if macro
import haxe.io.Path;
import haxe.macro.Compiler as MacroCompiler;
import haxe.macro.Context;
import reflaxe.ReflectCompiler;

/**
	Two rules for a compile through the Haxe compile server (`haxe --wait`,
	`haxe --connect`): it generates the whole program, and it reuses only the
	modules of its own project.

	Why the whole program: the server keeps typed modules between compiles.
	Reflaxe then remembers that an earlier compile ran in the same server
	process and gives the target only the classes that Haxe typed again (its
	"build cache check"). That is correct for a target whose files are independent. Ruby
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

	Why only its own project: the server finds a kept module by its name and by
	the defines of the compile. It does not compare the class paths (Haxe 4.3.7;
	its JavaScript target does the same). Two projects with the same defines,
	for example the same relative `ruby_output`, then share modules: the second
	project got the `Main` of the first one. A class path that was added and shadows a class had
	no effect either. `separateProjects` makes the class paths a define, so the
	server keeps the modules of each class path list apart. The modules of the
	compiler itself stay shared, so a second project still starts warm.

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

	/** Internal define that holds the absolute class paths of the compile. **/
	static inline final PROJECT_DEFINE = "reflaxe_ruby_server_project";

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

	/**
		Call once for each compile, in an initialization macro, after the
		compiler has added its class paths. A define of that phase still
		belongs to the key under which the server keeps typed modules.
	**/
	public static function separateProjects():Void {
		var workingDirectory = Path.normalize(Sys.getCwd());
		var classPaths = [
			for (path in Context.getClassPath())
				Path.normalize(Path.isAbsolute(path) ? path : Path.join([workingDirectory, path]))
		];
		MacroCompiler.define(PROJECT_DEFINE, classPaths.join(";"));
	}
}
#end
