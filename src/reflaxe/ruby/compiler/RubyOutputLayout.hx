package reflaxe.ruby.compiler;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Expr.Position;
#end
import rails.macros.RailsDiagnosticCodes;
import reflaxe.ruby.naming.RubyNaming;

/**
	Centralizes Ruby output identities that cannot follow the default naming rules.

	The compiler must use the same override when it declares an owned type,
	references that type, and chooses its output filename. Keeping those decisions
	here prevents a collision fix from changing only one call site and emitting a
	constant whose references or feature path no longer agree.

	Most types still delegate directly to `RubyNaming`. The exceptions are the
	two Haxe std root types that share a name with a Ruby constant.

	Haxe's portable root `Date`: emitting it as Ruby `Date` in `date.rb` would
	conflict with the native `ruby.Date` facade. Because generated output is on
	`$LOAD_PATH`, `require "date"` could load that generated file instead of Ruby's
	date library, and both APIs would also compete for the same `Date` constant.
	Using `HxDate` in `hx_date.rb` keeps the portable and native contracts distinct
	while preserving the established load-path-first behavior that permits
	intentional generated or app-local feature implementations.

	Haxe's root `Math`: emitting it as Ruby `Math` would reopen Ruby's core
	module and replace `Math.sqrt`, `Math.log` and the other shared names for
	every gem and caller in the process (`Math.log(8, 2)` would raise and
	`Math.sqrt(-1)` would return NaN). The Haxe type is `HxMath` in
	`hx_math.rb`, in every mode, and Ruby's `Math` stays native.

	Reflection keeps the Haxe names: the emitted types answer `__hx_name` with
	`"Math"`/`"Date"`, and the hxruby runtime (`runtime/hxruby/core.rb`) maps
	those names back to the constants for `Type.resolveClass`.

	The same load-path rule applies to every other root type whose file would
	have the name of a Ruby standard library feature (`uri.rb`, `set.rb`,
	`json.rb`): `outputFileName` gives those files an `hx_` prefix.

	`refuseGeneratedPath` and `refuseSecondArtifact` protect the files that are
	not type files: the ones that the compiler writes itself (`hx_loader.rb`,
	`run.rb`, the hxruby runtime, Rails initializers) and Rails artifacts such
	as ERB templates. `RubyCompiler` calls them for the complete write plan.

	`claim` is the per-output allocator for types: each Ruby file and each Ruby
	constant belongs to one Haxe type. Two types that map to one of them
	(`Foo_Bar` and `FooBar`, or `A_B` and `AB`) stop the build; before this
	check the second file silently replaced the first.

	Classes that the Rails-native layout writes under `app/` (models,
	controllers, mailers, jobs, channels) claim their file and constant too.
	`RailsArtifactNamespace` derives both from the packages below the artifact
	root, so `controllers.PostsController` and
	`controllers.admin.PostsController` own different files; two classes that
	still share one (`a.models.Post` and `b.models.Post`) stop the build.
**/
class RubyOutputLayout {
	static inline final HAXE_DATE_CONSTANT = "HxDate";
	static inline final HAXE_DATE_FILE = "hx_date";
	static inline final HAXE_MATH_CONSTANT = "HxMath";
	static inline final HAXE_MATH_FILE = "hx_math";

	/**
		Features that `require "<name>"` loads from Ruby's standard library or
		default gems. The generated output directory is first on `$LOAD_PATH`, so
		a root file with one of these names would be loaded in their place.
	**/
	static final RUBY_STDLIB_FEATURES = [
		"abbrev",
		"base64",
		"benchmark",
		"bigdecimal",
		"bundler",
		"cgi",
		"coverage",
		"csv",
		"date",
		"debug",
		"delegate",
		"digest",
		"drb",
		"english",
		"erb",
		"etc",
		"expect",
		"fcntl",
		"fiddle",
		"fileutils",
		"find",
		"forwardable",
		"getoptlong",
		"ipaddr",
		"irb",
		"json",
		"logger",
		"matrix",
		"minitest",
		"monitor",
		"net",
		"nkf",
		"objspace",
		"observer",
		"open3",
		"openssl",
		"optparse",
		"ostruct",
		"pathname",
		"pp",
		"prettyprint",
		"prime",
		"pstore",
		"psych",
		"pty",
		"racc",
		"rake",
		"rbconfig",
		"rdoc",
		"readline",
		"reline",
		"resolv",
		"rinda",
		"ripper",
		"rubygems",
		"securerandom",
		"set",
		"shellwords",
		"singleton",
		"socket",
		"stringio",
		"strscan",
		"syslog",
		"tempfile",
		"thread",
		"time",
		"timeout",
		"tmpdir",
		"tsort",
		"un",
		"uri",
		"weakref",
		"yaml",
		"zlib"
	];

	#if (macro || reflaxe_runtime)
	static var claimedPaths:Map<String, String> = [];
	static var claimedConstants:Map<String, String> = [];

	/**
		While true, `claim` records nothing. Rails mode sets it while a Haxe std
		candidate compiles: most candidates are never written, so they must not
		block an application type with the same Ruby constant. `RailsStdSupport`
		claims the candidates that it keeps.
	**/
	public static var claimsSuspended:Bool = false;

	/** Forgets every claim; the compiler calls this at the start of each build. **/
	public static function reset():Void {
		claimedPaths = [];
		claimedConstants = [];
		claimsSuspended = false;
	}

