package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Expr.Position;
import haxe.macro.Type.ClassType;
import haxe.macro.Type.ModuleType;
import reflaxe.output.DataAndFileInfo;
import reflaxe.output.StringOrBytes;
import reflaxe.ruby.RequireRegistry;
import reflaxe.ruby.compiler.RubyOutputLayout;
import reflaxe.ruby.compiler.RubyStaticInitOrder;

/** What one compiled std file asks of the build when it stays in the output. **/
typedef RailsStdFileNeeds = {
	final core:Bool;
	final dataDefine:Bool;
	final hxException:Bool;
	final requires:RequireRegistry;
}

/** The result of `RailsStdSupport.resolve`. **/
typedef RailsStdPlan = {
	/** Std files to write, in load order, relative to the output root. **/
	final kept:Array<String>;

	/** Runtime needs of the kept files, to merge into the build. **/
	final needs:RailsStdFileNeeds;

	/** True when a generated view calls an `HXRuby` helper; see `initializer`. **/
	final viewsUseRuntime:Bool;

	/** True when a Ruby file that is no view names `HXRuby` and does not require it; see `loadsRuntime`. **/
	final filesUseRuntime:Bool;

	/** The printed files to write: every non-candidate and the kept candidates. **/
	final outputs:Array<DataAndFileInfo<StringOrBytes>>;
}

private typedef StdCandidate = {
	final constants:Array<{constantPath:String, typeName:String}>;
	var core:Bool;
	var dataDefine:Bool;
	var hxException:Bool;
	final requires:RequireRegistry;
}

/**
	A std type that Rails mode has not compiled yet.

	`slot` is the index that the file of the type would have in the printed
	class list (or enum list, when `isEnum`) if the type were compiled in its
	turn, and `order` counts the deferred types. `resolve` uses both to put a
	late file in that same place.
**/
private typedef DeferredStdType = {
	final constantPath:String;
	final module:ModuleType;
	final isEnum:Bool;
	final slot:Int;
	final order:Int;
}

/**
	Decides which compiled Haxe std types a Rails-mode compile writes.

	A plain Ruby compile writes every std type that Haxe kept. A Rails
	application should not carry that whole graph, and most Rails output lowers
	std calls to native Ruby or `HXRuby` helpers. So Rails mode treats each
	std type as a candidate, and this module keeps only the candidates that the
	final output refers to by Ruby constant, directly or through another kept
	candidate. Before this boundary existed, Rails mode dropped all std types
	and code such as `new haxe.ds.List()` failed at runtime with
	`uninitialized constant`.

	A candidate is not compiled in its turn. The compiler records it with
	`defer`, and `resolve` compiles it only when a file that will be written
	spells one of its constants. The todo app has 61 candidates and needs none
	of them, so compiling all of them first was the largest avoidable cost of a
	Rails-mode generation (`-D reflaxe_ruby_stats` prints the counts).
	The written set is the same as an in-turn compile of every candidate
	gave: the walk starts from the same application text, and each candidate
	that it reaches compiles to the same text. Candidates compile in isolation
	(see `isolate` and `RubyCompiler.compileRailsStdType`), and the compiler
	keeps no state from one class that changes the text of another, so the
	compile order does not matter. One visible difference remains: a compile
	error or warning in a std type that the application never reaches is no
	longer reported.

	References are found in the printed Ruby and in the code tags of generated
	ERB, not in `TypedExpr`. Std shells and Rails artifacts still contain raw
	Ruby text, so the printed text is the only place where every reference is
	visible. The walk therefore runs at the output boundary, on the text that
	is about to be written. The scan does not interpret string literals: a
	literal that spells a std constant keeps one unneeded file. Skipping
	literals would need a full Ruby lexer, and a lexer mistake would hide a
	reference.

	No-reopen rule: a kept std file must never reopen a constant that Ruby, its
	standard library, or Rails already defines, because the file loads into
	the whole Rails process. This rule is also what makes an unneeded file
	harmless. Of the std types, only `Math` and `Date` share a Ruby name.
	`RubyOutputLayout` names them `HxMath` and `HxDate` in every mode,
	so native `Math` and `Date` text in the output matches no candidate. A std
	type under the `ruby` or `rails` package adds a nested constant to that
	module and redefines nothing. `test:rails-std-support` checks native `Math`
	and `Date` after the std files load. A new std type with a top-level Ruby
	name needs the same check.

	Kept files go to a directory that Zeitwerk ignores, and one generated
	initializer requires them in order. They cannot be autoloaded: nested
	types reopen their own parent class, load order matters, and file names
	follow Haxe modules instead of Zeitwerk constant paths.

	Types under `reflaxe.*` belong to the compiler and are never written. A
	reference to one is a compile error.
**/
class RailsStdSupport {
	public static inline final INITIALIZER_PATH = "config/initializers/railshx_haxe_std.rb";

