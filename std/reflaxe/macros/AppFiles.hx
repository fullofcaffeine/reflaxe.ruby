package reflaxe.macros;

#if macro
import haxe.io.Path;
import haxe.macro.Context;
import sys.FileSystem;

/**
	Tells the Haxe source of an application from that of a library.

	A file belongs to the application when it is below the working directory of
	the compile and is not part of a library. A library has a `haxelib.json`,
	lies in a directory for code of others (`vendor`, `node_modules`), or is
	RailsHx itself, which an application can keep anywhere.

	`StrictTypes` reports faults only in these files, and the source map
	(`reflaxe.ruby.compiler.RubySourceMap`) names only these files. Make one
	instance for each compile: a compile server keeps static state between
	projects.
**/
class AppFiles {
	/** Files that only a RailsHx class path has: they mark it, wherever the application keeps it. **/
	static final FRAMEWORK_FILES = [
		"reflaxe/macros/StrictTypes.hx",
		"reflaxe/ruby/CompilerInit.hx",
		"reflaxe/ReflectCompiler.hx"
	];

	/** Directories that hold code of others by convention. **/
	static final FOREIGN_DIRECTORIES = [".haxelib", "node_modules", "vendor"];

	final root = Path.addTrailingSlash(normalize(Sys.getCwd()));
	final frameworkRoots:Array<String>;
	final paths = new Map<String, Null<String>>();

	/** For each directory as a position names it: its path below the working directory, or null for one of a library. **/
	final directories = new Map<String, Null<String>>();

	public function new() {
		frameworkRoots = [
			for (classPath in Context.getClassPath())
				if (Lambda.exists(FRAMEWORK_FILES, file -> FileSystem.exists(Path.join([classPath, file])))) Path.addTrailingSlash(absolute(classPath))
		];
	}

	/** The path of `file` below the working directory, or null when the application does not own it. **/
	public function pathOf(file:String):Null<String> {
		if (!paths.exists(file)) {
			var directory = Path.directory(file);
			// `Path.normalize` reads each character in the macro interpreter, so only a new directory gets it.
			if (!directories.exists(directory)) {
				directories.set(directory, ownedDirectory(Path.addTrailingSlash(absolute(directory))));
			}
			var owned = directories.get(directory);
			paths.set(file, owned == null || !FileSystem.exists(file) ? null : owned + Path.withoutDirectory(file));
		}
		return paths.get(file);
	}

	function ownedDirectory(directory:String):Null<String> {
		if (!StringTools.startsWith(directory, root)
			|| Lambda.exists(frameworkRoots, library -> StringTools.startsWith(directory, library))) {
			return null;
		}
		var path = directory.substr(root.length);
		var current = root;
		for (name in path.split("/")) {
			current += name + "/";
			if (name != "" && (FOREIGN_DIRECTORIES.contains(name) || FileSystem.exists(current + "haxelib.json"))) {
				return null;
			}
		}
		return path;
	}

	static function absolute(path:String):String {
		return normalize(Path.isAbsolute(path) ? path : Path.join([Sys.getCwd(), path]));
	}

	static function normalize(path:String):String {
		return Path.normalize(path).split("\\").join("/");
	}
}
#end
