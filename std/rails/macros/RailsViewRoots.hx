package rails.macros;

#if macro
import haxe.io.Path;
import haxe.macro.Context;
import haxe.macro.Expr.Position;
import reflaxe.macros.TypingWarnings;
import sys.FileSystem;

/**
	The view roots that one source directory may use, split at the project
	boundary. Both lists hold absolute `app/views` or `rails/app/views`
	directories in search order.
**/
private typedef ViewRootSearch = {
	/** Roots inside the project. A template found here is accepted silently. **/
	final project:Array<String>;

	/**
		Roots above the project that the earlier unbounded walk also reached.
		A template found only here gets RHX2015, which the strict define turns
		into an error.
	**/
	final outside:Array<String>;

	/** The project directories themselves. **/
	final directories:Array<String>;
}

/**
	The one Rails view-root resolver of the checked references to Rails-owned
	ERB: `Template.existing`, `Component.existing`, `StreamTarget.existing`,
	and the `Template.existing` arguments that `ViewMacro` and `MailerMacro`
	read before typing.

	Why it exists: each of those macros had its own copy of a walk that ran
	again for every reference and accepted `app/views` in every parent
	directory of the source file. A stray `$HOME/app/views` could satisfy the
	check for a file that the Rails app never renders, and the compile server
	kept a passing module after its ERB file was deleted.

	Search rule. A view root is an `app/views` or `rails/app/views` directory
	inside one of these project directories, in this order:

	1. the directory of the Haxe source file and each parent directory up to
	   and including the compiler working directory, when the file is inside
	   that directory;
	2. the compiler working directory (a generated app compiles from its
	   Rails root with a relative `-cp src_haxe`);
	3. the `ruby_output` directory, which is the Rails app that the compile
	   writes into.

	The search stops there. The earlier walk also reached the parents above
	the working directory when the class path was absolute or climbed with
	`..` (Haxe reports a position relative when its class path is relative,
	and the walk stopped at the first segment of that path). A template that
	only such a parent holds still compiles in major 1, with warning RHX2015,
	because a layout that compiled before must keep compiling.
	`-D reflaxe_ruby_strict_view_roots` makes that an error. A parent that
	the earlier walk did not reach is never searched, so the bound rejects
	nothing that compiled before and accepts nothing new outside the project.

	Cache: the roots of each source directory and the existence of each
	candidate file are computed once per compile. Haxe initializes the static
	variables of macro code again for each compile, also in the compile
	server, so these maps never carry file-system state into the next compile.

	Compile server: each ERB file that satisfies a reference becomes a
	dependency of the module that holds the reference
	(`Context.registerModuleDependency`). When the file changes or is deleted,
	the server types that module again, so a deleted ERB file fails the next
	warm compile instead of passing from the cache, and an edited ERB file is
	read again by `StreamTarget.existing`. A missing file needs no dependency:
	the reference fails the compile, and Haxe caches no module of a failed
	compile.
**/
class RailsViewRoots {
	/** Turns warning RHX2015 into a compile error. **/
	public static inline final STRICT_DEFINE = "reflaxe_ruby_strict_view_roots";

	/** The output directory define of the Ruby target (`RubyBuildContext` default). **/
	static inline final OUTPUT_DEFINE = "ruby_output";

	static final ROOT_NAMES = ["app/views", "rails/app/views"];

	static var searches:Map<String, ViewRootSearch> = [];
	static var directories:Map<String, Bool> = [];
	static var files:Map<String, Bool> = [];
	static var reported:Map<String, Bool> = [];

	/**
		Stops the compile unless a Rails ERB file exists for `path`. `api` is the
		reference as the author wrote it, such as `Template.existing`. The text is
		the one these references have always reported.
	**/
	public static function requireTemplate(api:String, path:String, renderPath:String, pos:Position):Void {
		if (templateFiles(api, path, renderPath, pos).length == 0) {
			Context.error(api + " could not find a Rails ERB template for `" + path + "` under app/views or rails/app/views.", pos);
		}
	}