	// `runtime/hxruby/maps.rb` defines these for grouped ActiveRecord counts.
	static final ACTIVE_RECORD_MAP_CONSTANTS = ["Haxe::Ds::StringMap", "Haxe::Ds::IntMap", "Haxe::IMap"];

	static final STD_ROOT_TYPES = [
		"Any",
		"Bool",
		"Class",
		"Dynamic",
		"EReg",
		"Enum",
		"EnumValue",
		"Float",
		"IMap",
		"Int",
		"IntIterator",
		"Iterable",
		"Iterator",
		"KeyValueIterable",
		"KeyValueIterator",
		"Map",
		"Math",
		"Null",
		"StringBuf",
		"StringTools",
		"Std",
		"Sys",
		"Date",
		"DateTools",
		"Lambda",
		"Type",
		"UInt",
		"UnicodeString",
		"ValueType",
		"Void",
		"Xml"
	];

	/**
		What follows `Type` in the Ruby text of `Type.typeof(x)` and of the
		function value `Type.typeof`. `HXRuby.typeof` gives a `ValueType` that no
		generated text has to name, so the use of the method counts as a
		reference to that enum. The body of `Type.typeof` itself does not count:
		the file of `Type` holds every method, and an application that calls only
		`Type.getClassName` needs no `ValueType`. `HXRuby.typeof` is the one
		runtime helper that fails without a std type. The others test first that
		the constant exists, or raise `HxException`, which the compiler adds to
		the runtime files.
	**/
	static final TYPEOF_USE = ~/^\.(typeof|method\(:typeof\))($|[^A-Za-z0-9_?!=])/;

	static inline final TYPEOF_USE_LENGTH = 18;

	/** True while a candidate compiles, so the compiler does not isolate it twice. **/
	public var isolating(default, null):Bool = false;

	var candidates:Map<String, StdCandidate> = [];
	var compilerInternal:Map<String, String> = [];
	// Ruby constant to the `rails.*` class that Rails mode did not write.
	var droppedFacades:Map<String, {typeName:String, pos:Position}> = [];

	// Deferred types by output file, in the order Reflaxe offered them. Types
	// of one module share a file, and that file is kept or dropped as a whole.
	var deferredByPath:Map<String, Array<DeferredStdType>> = [];
	// Ruby constant to the files whose deferred types would define it.
	var deferredByConstant:Map<String, Array<String>> = [];
	var deferredCount = 0;
	var compiledCount = 0;
	var sharedConstantCount = 0;

	public function new() {}

	/** Starts a build. The tables hold typed nodes and names of one compile only. **/
	public function reset():Void {
		isolating = false;
		candidates = [];
		compilerInternal = [];
		droppedFacades = [];
		deferredByPath = [];
		deferredByConstant = [];
		deferredCount = compiledCount = sharedConstantCount = 0;
	}

	/**
		Records a candidate instead of compiling it. `path` and `constantPath`
		must be the values that `register` gets when the type is compiled.
	**/
	public function defer(path:String, constantPath:String, module:ModuleType, isEnum:Bool, slot:Int):Void {
		var types = deferredByPath.get(path);
		if (types == null) {
			deferredByPath.set(path, types = []);
		}
		types.push({
			constantPath: constantPath,
			module: module,
			isEnum: isEnum,
			slot: slot,
			order: deferredCount++
		});
		var paths = deferredByConstant.get(constantPath);
		if (paths == null) {
			deferredByConstant.set(constantPath, [path]);
		} else if (paths.indexOf(path) == -1) {
			// Two files would define one constant. All of them are compiled when
			// the constant is used, and the last one to register owns it.
			paths.push(path);
			sharedConstantCount++;
		}
	}

	/** The `-D reflaxe_ruby_stats` line; call it after `resolve`. **/
	public function statsLine(plan:RailsStdPlan):String {
		return
			'[reflaxe.ruby stats] Rails std candidates: $deferredCount deferred, $compiledCount compiled, ${plan.kept.length} files kept, $sharedConstantCount constants with two files; ${plan.outputs.length} class and enum outputs written';
	}