	/**
		Records that Haxe type `typeName` owns Ruby file `path` and constant
		`constantPath`, and stops the build when another type already owns one.
		Returns nothing: a type that passes may write its file. `wayOut` replaces
		the default advice when `@:native` does not change the identity, as for
		Rails-native classes.
	**/
	public static function claim(path:String, constantPath:String, typeName:String, pos:Position, ?wayOut:String):Void {
		if (claimsSuspended) {
			return;
		}
		wayOut = wayOut ?? "Rename one of them, or give one a different Ruby name with @:native(\"...\").";
		var fileOwner = claimedPaths.get(path);
		if (fileOwner != null && fileOwner != typeName) {
			Context.error("Types `" + fileOwner + "` and `" + typeName + "` both compile to the Ruby file `" + path + "`. " + wayOut, pos);
		}
		var constantOwner = claimedConstants.get(constantPath);
		if (constantOwner != null && constantOwner != typeName) {
			Context.error("Types `"
				+ constantOwner
				+ "` and `"
				+ typeName
				+ "` both compile to the Ruby constant `"
				+ constantPath
				+ "`. "
				+ wayOut, pos);
		}
		claimedPaths.set(path, typeName);
		claimedConstants.set(constantPath, typeName);
	}

	/**
		Stops the build when the Ruby file of Haxe type `owner` is a file that
		the compiler writes itself. The output boundary calls this for each such
		file, before the first write. Before this check the file of the type was
		replaced without a message.
	**/
	public static function refuseGeneratedPath(path:String, owner:String, pos:Position):Void {
		Context.error(RailsDiagnosticCodes.tag(RailsDiagnosticCodes.OUTPUT_PATH_COLLISION)
			+ "Type `"
			+ owner
			+ "` compiles to the Ruby file `"
			+ path
			+ "`, but the compiler writes "
			+ generatedRole(path)
			+ " to that file. Rename the type, or give it a different Ruby name with @:native(\"...\").",
			pos);
	}

	/**
		Stops the build when two Rails artifacts write different text to `path`,
		for example two `@:railsTemplate` classes with one template path. Before
		this check only one of them reached the disk. `first` and `second` are
		the manifest sources (`@:railsTemplate views.Show`), or null.
	**/
	public static function refuseSecondArtifact(path:String, first:Null<String>, second:Null<String>, pos:Position):Void {
		Context.error(RailsDiagnosticCodes.tag(RailsDiagnosticCodes.OUTPUT_PATH_COLLISION)
			+ (second == null ? "The compiler" : "`" + second + "`")
			+ " writes `"
			+ path
			+ "`, but "
			+ (first == null ? "the compiler" : "`" + first + "`")
			+ " already writes that file, so one of the two would be lost. Give one of them another path.",
			pos);
	}

	/** Says what the compiler writes to `path`, a file without a Haxe type. **/
	static function generatedRole(path:String):String {
		if (path == RubyStaticInitOrder.LOADER_FILE) {
			return "the loader of the generated files";
		}
		if (path == RubyStaticInitOrder.RUNNER_FILE) {
			return "the runner that calls Main.main";
		}
		if (StringTools.startsWith(path, "config/initializers/")) {
			return "a Rails initializer";
		}
		return StringTools.startsWith(path, "hxruby/") || path.indexOf("/hxruby/") != -1 ? "the hxruby runtime" : "a generated Rails file";
	}
	#end

	/**
		Returns the first lines of the loader (or of a Rails `run.rb`): the
		generated-file comment, the load path line, and `require` of each gem
		or Ruby library. Generated files load each other with
		`require_relative` and do not need the load path line; it lets other
		code `require` a file of the output by its feature name, which default
		output keeps for all of 1.x. `onLoadPath` is false for a
		rooted output (`-D reflaxe_ruby_namespace_root`): a library must not
		put generically named files (`std.rb`, `type.rb`) in front of the
		host's own features, or of another output's.
	**/
	public static function runnerPrelude(requires:Array<String>, quote:String->String, onLoadPath:Bool):Array<String> {
		var lines = ["# Generated by reflaxe.ruby"];
		if (onLoadPath) {
			lines.push("$LOAD_PATH.unshift(__dir__)");
		}
		for (value in requires) {
			lines.push("require " + quote(value));
		}
		return lines;
	}

	public static function ownedClassConstant(pack:Array<String>, typeName:String):String {
		return classConstantOverride(pack, typeName) ?? RubyNaming.toConstantName(typeName);
	}

	public static function classConstantOverride(pack:Array<String>, typeName:String):Null<String> {
		if (isHaxeMath(pack, typeName)) {
			return HAXE_MATH_CONSTANT;
		}
		return isHaxeDate(pack, typeName) ? HAXE_DATE_CONSTANT : null;
	}

	public static function outputFileName(pack:Array<String>, typeName:String):String {
		if (isHaxeDate(pack, typeName)) {
			return HAXE_DATE_FILE;
		}
		if (isHaxeMath(pack, typeName)) {
			return HAXE_MATH_FILE;
		}
		var name = RubyNaming.fileName(typeName);
		return (pack == null || pack.length == 0) && RUBY_STDLIB_FEATURES.indexOf(name) != -1 ? "hx_" + name : name;
	}

	static function isHaxeMath(pack:Array<String>, typeName:String):Bool {
		// Only the package-less Haxe std type is renamed: it is the one that
		// would reopen Ruby's core `Math`.
		return (pack == null || pack.length == 0) && typeName == "Math";
	}

	static function isHaxeDate(pack:Array<String>, typeName:String):Bool {
		// Only the package-less Haxe std type is renamed. `ruby.Date` has package
		// `ruby`, remains an extern over native `Date`, and owns `require "date"`.
		return (pack == null || pack.length == 0) && typeName == "Date";
	}
}