	/**
		The existing ERB files that Rails can render for `renderPath` (a
		validated template path without extension or partial underscore), as
		`name.html.erb`, `name.erb`, `_name.html.erb` or `_name.erb` under a view
		root. Project roots win: the roots outside the project are read only when
		no project root has a file, and then RHX2015 is reported at `pos`.

		Returns an empty array when no root has a file; the caller reports that
		with its own message.
	**/
	public static function templateFiles(api:String, path:String, renderPath:String, pos:Position):Array<String> {
		var search = searchFor(Context.getPosInfos(pos).file);
		var found = existingCandidates(search.project, renderPath);
		if (found.length == 0) {
			found = existingCandidates(search.outside, renderPath);
			if (found.length > 0) {
				reportOutside(api, path, renderPath, found[0], pos);
			}
		}
		var module = Context.getLocalModule();
		if (module != null && module != "") {
			for (file in found) {
				Context.registerModuleDependency(module, file);
			}
		}
		return found;
	}

	/**
		The first of the relative `paths` that a project directory has, or null.
		`rails/<path>` counts too, where an app keeps its Rails-owned files beside
		its Haxe source. The module that asks depends on the file, so a change of
		the file types the module again in the compile server.
	**/
	public static function projectFile(paths:Array<String>, pos:Position):Null<String> {
		for (directory in searchFor(Context.getPosInfos(pos).file).directories) {
			for (path in paths) {
				for (file in [directory + "/" + path, directory + "/rails/" + path]) {
					if (isFile(file)) {
						Context.registerModuleDependency(Context.getLocalModule(), file);
						return file;
					}
				}
			}
		}
		return null;
	}

	static function searchFor(sourceFile:String):ViewRootSearch {
		// The cache key is the directory exactly as the position names it. The
		// working directory does not change during a compile, so the key fixes
		// the absolute directory too.
		var rawDirectory = normalizeSlashes(Path.directory(sourceFile == null ? "" : sourceFile));
		var cached = searches.get(rawDirectory);
		if (cached != null) {
			return cached;
		}
		var cwd = canonical(Sys.getCwd());
		var sourceDirectory = canonical(absolute(rawDirectory, cwd));

		var projectDirectories:Array<String> = [];
		if (isWithin(sourceDirectory, cwd)) {
			var current:Null<String> = sourceDirectory;
			while (current != null) {
				projectDirectories.push(current);
				current = current == cwd ? null : parentOf(current);
			}
		}
		addUnique(projectDirectories, cwd);
		var output = Context.definedValue(OUTPUT_DEFINE);
		if (output != null && StringTools.trim(output) != "") {
			addUnique(projectDirectories, canonical(absolute(normalizeSlashes(output), cwd)));
		}

		var outsideDirectories = [
			for (directory in previousWalk(rawDirectory)) {
				var resolved = canonical(absolute(directory, cwd));
				if (!projectDirectories.contains(resolved)) resolved;
			}
		];
		var project = rootsIn(projectDirectories, []);
		var search:ViewRootSearch = {project: project, outside: rootsIn(outsideDirectories, project), directories: projectDirectories};
		searches.set(rawDirectory, search);
		return search;
	}

	/**
		The directories that the walk before this resolver visited, in its own
		form: from the directory of the position up to the first segment of the
		path. For a relative position the first segment is a directory below the
		working directory, or `..` for a class path such as `-cp ../src`. For an
		absolute position it is the top-level directory such as `/Users`; the
		walk never visited `/` itself.
	**/
	static function previousWalk(rawDirectory:String):Array<String> {
		var visited:Array<String> = [];
		var current = rawDirectory;
		while (current != "" && current != ".") {
			visited.push(current);
			var parent = Path.directory(current);
			if (parent == current || parent == "") {
				break;
			}
			current = parent;
		}
		return visited;
	}

	static function rootsIn(directories:Array<String>, exclude:Array<String>):Array<String> {
		var roots:Array<String> = [];
		for (directory in directories) {
			for (name in ROOT_NAMES) {
				var root = directory == "/" ? "/" + name : directory + "/" + name;
				if (!roots.contains(root) && !exclude.contains(root) && isDirectory(root)) {
					roots.push(root);
				}
			}
		}
		return roots;
	}