	/** True for Haxe std, `sys`, and the RubyHx/RailsHx std facade packages. **/
	public static function isStdRubyType(pack:Array<String>, typeName:String):Bool {
		if (pack != null && pack.length > 0) {
			if (["_Any", "_EnumValue", "_UInt", "_UnicodeString", "_Xml"].indexOf(pack[0]) != -1) {
				return true;
			}
			return pack[0] == "haxe" || pack[0] == "sys" || pack[0] == "ruby" || pack[0] == "rails";
		}
		return STD_ROOT_TYPES.indexOf(typeName) != -1;
	}

	/** True for compiler source, which a `reflaxe_runtime` build can type but Ruby cannot run. **/
	public static function isCompilerInternalType(pack:Array<String>):Bool {
		return pack != null && pack.length > 0 && pack[0] == "reflaxe";
	}

	/**
		The directory for compiled std files, relative to the vendored runtime
		root. Zeitwerk must ignore it. The legacy layout nests it in `hxruby/`
		because its autoload initializer ignores exactly that directory.
	**/
	public static function stdDir(nativeLayout:Bool):String {
		return nativeLayout ? "haxe_std" : "hxruby/haxe_std";
	}

	public static function needs(core:Bool, dataDefine:Bool, hxException:Bool, requires:RequireRegistry):RailsStdFileNeeds {
		return {
			core: core,
			dataDefine: dataDefine,
			hxException: hxException,
			requires: requires
		};
	}

	/** The hxruby runtime files a build with these needs must load before any std file. **/
	public static function runtimeFiles(core:Bool, dataDefine:Bool, hxException:Bool):Array<String> {
		var files = [];
		if (core) {
			files.push("hxruby/core.rb");
		}
		if (dataDefine) {
			files.push("hxruby/data_define.rb");
		}
		if (hxException) {
			files.push("hxruby/hx_exception.rb");
		}
		return files;
	}

	/**
		Runs one candidate compile with `isolating` set and output claims
		suspended; `resolve` claims the candidates that stay.
	**/
	public function isolate<T>(compile:() -> T):T {
		isolating = true;
		RubyOutputLayout.claimsSuspended = true;
		var result = compile();
		RubyOutputLayout.claimsSuspended = false;
		isolating = false;
		return result;
	}

	/** Records a compiled std type. Types that share a file share one candidate. **/
	public function register(path:String, constantPath:String, typeName:String, needs:RailsStdFileNeeds):Void {
		var candidate = candidates.get(path);
		if (candidate == null) {
			candidate = {
				constants: [],
				core: false,
				dataDefine: false,
				hxException: false,
				requires: new RequireRegistry()
			};
			candidates.set(path, candidate);
		}
		candidate.constants.push({constantPath: constantPath, typeName: typeName});
		candidate.core = candidate.core || needs.core;
		candidate.dataDefine = candidate.dataDefine || needs.dataDefine;
		candidate.hxException = candidate.hxException || needs.hxException;
		candidate.requires.addAll(needs.requires);
	}

	/** Records a `reflaxe.*` type that Rails mode suppressed. **/
	public function registerCompilerInternal(constantPath:String, typeName:String):Void {
		compilerInternal.set(constantPath, typeName);
	}

	/** Records a class under `rails.*` that Rails mode suppressed; see `RailsRuntimeConstants`. **/
	public function registerDroppedFacade(type:ClassType, constantPath:String, typeName:String):Void {
		if (RailsRuntimeConstants.isDroppedFacade(type, constantPath)) {
			droppedFacades.set(constantPath, {typeName: typeName, pos: type.pos});
		}
	}

	/** True when `text` spells `constant` itself, and not only a longer constant that starts with it. **/
	static function spellsWhole(text:String, constant:String):Bool {
		var index = text.indexOf(constant);
		while (index != -1) {
			var end = index + constant.length;
			if ((end >= text.length || !isIdentifierPart(text.charCodeAt(end)))
				&& !(text.substr(end, 2) == "::" && end + 2 < text.length && isUpper(text.charCodeAt(end + 2)))) {
				return true;
			}
			index = text.indexOf(constant, end);
		}
		return false;
	}

	/** True when `path` is the output file of a registered candidate. **/
	public function owns(path:String):Bool {
		return candidates.exists(path);
	}

