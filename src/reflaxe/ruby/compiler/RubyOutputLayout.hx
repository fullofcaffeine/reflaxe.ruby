package reflaxe.ruby.compiler;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Expr.Position;
#end
import reflaxe.ruby.naming.RubyNaming;

/**
	Centralizes Ruby output identities that cannot follow the default naming rules.

	The compiler must use the same override when it declares an owned type,
	references that type, and chooses its output filename. Keeping those decisions
	here prevents a collision fix from changing only one call site and emitting a
	constant whose references or feature path no longer agree.

	Most types still delegate directly to `RubyNaming`. The one current exception
	is Haxe's portable root `Date`: emitting it as Ruby `Date` in `date.rb` would
	conflict with the native `ruby.Date` facade. Because generated output is on
	`$LOAD_PATH`, `require "date"` could load that generated file instead of Ruby's
	date library, and both APIs would also compete for the same `Date` constant.
	Using `HxDate` in `hx_date.rb` keeps the portable and native contracts distinct
	while preserving the established load-path-first behavior that permits
	intentional generated or app-local feature implementations.

	The same load-path rule applies to every other root type whose file would
	have the name of a Ruby standard library feature (`uri.rb`, `set.rb`,
	`json.rb`): `outputFileName` gives those files an `hx_` prefix.

	`claimGenerated` protects the files that the compiler writes at the output
	root without a Haxe type (`hx_loader.rb`, `run.rb`).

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
	static inline final RAILS_MATH_CONSTANT = "HxMath";
	static inline final RAILS_MATH_FILE = "hx_math";

	/**
		True for a Rails-mode build. A plain Ruby compile writes Haxe `Math` as
		a reopening of Ruby's `Math` module. Inside a Rails process that would
		change `Math.sqrt`, `Math.log` and the other shared names for every gem,
		so Rails output names the Haxe type `HxMath` instead, in the same way
		that Haxe `Date` is always `HxDate`.
	**/
	static var railsMode:Bool = false;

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
	static var claimedPositions:Map<String, Position> = [];

	/**
		While true, `claim` records nothing. Rails mode sets it while a Haxe std
		candidate compiles: most candidates are never written, so they must not
		block an application type with the same Ruby constant. `RailsStdSupport`
		claims the candidates that it keeps.
	**/
	public static var claimsSuspended:Bool = false;

	/** Forgets every claim; the compiler calls this at the start of each build. **/
	public static function reset(rails:Bool = false):Void {
		railsMode = rails;
		claimedPaths = [];
		claimedConstants = [];
		claimedPositions = [];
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
		claimedPositions.set(path, pos);
	}

	/**
		Stops the build when a Haxe type owns `path`, a file that the compiler
		writes itself (`role` says what it is). The loader and `run.rb` are
		written when the build ends, after every type has claimed its file, so
		one check there sees all of them. Before this check the generated file
		silently replaced the file of the type.
	**/
	public static function claimGenerated(path:String, role:String):Void {
		var owner = claimedPaths.get(path);
		if (owner != null) {
			Context.error("Type `"
				+ owner
				+ "` compiles to the Ruby file `"
				+ path
				+ "`, but the compiler writes "
				+ role
				+ " to that file. Rename the type, or give it a different Ruby name with @:native(\"...\").",
				claimedPositions.get(path));
		}
	}
	#end

	public static function runnerPrelude(requires:Array<String>, quote:String->String):Array<String> {
		var lines = ["# Generated by reflaxe.ruby", "$LOAD_PATH.unshift(__dir__)"];
		for (value in requires) {
			lines.push("require " + quote(value));
		}
		return lines;
	}

	public static function ownedClassConstant(pack:Array<String>, typeName:String):String {
		return classConstantOverride(pack, typeName) ?? RubyNaming.toConstantName(typeName);
	}

	public static function classConstantOverride(pack:Array<String>, typeName:String):Null<String> {
		if (isRailsMath(pack, typeName)) {
			return RAILS_MATH_CONSTANT;
		}
		return isHaxeDate(pack, typeName) ? HAXE_DATE_CONSTANT : null;
	}

	public static function outputFileName(pack:Array<String>, typeName:String):String {
		if (isHaxeDate(pack, typeName)) {
			return HAXE_DATE_FILE;
		}
		if (isRailsMath(pack, typeName)) {
			return RAILS_MATH_FILE;
		}
		var name = RubyNaming.fileName(typeName);
		return (pack == null || pack.length == 0) && RUBY_STDLIB_FEATURES.indexOf(name) != -1 ? "hx_" + name : name;
	}

	static function isRailsMath(pack:Array<String>, typeName:String):Bool {
		return railsMode && (pack == null || pack.length == 0) && typeName == "Math";
	}

	static function isHaxeDate(pack:Array<String>, typeName:String):Bool {
		// Only the package-less Haxe std type is renamed. `ruby.Date` has package
		// `ruby`, remains an extern over native `Date`, and owns `require "date"`.
		return (pack == null || pack.length == 0) && typeName == "Date";
	}
}
