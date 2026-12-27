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

	/**
		Files of the standard library and bundled gems of Ruby 3.3 and 3.4 that a
		generated file can also be, by directory (`""` is the root). A root name of
		`RUBY_STDLIB_FEATURES` is not repeated, because `outputFileName` avoids it.

		A packaged type keeps such a path for all of 1.x: `net.Http` is written to
		`net/http.rb`, and Ruby code can require it by that name. `hidesLibraryFile`
		finds it, and the loader then puts the output directory last on the load
		path, not first. The files of tools (irb, rdoc, bundler) are not listed.
	**/
	static final RUBY_LIBRARY_FILES = ["" => "continuation date_core kconv mutex_m optionparser rexml",
		"bigdecimal" => "jacobian ludcmp math math/erf math/gamma newton util",
		"cgi" => "cookie core escape html session session/pstore util",
		"csv" => "core_ext/array core_ext/string fields_converter input_record_separator parser row table version writer",
		"digest" => "bubblebabble loader md5 rmd160 sha1 sha2 sha2/loader version",
		"drb" => "acl drb eq extserv extservm gw invokemethod observer ssl timeridconv unix version weakidconv",
		"erb" => "compiler def_method escape util version",
		"fiddle" => "closure cparser ffi_backend function import pack struct types value version",
		"forwardable" => "impl",
		"io" => "console console/size nonblock wait",
		"json" => "add/bigdecimal add/complex add/core add/date add/date_time add/exception add/ostruct add/range add/rational add/regexp " +
		"add/set add/struct add/symbol add/time common ext ext/generator ext/generator/state ext/parser generic_object version",
		"logger" => "errors formatter log_device period severity version",
		"matrix" => "eigenvalue_decomposition lup_decomposition version",
		"minitest" => "assertions autorun benchmark bisect complete compress error_on_warning expectations find_minimal_combination hell " +
		"manual_plugins mock parallel path_expander pride pride_plugin server server_plugin spec sprint sprint_plugin test " + "test_task unit",
		"net" => "ftp http http/backward http/exceptions http/generic_request http/header http/proxy_delta http/request http/requests "
		+ "http/response http/responses http/status https imap imap/authenticators imap/command_data imap/config "
		+ "imap/config/attr_accessors imap/config/attr_inheritance imap/config/attr_type_coercion "
		+ "imap/config/attr_version_defaults imap/connection_state imap/data_encoding imap/data_lite "
		+ "imap/deprecated_client_options imap/errors imap/esearch_result imap/fetch_data imap/flags imap/response_data "
		+ "imap/response_parser imap/response_parser/parser_utils imap/response_reader imap/sasl imap/sasl/anonymous_authenticator "
		+ "imap/sasl/authentication_exchange imap/sasl/authenticators imap/sasl/client_adapter imap/sasl/cram_md5_authenticator "
		+ "imap/sasl/digest_md5_authenticator imap/sasl/external_authenticator imap/sasl/gs2_header imap/sasl/login_authenticator "
		+ "imap/sasl/oauthbearer_authenticator imap/sasl/plain_authenticator imap/sasl/protocol_adapters imap/sasl/scram_algorithm "
		+ "imap/sasl/scram_authenticator imap/sasl/stringprep imap/sasl/xoauth2_authenticator imap/sasl_adapter imap/search_result "
		+ "imap/sequence_set imap/stringprep imap/stringprep/nameprep imap/stringprep/saslprep imap/stringprep/saslprep_tables "
		+ "imap/stringprep/tables imap/stringprep/trace imap/uidplus_data imap/utils imap/vanished_data pop protocol smtp "
		+ "smtp/auth_cram_md5 smtp/auth_login smtp/auth_plain smtp/auth_xoauth2 smtp/authenticator",
		"objspace" => "trace",
		"open3" => "version",
		"openssl" => "asn1 bn buffering cipher digest hmac marshal pkcs5 pkey ssl version x509",
		"optparse" => "ac date kwargs shellwords time uri version",
		"psych" => "class_loader coder core_ext exception handler handlers/document_stream handlers/recorder json/ruby_events json/stream "
		+ "json/tree_builder json/yaml_events nodes nodes/alias nodes/document nodes/mapping nodes/node nodes/scalar "
		+ "nodes/sequence nodes/stream omap parser scalar_scanner set stream streaming syntax_error tree_builder versions visitors "
		+ "visitors/depth_first visitors/emitter visitors/json_tree visitors/to_ruby visitors/visitor visitors/yaml_tree y",
		"racc" => "compat debugflags exception grammar grammarfileparser info iset logfilegenerator parser parserfilegenerator sourcetext " +
		"state statetransitiontable static",
		"rake" => "application backtrace clean cloneable cpu_counter default_loader dsl_definition early_time ext/core ext/string "
		+ "file_creation_task file_list file_task file_utils file_utils_ext invocation_chain invocation_exception_mixin late_time "
		+ "linked_list loaders/makefile multi_task name_space options packagetask phony private_reader promise pseudo_status "
		+ "rake_module rake_test_loader rule_recursion_overflow_error scope task task_argument_error task_arguments task_manager "
		+ "tasklib testtask thread_history_display thread_pool trace_output version win32",
		"random" => "formatter",
		"rbconfig" => "sizeof",
		"rexml" => "attlistdecl attribute cdata child comment doctype document dtd/attlistdecl dtd/dtd dtd/elementdecl dtd/entitydecl "
		+ "dtd/notationdecl element encoding entity formatters/default formatters/pretty formatters/transitive functions "
		+ "instruction light/node namespace node output parent parseexception parsers/baseparser parsers/lightparser "
		+ "parsers/pullparser parsers/sax2parser parsers/streamparser parsers/treeparser parsers/ultralightparser "
		+ "parsers/xpathparser quickpath rexml sax2listener security source streamlistener text undefinednamespaceexception "
		+ "validation/relaxng validation/validation validation/validationexception xmldecl xmltokens xpath xpath_parser",
		"rinda" => "rinda ring tuplespace",
		"ripper" => "core filter lexer sexp",
		"set" => "sorted_set",
		"strscan" => "strscan",
		"syslog" => "logger",
		"test" => "unit unit/assertions unit/attribute unit/autorunner unit/collector unit/collector/descendant unit/collector/dir "
		+ "unit/collector/load unit/collector/objectspace unit/collector/xml unit/color unit/data unit/diff unit/error "
		+ "unit/failure unit/fixture unit/notification unit/omission unit/pending unit/priority unit/runner/console "
		+ "unit/runner/emacs unit/runner/xml unit/testcase unit/testresult unit/testsuite unit/ui/console/outputlevel "
		+ "unit/ui/console/testrunner unit/ui/emacs/testrunner unit/ui/testrunner unit/ui/testrunnermediator "
		+ "unit/ui/testrunnerutilities unit/ui/xml/testrunner unit/util/backtracefilter unit/util/observable unit/util/output "
		+ "unit/util/procwrapper unit/version unit/warning",
		"uri" => "common file ftp generic http https ldap ldaps mailto rfc2396_parser rfc3986_parser version ws wss",
		"yaml" => "dbm store"
	];

	#if (macro || reflaxe_runtime)
	static var claimedPaths:Map<String, String> = [];
	static var claimedConstants:Map<String, String> = [];

	/** The Ruby constant that each claimed file defines first. **/
	static var constantsByPath:Map<String, String> = [];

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
		constantsByPath = [];
		claimsSuspended = false;
	}

	/** The Ruby constant of the type in file `path`, or null when no type claimed it. **/
	public static function constantOf(path:String):Null<String> {
		return constantsByPath.get(path);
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
		constantsByPath.set(path, constantPath);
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

	/** The first of the output files `paths` that Ruby code would load in place of a file of Ruby's own libraries, or null. **/
	static function hidesLibraryFile(paths:Array<String>):Null<String> {
		return Lambda.find(paths, path -> {
			var slash = path.indexOf("/");
			var names = RUBY_LIBRARY_FILES.get(slash == -1 ? "" : path.substr(0, slash));
			names != null
			&& names.split(" ").contains(path.substring(slash + 1, path.length - 3));
		});
	}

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

		The directory goes first on the load path. When one of the output files
		`paths` has the name of a Ruby library file (`net/http.rb`), it goes last,
		so `require "net/http"` in the runtime, in a gem, or in the host still
		loads Ruby's library.
	**/
	public static function runnerPrelude(requires:Array<String>, quote:String->String, onLoadPath:Bool, paths:Array<String>):Array<String> {
		var lines = ["# Generated by reflaxe.ruby"];
		if (onLoadPath) {
			var hidden = hidesLibraryFile(paths);
			if (hidden != null) {
				lines.push("# Ruby has a library file named " + hidden + " too. This directory is last on the load path, so `require` finds Ruby's file.");
			}
			lines.push(hidden == null ? "$LOAD_PATH.unshift(__dir__)" : "$LOAD_PATH.push(__dir__)");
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