	/**
		True when Rails mode must compile this std type as a candidate.

		Classes under `rails.*` are excluded. They are RailsHx facades that the
		compiler erases or maps to real Rails constants, and several cannot
		compile as ordinary Ruby classes (`rails.action_controller.Base`).
		Enums under `rails.*` carry runtime values, so they stay candidates.
	**/
	public function isCandidate(pack:Array<String>, typeName:String, isClass:Bool):Bool {
		return !isolating && isStdRubyType(pack, typeName) && !(isClass && pack.length > 0 && pack[0] == "rails");
	}

	/**
		Walks references from the application output into the candidates.

		`printed` holds every printed class and enum file, candidates included.
		`extraFiles` is Reflaxe's extra-file table, which carries the generated
		ERB, migrations, routes, and tests. `activeRecordMaps` says that the
		hand-written map runtime is part of this build, so its constants need no
		compiled std file. A reference to compiler source is reported as a
		compile error here.

		`realize` compiles and prints one deferred type; it returns no file for
		a type that the compiler erases. `classCount` is the number of class
		files at the start of `printed`; the enum files follow them.
	**/
	public function resolve(printed:Array<DataAndFileInfo<StringOrBytes>>, extension:String, extraFiles:Map<String, Map<Int, String>>, activeRecordMaps:Bool,
			classCount:Int, realize:ModuleType->Array<DataAndFileInfo<StringOrBytes>>):RailsStdPlan {
		var texts = new Map<String, String>();
		for (info in printed) {
			var path = outputPath(info, extension);
			switch (info.data.data()) {
				case String(text):
					texts.set(path, texts.exists(path) ? texts.get(path) + "\n" + text : text);
				case Bytes(_):
			}
		}
		var owners = new Map<String, String>();
		for (path => candidate in candidates) {
			for (constant in candidate.constants) {
				owners.set(constant.constantPath, path);
			}
		}
		// Late files, each with the index in `printed` that it goes before.
		var late:Array<{before:Int, order:Int, info:DataAndFileInfo<StringOrBytes>}> = [];
		// Compiles every deferred type whose file would define `constant`.
		function realizeOwners(constant:String):Void {
			var paths = deferredByConstant.get(constant);
			if (paths == null) {
				return;
			}
			deferredByConstant.remove(constant);
			for (path in paths) {
				var types = deferredByPath.get(path);
				if (types == null) {
					continue;
				}
				deferredByPath.remove(path);
				for (type in types) {
					compiledCount++;
					for (info in realize(type.module)) {
						late.push({before: type.isEnum ? classCount + type.slot : type.slot, order: type.order, info: info});
						switch (info.data.data()) {
							case String(text):
								var printedPath = outputPath(info, extension);
								texts.set(printedPath, texts.exists(printedPath) ? texts.get(printedPath) + "\n" + text : text);
							case Bytes(_):
						}
					}
				}
				var candidate = candidates.get(path);
				if (candidate != null) {
					for (defined in candidate.constants) {
						owners.set(defined.constantPath, path);
					}
				}
			}
		}
		var provided = activeRecordMaps ? ACTIVE_RECORD_MAP_CONSTANTS : [];
		var kept = new Map<String, Bool>();
		var viewsUseRuntime = false;
		var filesUseRuntime = false;
		var queue:Array<{path:String, text:String}> = [];
		// Sorted input keeps the diagnostics and the walk deterministic.
		for (path in sortedKeys(texts)) {
			if (!candidates.exists(path)) {
				queue.push({path: path, text: texts.get(path)});
			}
		}
		for (path in sortedKeys(extraFiles)) {
			queue.push({path: path, text: [for (chunk in extraFiles.get(path)) chunk].join("\n")});
		}
		while (queue.length > 0) {
			var file = queue.shift();
			for (constant in referencedConstants(file.path, file.text)) {
				if (constant == "HXRuby" || StringTools.endsWith(constant, "::HXRuby")) {
					if (StringTools.endsWith(file.path, ".erb")) {
						viewsUseRuntime = true;
					} else if (!candidates.exists(file.path) && file.text.indexOf("hxruby/core") == -1) {
						filesUseRuntime = true;
					}
				}
				if (provided.indexOf(constant) != -1) {
					continue;
				}
				if (compilerInternal.exists(constant)) {
					Context.error('Rails output ${file.path} refers to ${compilerInternal.get(constant)} (Ruby constant $constant), which RailsHx does not emit. '
						+
						"Types under `reflaxe.*` are compiler code and exist only while Haxe compiles. Call them from a macro, or move the logic into an application type.",
						Context.currentPos());
					continue;
				}
				var dropped = droppedFacades.get(constant);
				if (dropped != null && spellsWhole(file.text, constant)) {
					droppedFacades.remove(constant);
					RailsRuntimeConstants.reportDropped(dropped.typeName, constant, file.path, dropped.pos);
				}
				realizeOwners(constant);
				var owner = owners.get(constant);
				if (owner != null && !kept.exists(owner) && texts.exists(owner)) {
					kept.set(owner, true);
					queue.push({path: owner, text: texts.get(owner)});
				}
			}
		}
		var keptPaths = sortedKeys(kept);
		var requires = new RequireRegistry();
		var core = false;
		var dataDefine = false;
		var hxException = false;
		for (path in keptPaths) {
			var candidate = candidates.get(path);
			// A kept std type is real output, so it must not share a file or a
			// constant with an application type.
			for (constant in candidate.constants) {
				RubyOutputLayout.claim(path, constant.constantPath, constant.typeName, Context.currentPos());
			}
			core = core || candidate.core;
			dataDefine = dataDefine || candidate.dataDefine;
			hxException = hxException || candidate.hxException;
			requires.addAll(candidate.requires);
		}
		RubyStaticInitOrder.useStdTypes([
			for (path in keptPaths)
				for (constant in candidates.get(path).constants)
					constant.typeName
		]);
		var isOutput = (info:DataAndFileInfo<StringOrBytes>) -> {
			var path = outputPath(info, extension);
			!candidates.exists(path)
			|| kept.exists(path);
		};
		// A late file goes where an in-turn compile would have put it. Types of
		// one module print into one file, so their order is part of the output.
		// The types that were never needed are typed nodes of this build; a
		// compile server must not keep them reachable after it.
		deferredByPath = [];
		deferredByConstant = [];
		late.sort((a, b) -> a.order - b.order);
		var outputs:Array<DataAndFileInfo<StringOrBytes>> = [];
		for (index in 0...printed.length + 1) {
			for (entry in late) {
				if (entry.before == index && isOutput(entry.info)) {
					outputs.push(entry.info);
				}
			}
			if (index < printed.length && isOutput(printed[index])) {
				outputs.push(printed[index]);
			}
		}
		return {
			kept: keptPaths,
			needs: needs(core, dataDefine, hxException, requires),
			viewsUseRuntime: viewsUseRuntime,
			filesUseRuntime: filesUseRuntime,
			outputs: outputs
		};
	}