	static function existingCandidates(roots:Array<String>, renderPath:String):Array<String> {
		var slash = renderPath.lastIndexOf("/");
		var directory = slash == -1 ? "" : renderPath.substr(0, slash + 1);
		var name = slash == -1 ? renderPath : renderPath.substr(slash + 1);
		var found:Array<String> = [];
		for (root in roots) {
			for (candidate in [
				root + "/" + renderPath + ".html.erb",
				root + "/" + renderPath + ".erb",
				root + "/" + directory + "_" + name + ".html.erb",
				root + "/" + directory + "_" + name + ".erb"
			]) {
				if (isFile(candidate)) {
					found.push(candidate);
				}
			}
		}
		return found;
	}

	static function reportOutside(api:String, path:String, renderPath:String, file:String, pos:Position):Void {
		// `ViewMacro`/`MailerMacro` and the `Template.existing` macro can check
		// the same reference, so each position reports once.
		var info = Context.getPosInfos(pos);
		var key = info.file + ":" + info.min + ":" + info.max + ":" + renderPath;
		if (reported.exists(key)) {
			return;
		}
		reported.set(key, true);
		var message = RailsDiagnosticCodes.tag(RailsDiagnosticCodes.VIEW_ROOT_OUTSIDE_PROJECT)
			+ api
			+ " found the Rails ERB template for `"
			+ path
			+ "` only at "
			+ file
			+ ", outside the project. RailsHx looks for app/views and rails/app/views from the source file up to the compiler working directory ("
			+ canonical(Sys.getCwd())
			+ "), in that directory, and in the "
			+ OUTPUT_DEFINE
			+ " Rails app, because Rails renders templates only from its own app root. Compile from the Rails app root, or set "
			+ OUTPUT_DEFINE
			+ " to the Rails app that owns the template.";
		if (Context.defined(STRICT_DEFINE)) {
			Context.error(message, pos);
		} else {
			TypingWarnings.warn(message
				+ " This becomes a compile error in the next major release; define "
				+ STRICT_DEFINE
				+ " to make it an error now.",
				pos);
		}
	}

	static function isDirectory(path:String):Bool {
		var known = directories.get(path);
		if (known == null) {
			known = FileSystem.exists(path) && FileSystem.isDirectory(path);
			directories.set(path, known);
		}
		return known;
	}

	static function isFile(path:String):Bool {
		var known = files.get(path);
		if (known == null) {
			known = FileSystem.exists(path) && !FileSystem.isDirectory(path);
			files.set(path, known);
		}
		return known;
	}

	static function absolute(path:String, cwd:String):String {
		return withoutTrailingSlash(Path.normalize(Path.isAbsolute(path) ? path : cwd + "/" + path));
	}

	/**
		Resolves symbolic links, so that a class path through a link (macOS
		`/tmp` is `/private/tmp`) compares equal to the working directory that
		`Sys.getCwd()` reports. A path that does not exist stays as it is.
	**/
	static function canonical(path:String):String {
		var normalized = withoutTrailingSlash(Path.normalize(normalizeSlashes(path)));
		if (!FileSystem.exists(normalized)) {
			return normalized;
		}
		try {
			var resolved = FileSystem.fullPath(normalized);
			return resolved == null ? normalized : withoutTrailingSlash(Path.normalize(normalizeSlashes(resolved)));
		} catch (_:haxe.Exception) {
			return normalized;
		}
	}

	static function isWithin(directory:String, base:String):Bool {
		return directory == base || StringTools.startsWith(directory, base == "/" ? "/" : base + "/");
	}

	static function parentOf(directory:String):Null<String> {
		var parent = Path.directory(directory);
		if (parent == "" && StringTools.startsWith(directory, "/") && directory != "/") {
			parent = "/";
		}
		return parent == "" || parent == directory ? null : parent;
	}

	static function addUnique(list:Array<String>, value:String):Void {
		if (!list.contains(value)) {
			list.push(value);
		}
	}

	static function withoutTrailingSlash(path:String):String {
		var trimmed = path;
		while (trimmed.length > 1 && StringTools.endsWith(trimmed, "/")) {
			trimmed = trimmed.substr(0, trimmed.length - 1);
		}
		return trimmed;
	}

	static function normalizeSlashes(path:String):String {
		return StringTools.replace(path == null ? "" : StringTools.trim(path), "\\", "/");
	}
}
#end
