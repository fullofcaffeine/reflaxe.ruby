package reflaxe.ruby;

#if macro
import haxe.io.Path;
import haxe.macro.Compiler;
import haxe.macro.Context;
import sys.FileSystem;
#end

/**
	Compiles all classes of an app, as Rails loads all files below `app/`.

	Haxe compiles only the classes that something refers to. In a Rails app,
	nothing refers to a migration, a test, a mailer preview, or the controller
	of a Rails-owned route. Without this macro such a class needs an entry in a
	main class. A forgotten entry gives no error: the compile passes and writes
	no Rails file.

	A build file calls it once, after the `-cp` line of the directory:

	```
	-cp src_haxe
	--macro reflaxe.ruby.AppSources.include("src_haxe", ["client", "tools"])
	```

	`haxe.macro.Compiler.include` has the same purpose. For a whole directory it
	needs the class path as an argument, and then it also runs for editor
	completion, where one syntax error in another file stops the completion.
	Its order depends on the file system.
**/
class AppSources {
	#if macro
	/**
		Compiles each module below `directory`, in the order of the names.

		`directory` must be a class path of the build. `without` names packages
		that belong to another build, such as `client` for the browser code. A
		package that does not exist is no error.
	**/
	public static function include(directory:String, ?without:Array<String>):Void {
		// An editor request compiles the file of the request and what it needs.
		if (isRequestForOneFile()) {
			return;
		}
		var pos = Context.currentPos();
		if (!FileSystem.exists(directory) || !FileSystem.isDirectory(directory)) {
			Context.error('AppSources.include: there is no directory "$directory" in ${Sys.getCwd()}.', pos);
			return;
		}
		if (!Lambda.exists(Context.getClassPath(),
			path -> Path.removeTrailingSlashes(Path.normalize(path)) == Path.removeTrailingSlashes(Path.normalize(directory)))) {
			Context.error('AppSources.include: "$directory" is not a class path. Add the line `-cp $directory` to the build file.', pos);
			return;
		}
		Context.onAfterInitMacros(() -> {
			for (name in modules(directory, "", without ?? [])) {
				if (Context.getDisplayMode().match(None)) {
					Context.getModule(name);
				} else {
					// One file with an error must not hide the usages in the other files.
					try {
						Context.getModule(name);
					} catch (_:haxe.macro.Expr.Error) {}
				}
			}
		});
	}

	/**
		True when an editor asks about one file. A search for usages, and the errors
		of the whole app, need all files.

		This class reads only `haxe.macro`. A build file can call it before the line
		that adds the other macros of the compiler to the class path.
	**/
	static function isRequestForOneFile():Bool {
		return switch (Context.getDisplayMode()) {
			case None: isErrorRequestForOneFile(Compiler.getConfiguration().args);
			case References(_, _, _) | Implementation: false;
			case _: true;
		}
	}

	/** A request for errors has no display mode. Only its text names the file. **/
	static function isErrorRequestForOneFile(args:Array<String>):Bool {
		var request = args.indexOf("--display") + 1;
		return request > 0 && ~/diagnostics.*"file": *"|"fileContents": *\[|@diagnostics/.match(args[request]);
	}

	static function modules(directory:String, pack:String, without:Array<String>):Array<String> {
		var entries = FileSystem.readDirectory(directory);
		entries.sort(Reflect.compare);
		var out:Array<String> = [];
		for (entry in entries) {
			var path = directory + "/" + entry;
			if (FileSystem.isDirectory(path)) {
				if (~/^[a-z_][A-Za-z0-9_]*$/.match(entry) && !without.contains(pack + entry)) {
					out = out.concat(modules(path, pack + entry + ".", without));
				}
			} else if (~/^[A-Z][A-Za-z0-9_]*\.hx$/.match(entry)) {
				out.push(pack + entry.substr(0, entry.length - 3));
			}
		}
		return out;
	}
	#end
}