	/** The output path Reflaxe gives a compiled type; mirrors `OutputManager.generateFilePerModule`. **/
	public static function outputPath<T>(info:DataAndFileInfo<T>, extension:String):String {
		var name = info.overrideFileName != null ? info.overrideFileName : reflaxe.helpers.BaseTypeHelper.moduleId(info.baseType);
		return (info.overrideDirectory != null ? info.overrideDirectory + "/" : "") + name + extension;
	}

	/**
		True when the initializer must load the hxruby runtime in the Rails-native
		layout. (The legacy layout loads all of it in `hxruby_autoload.rb`.)

		A generated class requires `core.rb` itself. These files do not, and Rails
		can load each of them before any such class:

		- a view, which has no require;
		- a Haxe-authored test and a mailer preview, and any other file whose
		  text names `HXRuby` without the require. Migrations, `config/routes.rb`
		  and enum files hold no Haxe expression, so today they name none;
		- every file that throws or catches a Haxe value. It names `HxException`,
		  or calls a helper that raises one, and no class file requires
		  `hx_exception.rb`.

		`mapsInitializer` says that `hxruby_active_record_maps.rb` is written: it
		loads `core.rb` at the same time, so that file is enough for the second
		group.
	**/
	public static function loadsRuntime(plan:RailsStdPlan, hxException:Bool, mapsInitializer:Bool):Bool {
		return plan.viewsUseRuntime || hxException || (plan.filesUseRuntime && !mapsInitializer);
	}

	/**
		Renders the Rails initializer that loads the hxruby `runtime` files and
		then the kept std files, `std`.

		The alphabetical std order is the order `run.rb` uses in a plain Ruby
		compile, where parents load before their nested types. A static
		initializer that this order cannot satisfy runs after the last file
		(`RubyStaticInitOrder.stdInitCalls`): `haxe.Unserializer` creates its
		nested `DefaultResolver`, whose file reopens `Unserializer`.

		`std` is empty when only the runtime is needed; see `loadsRuntime`.
		`viewsOnly` selects the comment that says who needs it.
	**/
	public static function initializer(root:String, runtime:Array<String>, std:Array<String>, viewsOnly:Bool, quote:String->String):String {
		var lines = std.length == 0 && !viewsOnly ? [
			"# Generated by reflaxe.ruby",
			"# Generated files use these Haxe runtime helpers and do not all require them.",
			"# The files here are not Zeitwerk-named, so they load before the application.",
			"["
		] : std.length == 0 ? [
			"# Generated by reflaxe.ruby",
			"# Generated views call these Haxe runtime helpers. A view cannot require a",
			"# file, and these files are not Zeitwerk-named, so they load here.",
			"["
		] : [
			"# Generated by reflaxe.ruby",
			"# Haxe std types that this application uses at runtime, compiled to Ruby.",
			"# They load here, in order, because they are not Zeitwerk-named. They define",
			"# only their own constants and leave Ruby and Rails constants untouched.",
			"railshx_haxe_std_root = Rails.root.join(" + quote(root) + ")",
			"Rails.autoloaders.main.ignore(railshx_haxe_std_root) if defined?(Rails.autoloaders)",
			"["
			];
		for (path in runtime.concat(std)) {
			lines.push("  " + quote(path) + ",");
		}
		lines.push("].each { |path| require Rails.root.join(path).to_s }");
		if (std.length > 0) {
			lines = lines.concat(RubyStaticInitOrder.stdInitCalls());
		}
		lines.push("");
		return lines.join("\n");
	}

	/**
		Lists every Ruby constant path that the text of one output file spells,
		together with each leading part of that path.

		`Haxe::Ds::List::ListNode` also yields `Haxe::Ds::List`, because the file
		of a nested type reopens its parent and needs the parent loaded. Ruby
		files skip whole-line comments. ERB files contribute only their code
		tags, so page copy such as "Type" does not count. Other files hold no
		Ruby.
	**/
	public static function referencedConstants(path:String, text:String):Array<String> {
		var out:Array<String> = [];
		if (StringTools.endsWith(path, ".erb")) {
			var cursor = 0;
			while (true) {
				var open = text.indexOf("<%", cursor);
				if (open == -1) {
					break;
				}
				var close = text.indexOf("%>", open + 2);
				var end = close == -1 ? text.length : close;
				if (text.charAt(open + 2) != "#") {
					collectConstants(text.substring(open + 2, end), out);
				}
				cursor = end + 2;
			}
		} else if (StringTools.endsWith(path, ".rb")) {
			for (line in text.split("\n")) {
				if (!StringTools.startsWith(StringTools.ltrim(line), "#")) {
					collectConstants(line, out);
				}
			}
		}
		return out;
	}

	static function collectConstants(code:String, out:Array<String>):Void {
		var index = 0;
		var length = code.length;
		while (index < length) {
			var char = code.charCodeAt(index);
			if (!isUpper(char) || (index > 0 && isNamePart(code.charCodeAt(index - 1)))) {
				index++;
				continue;
			}
			var path = "";
			while (true) {
				var start = index;
				while (index < length && isIdentifierPart(code.charCodeAt(index))) {
					index++;
				}
				path = path == "" ? code.substring(start, index) : path + "::" + code.substring(start, index);
				if (out.indexOf(path) == -1) {
					out.push(path);
				}
				if (index + 2 < length && code.substr(index, 2) == "::" && isUpper(code.charCodeAt(index + 2))) {
					index += 2;
				} else {
					break;
				}
			}
			if (path == "Type" && out.indexOf("ValueType") == -1 && TYPEOF_USE.match(code.substr(index, TYPEOF_USE_LENGTH))) {
				out.push("ValueType");
			}
		}
	}

	static inline function isUpper(char:Int):Bool {
		return char >= "A".code && char <= "Z".code;
	}

	static inline function isIdentifierPart(char:Int):Bool {
		return isUpper(char) || (char >= "a".code && char <= "z".code) || (char >= "0".code && char <= "9".code) || char == "_".code;
	}

	// A capital after `@` or `$` belongs to a variable name, not a constant.
	static inline function isNamePart(char:Int):Bool {
		return isIdentifierPart(char) || char == "@".code || char == "$".code;
	}

	static function sortedKeys<T>(map:Map<String, T>):Array<String> {
		var keys = [for (key in map.keys()) key];
		keys.sort(Reflect.compare);
		return keys;
	}
}
#end
