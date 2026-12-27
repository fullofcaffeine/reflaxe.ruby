package reflaxe.ruby.compiler;

#if (macro || reflaxe_runtime)
import haxe.ds.ArraySort;
import haxe.macro.Context;
import haxe.macro.Type;
import haxe.macro.TypedExprTools;
import reflaxe.data.ClassFuncData;
import reflaxe.macros.TypeNames;
import reflaxe.ruby.RequireRegistry;
import reflaxe.ruby.ast.RubyAST.RubyRequireKind;
import reflaxe.ruby.ast.RubyAST.RubyStatement;
import reflaxe.ruby.naming.RubyMemberNames;
import reflaxe.ruby.naming.RubyNaming;
import reflaxe.ruby.rails.RailsLoadCycles;
import reflaxe.ruby.rails.RailsStdSupport;

/**
	Where `RubyCompiler` writes the static initializers of one class.

	- `Inline`: next to the accessor, at the top of the class body. This is
	  the ordinary Ruby shape and the default.
	- `AfterMethods(comment)`: at the end of the class body, because an
	  initializer calls a method or the constructor of its own class and Ruby
	  runs a class body top to bottom.
	- `Deferred(comment)`: in `def self.__hx_static_init`, which the loader
	  (`hx_loader.rb`) calls. No load order makes these initializers safe
	  while files load.
**/
enum RubyStaticInitPlacement {
	Inline;
	AfterMethods(comment:Array<String>);
	Deferred(comment:Array<String>);
}

/** One thing that an expression needs at run time, in source order. **/
private enum Dependency {
	/** The Ruby constant of a class must exist. **/
	ClassUse(type:ClassType);

	/** The Ruby constant of an enum must exist. **/
	EnumUse(type:EnumType);

	/** An object of the class is made, so a later call can run its overrides. **/
	Creation(type:ClassType);

	/** The body of `field`, which `owner` declares, can run. **/
	Call(owner:ClassType, field:ClassField, isStatic:Bool);
}

private typedef InitNode = {
	var key:String;
	var type:ClassType;
	var modulePack:Array<String>;
	var moduleName:String;

	/** True when at least one static variable has a typed initializer, or the class has an `__init__`. **/
	var hasInits:Bool;

	/** The `__init__` of the class is written (`RubyClassInit`). **/
	var hasClassInit:Bool;

	/** Haxe-authored modules that the class body includes, prepends, or extends. They are in `hierarchy` too. **/
	var mixins:Array<String>;

	/** Superclass, interfaces, mixin modules, and the class a nested type reopens: all load first. **/
	var hierarchy:Array<String>;

	/** The entry of `hierarchy` that is there only because this type is nested in that class, or null. **/
	var reopened:Null<String>;

	/** Dependencies written in the initializer expressions themselves. **/
	var direct:Array<Dependency>;

	/** Every class whose code the initializers can run, in discovery order. **/
	var reach:Array<String>;

	/**
		Rails mode: the classes that only `__init__` can run code of. They load in
		the class body, above the call, where this class exists already.
	**/
	var classInitReach:Array<String>;

	/** The instance methods that the initializers call, by static type, for `lateDispatchTargets`. **/
	var dispatched:Array<{owner:ClassType, method:String}>;

	/** Every enum that the initializers name, directly or in the code they run. **/
	var enums:Array<EnumType>;

	/** True when the initializers call a function of this class. **/
	var callsOwnCode:Bool;

	/** For each class in `reach`: the first static variable whose initializer reaches it. **/
	var reachedBy:Map<String, ClassField>;

	/** Rails mode: the classes that the static initializers always name (`RailsLoadCycles`). **/
	var certainUses:Array<RailsCertainUse>;

	var deferred:Bool;
	var deferReason:String;
}

/**
	How Rails-mode output finds files. `enumPath` gives the output path of an
	application enum, or null for a std type (std files load first, from their
	own root). `relative` gives the `require_relative` value from one output
	file to another.
**/
typedef RailsRequireLayout = {
	final enumPath:(pack:Array<String>, name:String) -> Null<String>;
	final relative:(fromFile:String, toFile:String) -> String;
}

private typedef PendingPrelude = {
	var statements:Array<RubyStatement>;
	var index:Int;

	/** The statements of the class body; a nested type is required at its top. **/
	var body:Array<RubyStatement>;

	var requires:RequireRegistry;
	var node:Null<InitNode>;
}

/**
	Gives Haxe static initialization order to pure Ruby output.

	Haxe initializes the static variables of every class before `main`, in
	dependency order: a class whose initializer reads `Other.value` is
	initialized after `Other`. Ruby runs a class body when the file loads, so
	the order of `require` decides the order of initialization, and a constant
	that is not loaded yet raises `NameError`.

	This service reads the typed initializers and gives three answers:

	1. `placement`: most classes keep plain class-level assignments. A class
	   moves its initializers only when no load order can be correct (a cycle
	   between classes, or a dependency on a class in such a cycle).
	2. `deferPrelude` / `finishPreludes`: each file requires the types that its
	   initializers name, found in the typed expression instead of guessed
	   from untyped syntax. The requires are written when the build ends,
	   because only then is the set of emitted files known.
	3. `entryFiles`: the loader `hx_loader.rb` loads the files in the order in
	   which Haxe initializes the classes and calls the deferred initializers
	   in between. Every pure Ruby build has it, so a library build without
	   `Main.main` is initialized by `require "<out>/hx_loader"`. `run.rb` is
	   the loader plus `Main.main`, and `ruby main.rb` hands over to `run.rb`.

	The order follows `sort_types` of the Haxe compiler: modules sorted by
	path, depth first, dependencies before dependents. One thing is stricter
	than Haxe: the dependency search also follows instance methods, because a
	Ruby constant must be loaded before any code can name it, where Haxe only
	needs the class to exist. A program that reads a static variable through
	an instance method before Haxe initialized it therefore sees the
	initialized value here.

	Rails mode differs, because Zeitwerk owns the load order there and the
	output has no loader:

	- An application class requires what its initializers need, like a pure
	  Ruby class. The requires name only emitted files and use the real output
	  paths (`recordOutput`), because Rails-native output spreads classes over
	  `app/models`, `app/controllers`, and the generated support root. The
	  list holds every class that the initializers can reach, not only the
	  ones they name: no loader loads the rest, and `run.rb` has no autoloader.
	- Nothing is deferred. A plain class whose initializers reach one of its
	  own subclasses is a compile error (`checkRailsLoadCycle`): Rails loads a
	  class on first use, and when the subclass loads first the initializer
	  runs before the subclass exists.
	- A compiled std type keeps the earlier untyped requires. Std files load
	  first, in one fixed order, from their own root. That order has a loader:
	  the generated initializer, and `run.rb` for a plain program. So a std
	  class whose initializers no load order can satisfy is deferred as in pure
	  Ruby output, and those two files call it (`stdInitCalls`).

	A method that is reached only through an override or an interface is not
	followed: that would change the order of a program that works. The loader
	registers the classes that such a method names with `autoload`
	(`RubyInitDispatch`).
**/
class RubyStaticInitOrder {
	static inline final DEFERRED_METHOD = "__hx_static_init";

	/** The loader. `RubyOutputLayout.refuseGeneratedPath` keeps a Haxe type from writing the same file. **/
	public static inline final LOADER_FILE = "hx_loader.rb";

	public static inline final RUNNER_FILE = "run.rb";

	/**
		Local variable of the loader file: the paths of the files that Ruby is
		requiring when the loader starts. A class file with deferred
		initializers that was required on its own is in that list, because it
		requires the loader. The check uses file paths of this output only, so
		two compiled outputs in one Ruby process do not affect each other.
	**/
	static inline final LOADING_LOCAL = "loading";

	static var moduleTypes:Array<ModuleType> = [];
	static var nodes:Null<Map<String, InitNode>> = null;
	static var initOrder:Array<InitNode> = [];
	static var summaries:Map<String, Array<Dependency>> = [];
	static var pending:Array<PendingPrelude> = [];
	static var deferredConstants:Map<String, String> = [];

	/** Classes whose file hands over to the loader in its first line (`findHandOvers`). **/
	static var handOvers:Map<String, Bool> = [];

	/** Rails mode: the output path of each emitted application class. **/
	static var outputPaths:Map<String, String> = [];

	/** Rails mode: the classes in `outputPaths` that Zeitwerk autoloads from a Rails-native path. **/
	static var autoloaded:Map<String, Bool> = [];

	/** The key of the Haxe parent for the output path of a Rails class. `run.rb` has no autoloader. **/
	static var railsParents:Map<String, String> = [];

	/** Rails mode: the calls of the deferred initializers of the std files that this build writes. **/
	static var stdCalls:Array<String> = [];

	/** The classes that some initializer makes an object of. **/
	static var created:Map<String, ClassType> = [];

	/**
		Starts a build with `types`, the module types that Reflaxe compiles.

		The plan is built from this list on first use. `Context.getAllModuleTypes`
		is not the same list: it omits classes that Reflaxe still emits.
		`compileMethod` lowers the code of an `__init__` (`RubyClassInit`).
	**/
	public static function reset(types:Array<ModuleType>, compileMethod:ClassFuncData->RubyStatement):Void {
		RubyClassInit.reset(compileMethod);
		moduleTypes = types;
		nodes = null;
		initOrder = [];
		summaries = [];
		pending = [];
		deferredConstants = [];
		handOvers = [];
		outputPaths = [];
		autoloaded = [];
		railsParents = [];
		stdCalls = [];
		created = [];
	}

	/**
		True when the body of class `owner` requires the file of `target`, a
		private interface or class of the module of `owner`.

		That file reopens `class Owner` without a superclass. Ruby raises
		"superclass mismatch" when it loads before a class line that names a
		superclass. Without a superclass the order does not matter, and the
		require stays above the class line as in earlier output.
	**/
	public static function requiredInBody(owner:ClassType, target:BaseType, pureRuby:Bool):Bool {
		return owner.superClass != null
			&& isNestedIn(owner, target)
			&& usesTypedRequires(owner, pureRuby)
			&& namesSuperclass(RubyTypeSnapshots.classOf(owner.superClass.t));
	}

	/** True when the file of `target` reopens the class `owner` to hold the private type. **/
	static function isNestedIn(owner:ClassType, target:BaseType):Bool {
		return target.pack.join(".") == owner.pack.concat(["_" + owner.name]).join(".") && RubyNaming.holderOf(target.pack) == null;
	}

	/** False for an extern without a Ruby name: the class line of a subclass does not name it. **/
	static function namesSuperclass(superclass:ClassType):Bool {
		return !superclass.isExtern || RubyMemberNames.nativeNameOf(superclass.meta) != null;
	}

	/**
		Records the output file of an application class in Rails mode. Only a
		recorded class gets typed requires, and only a recorded class is the
		target of one.

		`railsNative` marks a Rails artifact at its conventional path
		(`app/models/todo.rb`). Zeitwerk autoloads it by its constant and Rails
		code never requires such a file, so it is never the target of a require.
	**/
	public static function recordOutput(type:ClassType, path:String, railsNative:Bool):Void {
		outputPaths.set(typeKey(type.pack, type.name), path);
		if (railsNative) {
			autoloaded.set(typeKey(type.pack, type.name), true);
			if (type.superClass != null) {
				var parent = RubyTypeSnapshots.classOf(type.superClass.t);
				railsParents.set(path, typeKey(parent.pack, parent.name));
			}
		}
	}

	/** `paths` in the same order, except that the parent of a Rails class is before it. **/
	static function parentsFirst(paths:Array<String>):Array<String> {
		var waiting = [for (path in paths) path => true];
		var ordered = [];
		function add(path:String):Void {
			if (!waiting.remove(path)) {
				return;
			}
			var parent = railsParents.get(path);
			if (parent != null && outputPaths.exists(parent)) {
				add(outputPaths.get(parent));
			}
			ordered.push(path);
		}
		for (path in paths) {
			add(path);
		}
		return ordered;
	}

	/** True when `deferPrelude` writes the requires of `type` from its typed initializers. **/
	public static function usesTypedRequires(type:ClassType, pureRuby:Bool):Bool {
		return pureRuby || outputPaths.exists(typeKey(type.pack, type.name));
	}

	/**
		Says where the static initializers of `type` belong.

		`pureRuby` is false in Rails mode. Deferral then applies only to a std
		class, but an initializer that calls its own class still moves below the
		methods: that rule is about one file and is true under every loader.
	**/
	public static function placement(type:ClassType, pureRuby:Bool):RubyStaticInitPlacement {
		var node = plan(pureRuby).get(typeKey(type.pack, type.name));
		if (node == null || !node.hasInits) {
			return Inline;
		}
		if (node.deferred) {
			return Deferred([
				"Haxe static initializers, called by " + (pureRuby ? LOADER_FILE : RailsStdSupport.INITIALIZER_PATH) + ".",
				node.deferReason,
				"so they cannot run while this file loads."
			]);
		}
		return node.callsOwnCode ? AfterMethods([
			"Static initializers run after the methods above because they call into this class."
		]) : node.hasClassInit ? AfterMethods(["Static initializers. The code of `__init__` below follows them, as in Haxe."]) : Inline;
	}

	/**
		Fails the compile for a Rails-mode application class whose static
		initializers reach a class that must load after it: a subclass, or a
		class that includes it.

		Pure Ruby output defers such initializers to the loader. Rails has no
		loader: Zeitwerk loads a class on first use, and the class body runs
		then. When the subclass loads first, its class line loads this class,
		this class body runs, and the initializer names the subclass while
		Ruby is still loading it: `NameError`. The Rails answer is a value
		computed on first use, which the author must write.

		The check covers plain classes only, where every static variable
		becomes a Ruby assignment. A Rails artifact also holds compile-time
		declarations (`static final lifecycle = {...}`) that reach methods
		without running them, so its initializers are not judged here.
		`RailsLoadCycles` reports classes whose initializers always use each
		other without inheritance.
	**/
	public static function checkRailsLoadCycle(type:ClassType):Void {
		var known = plan(false);
		var node = known.get(typeKey(type.pack, type.name));
		if (node == null || !node.hasInits || !outputPaths.exists(node.key)) {
			return;
		}
		for (key in node.reach) {
			if (!needsLoaded(known.get(key), node.key, known, [])) {
				continue;
			}
			var field = node.reachedBy.get(key);
			var owner = node.key;
			Context.error("Static initializer of "
				+ owner
				+ "."
				+ (field == null ? "?" : field.name)
				+ " uses "
				+ key
				+ ", and "
				+ key
				+ " needs "
				+ owner
				+ " loaded first (it extends or includes "
				+ owner
				+ "). "
				+ 'Rails loads each class file on first use, so when $key loads first this initializer runs before $key exists. '
				+ 'Compute the value on first use instead (a static function that caches its result), or move it to a class that $key does not inherit from.',
				field == null ? type.pos : field.pos);
			return;
		}
	}

	/** True when the class line of `node` needs `target`: a superclass, an interface, or a mixin, at any depth. **/
	static function needsLoaded(node:InitNode, target:String, known:Map<String, InitNode>, seen:Array<String>):Bool {
		if (seen.indexOf(node.key) != -1) {
			return false;
		}
		seen.push(node.key);
		// A type that is only nested in `target` can load in the class body of `target`.
		return (node.hierarchy.indexOf(target) != -1 && node.reopened != target)
			|| Lambda.exists(node.hierarchy, key -> needsLoaded(known.get(key), target, known, seen));
	}

	/**
		Builds the class-body statements for initializers that are not inline.

		`assignments` are the `@name = value` statements in declaration order.
		`constantPath` is the Ruby constant of the class; a deferred class is
		recorded under it so that the loader calls the method. The code of
		`__init__` follows the assignments (`classInitStatements`).
	**/
	public static function lateStatements(type:ClassType, constantPath:String, where:RubyStaticInitPlacement,
			assignments:Array<RubyStatement>):Array<RubyStatement> {
		var classInit = classInitStatements(type);
		if (assignments.length == 0 && classInit.length == 0) {
			return [];
		}
		return switch (where) {
			case Inline:
				assignments;
			case AfterMethods(comment):
				(assignments.length == 0 ? [] : comment.map(line -> RubyComment(line))).concat(assignments).concat(classInit);
			case Deferred(comment):
				deferredConstants.set(typeKey(type.pack, type.name), constantPath);
				var call = classInit.length == 0 ? [] : [classInit.pop()];
				classInit.concat(comment.map(line -> RubyComment(line))).concat([RubySingletonMethodDecl(DEFERRED_METHOD, [], assignments.concat(call))]);
		}
	}

	/** The method for the `__init__` of `type` and then its call, or nothing. The plan of this build must exist (`placement`). **/
	public static function classInitStatements(type:ClassType):Array<RubyStatement> {
		var node = nodes?.get(typeKey(type.pack, type.name));
		return node == null || !node.hasClassInit ? [] : RubyClassInit.definition(type).concat([RubyClassInit.call()]);
	}

	/**
		Postpones the `require` lines of one class file, and says whether it did.

		In pure Ruby output the lines are written by `finishPreludes` at the
		current end of `statements`, so that a require names a file only when
		that file was emitted. `body` is the statement list of the class
		declaration, which gets the requires of nested types. Rails output does
		the same for a class with a recorded output path. For any other Rails
		class (a compiled std type) this returns false and the caller writes
		the lines at once.
	**/
	public static function deferPrelude(statements:Array<RubyStatement>, body:Array<RubyStatement>, requires:RequireRegistry, type:ClassType,
			pureRuby:Bool):Bool {
		if (!usesTypedRequires(type, pureRuby)) {
			return false;
		}
		pending.push({
			statements: statements,
			index: statements.length,
			body: body,
			requires: requires,
			node: plan(pureRuby).get(typeKey(type.pack, type.name))
		});
		return true;
	}

	/**
		Writes the postponed `require` lines now that `emittedPaths` is complete.

		A class with inline initializers requires the classes and enums that the
		initializer expressions name. A deferred class requires nothing extra:
		the loader loads what its initializers use before it calls them. Its
		file ends with a guarded `require_relative` of the loader instead, so
		that the initializers also run when the file is required on its own.

		An enum that is nested in the class itself (a private type of its
		module) is the exception. Its file reopens the class without a
		superclass, so it cannot load before the class line; the loader loads it
		after the class file, which is too late for an initializer. The class
		body therefore requires it in its first lines. That covers an enum that
		the initializers only reach through a function, too. A private interface
		or mixin of a class with a superclass is required there as well
		(`requiredInBody`).

		`prelude` prints a registry as statements and `relativePath` gives the
		`require_relative` value from one package to a type (package, target
		package, target name). `RubyCompiler` owns both, and this service must
		not depend on it. `rails` is set in Rails mode, where `finishRailsRequires`
		adds the requires from the recorded output paths instead.
	**/
	public static function finishPreludes(emittedPaths:Array<String>, prelude:RequireRegistry->Array<RubyStatement>,
			relativePath:(Array<String>, Array<String>, String) -> String, ?rails:RailsRequireLayout):Void {
		if (rails == null && pending.length > 0) {
			findHandOvers(emittedPaths);
		} else if (rails != null) {
			var plain = [for (entry in pending) if (entry.node != null) entry.node];
			RailsLoadCycles.report([for (node in plain) node.key], [for (node in plain) node.key => node.certainUses]);
		}
		for (entry in pending) {
			var node = entry.node;
			if (rails != null) {
				if (node != null) {
					finishRailsRequires(entry, node, emittedPaths, rails);
				}
			} else if (node != null) {
				var isInline = !deferredConstants.exists(node.key);
				var ownPath = rubyPath(node.type.pack, node.type.name);
				var isNested = (target:BaseType) -> ownerPath(rubyPath(target.pack, target.name), path -> emittedPaths.indexOf(path) != -1) == ownPath;
				var bodyTypes:Array<BaseType> = [for (parent in parentsInBody(node, true)) parent.type];
				if (isInline) {
					bodyTypes = bodyTypes.concat([for (used in node.enums) if (isNested(used)) used]);
				}
				requireInBody(entry, node, [
					for (used in bodyTypes)
						if (emittedPaths.indexOf(rubyPath(used.pack, used.name)) != -1) relativePath(node.type.pack, used.pack, used.name)
				]);
				for (key in node.mixins) {
					var mixin:BaseType = nodes.get(key).type;
					if (!requiredInBody(node.type, mixin, true) && emittedPaths.indexOf(rubyPath(mixin.pack, mixin.name)) != -1) {
						entry.requires.addRequireRelative(relativePath(node.type.pack, mixin.pack, mixin.name));
					}
				}
				for (dependency in (isInline ? node.direct : [])) {
					var target:Null<BaseType> = switch (dependency) {
						case ClassUse(type) | Call(type, _, true): type;
						case EnumUse(type): type;
						case Call(_, _, false) | Creation(_): null;
					}
					// A native extern has no file, so only an emitted type is required.
					if (target != null
						&& typeKey(target.pack, target.name) != node.key
						&& emittedPaths.indexOf(rubyPath(target.pack, target.name)) != -1
						&& !isNested(target)) {
						entry.requires.addRequireRelative(relativePath(node.type.pack, target.pack, target.name));
					}
				}
			}
			var statements = prelude(entry.requires);
			var handsOver = node != null && handOvers.exists(node.key);
			if (handsOver) {
				statements = handOverStatements(loaderFrom(node)).concat(statements);
			}
			for (offset in 0...statements.length) {
				entry.statements.insert(entry.index + offset, statements[offset]);
			}
			if (node != null && !handsOver && deferredConstants.exists(node.key)) {
				var loader = loaderFrom(node);
				entry.statements.push(RubyComment("Required on its own, this file loads " + LOADER_FILE + ", which calls " + DEFERRED_METHOD + "."));
				entry.statements.push(RubyComment("If the loader loads this file, the loader is on the call stack and is not required again."));
				entry.statements.push(RubyRawStatement("require_relative \""
					+ loader
					+ "\" unless caller_locations.any? { |frame| frame.absolute_path == File.expand_path(\""
					+ loader
					+ ".rb\", __dir__) }"));
			}
		}
		pending = [];
	}

	/** The `require_relative` value of the loader in the file of `node`. **/
	static function loaderFrom(node:InitNode):String {
		var depth = rubyPath(node.type.pack, node.type.name).split("/").length - 1;
		return [for (_ in 0...depth) "../"].join("") + LOADER_FILE.substr(0, LOADER_FILE.length - 3);
	}

	/** The interfaces and mixins that the class body of `node` requires (`requiredInBody`). **/
	static function parentsInBody(node:InitNode, pureRuby:Bool):Array<InitNode> {
		var known = plan(pureRuby);
		return [
			for (key in node.hierarchy)
				if (requiredInBody(node.type, known.get(key).type, pureRuby)) known.get(key)
		];
	}

	/** Writes the requires of nested files at the top of the class body. **/
	static function requireInBody(entry:PendingPrelude, node:InitNode, paths:Array<String>):Void {
		if (paths.length == 0) {
			return;
		}
		var lines = [
			RubyComment("Required here, not above: that file reopens this class, so the class line must run first.")
		].concat([for (line in paths) RubyKernelCallLowering.requireInClassBody(node.type, line)]);
		for (offset in 0...lines.length) {
			entry.body.insert(offset, lines[offset]);
		}
	}

	/**
		Finds the classes whose file, required on its own, must hand over to the
		loader before it does anything else.

		The file of a deferred class ends with a require of the loader. When
		`child.rb` starts the load and requires such a file above its class line,
		the loader runs while `Child` does not exist yet. That is a fault when the
		loader needs `Child`: its own deferred initializers, a file nested in it,
		or a class that names it. The file then starts with
		`handOverStatements`, and the loader loads it at the right position.
	**/
	static function findHandOvers(emittedPaths:Array<String>):Void {
		if (!deferredConstants.keys().hasNext()) {
			return;
		}
		var known = plan(true);
		var needs:Map<String, Bool> = [];
		// True when the lines above the class line load a deferred class.
		function needsDeferred(node:InitNode):Bool {
			var answer = needs.get(node.key);
			if (answer != null) {
				return answer;
			}
			needs.set(node.key, false);
			var targets = node.type.interfaces.map(implemented -> RubyTypeSnapshots.classOf(implemented.t));
			if (node.type.superClass != null) {
				targets.push(RubyTypeSnapshots.classOf(node.type.superClass.t));
			}
			if (!deferredConstants.exists(node.key)) {
				for (dependency in node.direct) {
					switch (dependency) {
						case ClassUse(type) | Call(type, _, true):
							targets.push(type);
						case _:
					}
				}
			}
			answer = Lambda.exists(targets, target -> {
				var key = typeKey(target.pack, target.name);
				key != node.key
				&& known.exists(key)
				&& (deferredConstants.exists(key) || needsDeferred(known.get(key)));
			});
			needs.set(node.key, answer);
			return answer;
		}
		var isEmitted = (path:String) -> emittedPaths.indexOf(path) != -1;
		for (node in known) {
			var ownPath = rubyPath(node.type.pack, node.type.name);
			if (isEmitted(ownPath)
				&& needsDeferred(node)
				&& (deferredConstants.exists(node.key)
					|| Lambda.exists(emittedPaths, path -> ownerPath(path, isEmitted) == ownPath)
					|| Lambda.exists(known, other -> other.hierarchy.contains(node.key) || other.reach.contains(node.key)))) {
				handOvers.set(node.key, true);
			}
		}
	}

	static function handOverStatements(loader:String):Array<RubyStatement> {
		return [
			RubyComment("Required on its own, this file hands over to " + LOADER_FILE + ". A file that it needs has"),
			RubyComment("deferred static initializers, and they run only when this class exists."),
			RubyRawStatement("unless caller_locations.any? { |frame| frame.absolute_path == File.expand_path(\""
				+ loader
				+ ".rb\", __dir__) }\n  require_relative \""
				+ loader
				+ "\"\n  return\nend")
		];
	}

	/**
		Adds the requires of one Rails-mode application class.

		The superclass and the interfaces come first: the class line names
		them. Then every emitted application class that the initializers can
		reach, and every emitted application enum that they name. A target
		without a recorded path has no file (an extern, a suppressed support
		class, a template) or is a std type, and gets no require. Neither does
		a Rails-native artifact, which Zeitwerk autoloads. An enum that
		is nested in the class itself is required inside the class body, as in
		pure Ruby output. So is a nested class that the initializers reach, and a
		nested interface when the class line names a superclass (`requiredInBody`).
	**/
	static function finishRailsRequires(entry:PendingPrelude, node:InitNode, emittedPaths:Array<String>, rails:RailsRequireLayout):Void {
		var ownPath = outputPaths.get(node.key);
		if (ownPath == null) {
			return;
		}
		var parents = node.type.interfaces.map(implemented -> RubyTypeSnapshots.classOf(implemented.t));
		if (node.type.superClass != null) {
			parents.unshift(RubyTypeSnapshots.classOf(node.type.superClass.t));
		}
		var parentKeys = [for (parent in parents) typeKey(parent.pack, parent.name)].concat(node.mixins);
		var nested:Array<String> = [];
		for (key in parentKeys.concat([for (parent in parentsInBody(node, false)) parent.key]).concat(node.reach)) {
			var target = outputPaths.get(key);
			if (target == null || key == node.key || autoloaded.exists(key)) {
				continue;
			}
			var line = rails.relative(ownPath, target);
			var type = plan(false).get(key).type;
			if (parentKeys.contains(key) ? !requiredInBody(node.type, type, false) : !isNestedIn(node.type, type)) {
				entry.requires.addRequireRelative(line);
			} else if (!nested.contains(line)) {
				nested.push(line);
			}
		}
		for (used in node.enums) {
			var target = rails.enumPath(used.pack, used.name);
			if (target == null || emittedPaths.indexOf(target) == -1) {
				continue;
			}
			var line = rails.relative(ownPath, target);
			if (ownerPath(target, path -> emittedPaths.indexOf(path) != -1) == ownPath) {
				nested.push(line);
			} else {
				entry.requires.addRequireRelative(line);
			}
		}
		for (key in node.classInitReach) {
			var target = outputPaths.get(key);
			if (target != null && !autoloaded.exists(key)) {
				var call = Lambda.findIndex(entry.body, statement -> statement.match(RubyExprStatement(RubyCall(null, RubyClassInit.METHOD, []))));
				entry.body.insert(call, RubyKernelCallLowering.requireInClassBody(node.type, rails.relative(ownPath, target)));
			}
		}
		requireInBody(entry, node, nested);
	}

	/**
		Returns the statements that make `ruby main.rb` work, for the file of
		`Main` (`isMain`).

		Pure Ruby output gets a guard at the top of the file (`top`): run as a
		script, `main.rb` hands over to `run.rb` and stops. `run.rb` then loads
		every file in Haxe order, `main.rb` included as a required file, so the
		class body and the static initializers run once. `caller.empty?` is
		true only at the top level of the script itself; `__FILE__ ==
		$PROGRAM_NAME` alone is also true in the nested load when the script
		was started with its absolute path.

		Rails output keeps the earlier tail after the class (`!top`).
	**/
	public static function mainScriptStatements(isMain:Bool, pureRuby:Bool, top:Bool):Array<RubyStatement> {
		if (!isMain || pureRuby != top) {
			return [];
		}
		if (!pureRuby) {
			return [
				RubyRawStatement("if __FILE__ == $PROGRAM_NAME\n  $LOAD_PATH.unshift(__dir__)\n  Main.main()\nend")
			];
		}
		return [
			RubyComment("Run as a script, this file hands over to " + RUNNER_FILE + ". It loads every file in"),
			RubyComment("Haxe order (this one too, as a required file) and calls Main.main."),
			RubyRawStatement("if __FILE__ == $PROGRAM_NAME && caller.empty?\n  require_relative \"run\"\n  return\nend")
		];
	}

	/**
		Returns the entry files of the output: the loader and, with `hasMain`,
		`run.rb`. `prelude` holds the generated-file comment, the load path
		line, and the requires of gems and runtime files.

		The loader requires every emitted file in Haxe initialization order
		and calls the deferred initializers (see `runnerLines`). `run.rb`
		stays the documented way to start a program; it requires the loader
		and calls `Main.main`. Rails output has no loader: its `run.rb` keeps
		the full list.
	**/
	public static function entryFiles(prelude:Array<String>, emittedPaths:Array<String>, pureRuby:Bool, hasMain:Bool,
			quote:String->String):Array<{path:String, content:String}> {
		var order = runnerLines(emittedPaths, pureRuby, quote);
		if (!pureRuby) {
			return [
				{path: RUNNER_FILE, content: prelude.concat(stdInitCalls()).concat(order).concat(["Main.main", ""]).join("\n")}
			];
		}
		var loader = [
			prelude[0],
			"# Loads every generated file in the order in which Haxe initializes the classes.",
			"# Require this file to use the output as a library."
		].concat(prelude.slice(1));
		if (Lambda.count(deferredConstants) > 0) {
			loader = loader.concat([
				"# A class file with deferred static initializers requires this loader when it is",
				"# required on its own. Ruby is then still loading that file, and the loader must",
				"# not require it again. `" + LOADING_LOCAL + "` holds the files that Ruby is requiring now.",
			]).concat(handOvers.keys().hasNext() ? [
				"# A file in that list that handed over at its first line has not run yet: `load` runs it."
			] : []).concat([
				LOADING_LOCAL + " = caller_locations.select { |frame| frame.label == \"<top (required)>\" }.map(&:absolute_path)"
			]);
		}
		var files = [{path: LOADER_FILE, content: loader.concat(order).concat([""]).join("\n")}];
		if (hasMain) {
			files.push({
				path: RUNNER_FILE,
				content: [
					prelude[0],
					"# Starts the program: " + LOADER_FILE + " loads every file, then Main.main runs.",
					"require_relative " + quote(LOADER_FILE.substr(0, LOADER_FILE.length - 3)),
					RubyNamespaceRoot.qualify("Main") + ".main",
					""
				].join("\n")
			});
		}
		return files;
	}

	/**
		Returns the load order: the `require_relative` lines for
		`emittedPaths` and the calls of the deferred initializers.

		Files that are not classes (enums, abstract shells) load first: they
		run no code that needs another type. One that is nested in a class
		loads right after the file of that class (see `ownerPath`). Classes
		follow in Haxe
		initialization order; before a class with inline initializers, and
		before the call of a deferred initializer, every class that the
		initializers can reach is loaded. The file of a deferred class is
		skipped when Ruby is already requiring it: that file has required the
		loader (see `LOADING_LOCAL`). Rails output keeps the earlier alphabetical list
		with `main.rb` last, but a Rails class such as a job loads after its parent.
	**/
	static function runnerLines(emittedPaths:Array<String>, pureRuby:Bool, quote:String->String):Array<String> {
		var remaining = emittedPaths.copy();
		remaining.sort((a, b) -> a == "main.rb" ? 1 : b == "main.rb" ? -1 : Reflect.compare(a, b));
		if (!pureRuby) {
			return [for (path in parentsFirst(remaining)) requireLine(path, quote)];
		}
		var known = plan(pureRuby);
		// A nested enum or abstract shell loads right after its owner class.
		var classPaths = [for (node in known) rubyPath(node.type.pack, node.type.name)];
		var nested:Map<String, Array<String>> = [];
		for (path in remaining.copy()) {
			var owner = classPaths.indexOf(path) == -1 ? ownerPath(path, candidate -> remaining.indexOf(candidate) != -1) : null;
			if (owner != null && classPaths.indexOf(owner) != -1) {
				remaining.remove(path);
				nested.set(owner, (nested.get(owner) ?? []).concat([path]));
			}
		}
		var classLines:Array<String> = [];
		var loaded:Map<String, Bool> = [];
		var registered:Array<String> = [];
		var pathOf = (type:ClassType) -> rubyPath(type.pack, type.name);
		// The classes that the initializers of `node` can only reach through dispatch, and whose files come later.
		function registerDispatch(node:InitNode):Void {
			var late = lateDispatchTargets(node, known, type -> !remaining.contains(pathOf(type))).filter(type -> !registered.contains(pathOf(type)));
			registered = registered.concat(late.map(pathOf));
			classLines = classLines.concat(RubyInitDispatch.lines(late, pathOf, quote));
		}
		function load(node:InitNode):Void {
			if (loaded.exists(node.key)) {
				return;
			}
			loaded.set(node.key, true);
			var inBody = parentsInBody(node, pureRuby);
			for (key in node.hierarchy) {
				if (!inBody.contains(known.get(key))) {
					load(known.get(key));
				}
			}
			if (!deferredConstants.exists(node.key)) {
				for (key in node.reach) {
					load(known.get(key));
				}
			}
			var path = pathOf(node.type);
			if (remaining.contains(path)) {
				if (node.hasInits && !deferredConstants.exists(node.key)) {
					registerDispatch(node);
				}
				remaining.remove(path);
				var isLoading = LOADING_LOCAL + ".include?(File.join(__dir__, " + quote(path) + "))";
				classLines.push(handOvers.exists(node.key) ? isLoading + " ? load(File.join(__dir__, " + quote(path) + ")) : require_relative("
					+ quote(path.substr(0, path.length - 3)) + ")" : requireLine(path, quote)
					+ (deferredConstants.exists(node.key) ? " unless " + isLoading : ""));
				for (child in nested.get(path) ?? []) {
					classLines.push(requireLine(child, quote));
				}
			}
			for (parent in inBody) {
				load(parent);
			}
		}
		for (node in initOrder) {
			load(node);
			var constant = deferredConstants.get(node.key);
			if (constant != null) {
				for (key in node.reach) {
					load(known.get(key));
				}
				registerDispatch(node);
				classLines.push("# Deferred Haxe static initializers of " + constant + "; the class file says why.");
				classLines.push(RubyNamespaceRoot.qualify(constant) + "." + DEFERRED_METHOD);
			}
		}
		return [for (path in remaining) requireLine(path, quote)].concat(classLines);
	}

	/** The classes registered with `autoload` in this loader (`RubyInitDispatch`). **/
	static function lateDispatchTargets(node:InitNode, known:Map<String, InitNode>, isLoaded:ClassType->Bool):Array<ClassType> {
		var late:Array<ClassType> = [];
		var visited:Map<String, Bool> = [];
		var dispatch:({owner:ClassType, method:String}) -> Void = _ -> {};
		// `node` itself loads next.
		visited.set(node.key, true);
		function use(type:ClassType):Void {
			var target = known.get(typeKey(type.pack, type.name));
			if (target == null || visited.exists(target.key)) {
				return;
			}
			visited.set(target.key, true);
			if (type.isExtern || isLoaded(type)) {
				return;
			}
			if (RubyInitDispatch.canAutoload(type)) {
				late.push(type);
			}
			// The file runs the initializers of that class, so they need the same.
			for (key in target.hierarchy.concat(target.reach)) {
				use(known.get(key).type);
			}
			target.dispatched.map(called -> dispatch(called));
		}
		function call(owner:ClassType, field:ClassField, isStatic:Bool):Void {
			var key = typeKey(owner.pack, owner.name) + (isStatic ? "." : "#") + field.name;
			if (visited.exists(key)) {
				return;
			}
			visited.set(key, true);
			if (!isStatic && field.name != "new") {
				dispatch({owner: owner, method: field.name});
			}
			for (dependency in bodyDependencies(key, field) ?? []) {
				switch (dependency) {
					case ClassUse(type):
						use(type);
					case Call(next, method, nextStatic):
						call(next, method, nextStatic);
					case EnumUse(_) | Creation(_):
				}
			}
		}
		dispatch = target -> {
			for (type in created) {
				// An object of a class exists only after its file is loaded.
				var found = isLoaded(type) ? RubyInitDispatch.implementation(type, target.owner, target.method) : null;
				if (found != null) {
					call(found.owner, found.field, false);
				}
			}
		};
		node.dispatched.map(dispatch);
		return late;
	}

	/**
		Rails mode: records which compiled std types this build writes, by full
		name. `stdInitCalls` then calls the deferred initializers of those types
		and of no other type, in the order in which Haxe runs them.
	**/
	public static function useStdTypes(names:Array<String>):Void {
		stdCalls = [
			for (node in initOrder)
				if (deferredConstants.exists(node.key) && names.contains(node.key)) deferredConstants.get(node.key) + "." + DEFERRED_METHOD
		];
	}

	/** Rails mode: the lines that run the deferred initializers of the std files, after the last of those files. **/
	public static function stdInitCalls():Array<String> {
		return stdCalls.length == 0 ? [] : ["# These static initializers need more than one of the files above."].concat(stdCalls);
	}

	/**
		Finds the file of the class that a nested file reopens, or null.

		A private type of module `pkg.Owner` is written to `pkg/owner/x.rb` and
		opens `class Owner` to hold its constant. Ruby raises "superclass
		mismatch" when that file loads before `pkg/owner.rb` declares the
		superclass, so the owner file must load first. The owner is the nearest
		directory of `path` that has a file of the same name.
	**/
	static function ownerPath(path:String, exists:String->Bool):Null<String> {
		var slash = path.lastIndexOf("/");
		while (slash > 0) {
			path = path.substr(0, slash);
			if (exists(path + ".rb")) {
				return path + ".rb";
			}
			slash = path.lastIndexOf("/");
		}
		return null;
	}

	static function requireLine(path:String, quote:String->String):String {
		return "require_relative " + quote(path.substr(0, path.length - 3));
	}

	/** The output path of a type in pure Ruby output, as `RubyCompiler` records it. **/
	static function rubyPath(pack:Array<String>, name:String):String {
		var dir = RubyNaming.fileDir(pack);
		var file = RubyOutputLayout.outputFileName(pack, name) + ".rb";
		return dir == null || dir == "" ? file : dir + "/" + file;
	}

	static function typeKey(pack:Array<String>, name:String):String {
		return pack.concat([name]).join(".");
	}

	/**
		Builds the plan once per build from every class that Haxe typed, so
		the plan sees a class before `RubyCompiler` reaches it. Extern classes
		are included: some std externs are emitted as shell files, and an
		extern has no typed code, so it adds no dependency of its own.
	**/
	static function plan(pureRuby:Bool):Map<String, InitNode> {
		if (nodes != null) {
			return nodes;
		}
		var built:Map<String, InitNode> = [];
		var ordered:Array<InitNode> = [];
		for (moduleType in moduleTypes) {
			switch (moduleType) {
				case TClassDecl(ref):
					var type = RubyTypeSnapshots.classOf(ref);
					if (!built.exists(typeKey(type.pack, type.name))) {
						var modulePath = type.module.split(".");
						var node:InitNode = {
							key: typeKey(type.pack, type.name),
							type: type,
							moduleName: modulePath.pop(),
							modulePack: modulePath,
							hasInits: false,
							hierarchy: [],
							reopened: null,
							hasClassInit: false,
							mixins: [],
							direct: [],
							reach: [],
							classInitReach: [],
							dispatched: [],
							certainUses: [],
							enums: [],
							callsOwnCode: false,
							reachedBy: [],
							deferred: false,
							deferReason: ""
						};
						built.set(node.key, node);
						ordered.push(node);
					}
				case _:
			}
		}
		nodes = built;
		var byPath:Map<String, InitNode> = [for (node in ordered) rubyPath(node.type.pack, node.type.name) => node];
		for (node in ordered) {
			analyze(node, built, pureRuby);
			var owner = byPath.get(ownerPath(rubyPath(node.type.pack, node.type.name), path -> byPath.exists(path)) ?? "");
			if (owner != null && !node.hierarchy.contains(owner.key)) {
				addKnown(node.hierarchy, owner.type, node, built);
				node.reopened = owner.key;
			}
		}
		// Haxe visits modules sorted by path and keeps the declaration order
		// inside a module; the stable sort keeps the latter.
		ArraySort.sort(ordered, compareModules);
		markDeferred(pureRuby ? ordered : ordered.filter(node -> RailsStdSupport.isStdRubyType(node.type.pack, node.type.name)), built, pureRuby);
		initOrder = dependencyOrder(ordered, built);
		if (!pureRuby) {
			dropUnsafeClassInits(ordered, built);
		}
		return built;
	}

	/**
		Rails mode: leaves out an `__init__` that can stop a class from loading,
		with a warning. Before `__init__` was written at all, such a program ran.

		The code runs at the end of the class body, where the class exists, so two
		classes whose `__init__` use each other load in every order. It fails when
		a class that it uses is still above its own class line: that class then
		needs this one first, as a superclass or for its static initializers.
	**/
	static function dropUnsafeClassInits(ordered:Array<InitNode>, known:Map<String, InitNode>):Void {
		// Every class that a load of `key` can load; `whole` includes the end of its own class body.
		function collect(key:String, whole:Bool, found:Map<String, Bool>):Void {
			var node = known.get(key);
			for (next in node.hierarchy.concat(node.reach).concat(whole ? node.classInitReach : [])) {
				if (!found.exists(next)) {
					found.set(next, true);
					collect(next, true, found);
				}
			}
		}
		for (node in ordered) {
			var cause = node.hasClassInit ? Lambda.find(node.classInitReach, key -> {
				var above:Map<String, Bool> = [];
				collect(key, false, above);
				above.exists(node.key);
			}) : null;
			if (cause != null) {
				node.hasClassInit = false;
				node.classInitReach = [];
				RailsLoadCycles.warnClassInit(node.key, cause, node.type.init.pos);
			}
		}
	}

	static function compareModules(left:InitNode, right:InitNode):Int {
		var shared = left.modulePack.length < right.modulePack.length ? left.modulePack.length : right.modulePack.length;
		for (index in 0...shared) {
			var order = Reflect.compare(left.modulePack[index], right.modulePack[index]);
			if (order != 0) {
				return order;
			}
		}
		if (left.modulePack.length != right.modulePack.length) {
			return left.modulePack.length - right.modulePack.length;
		}
		return Reflect.compare(left.moduleName, right.moduleName);
	}

	/** Fills the hierarchy, direct dependencies, and reach of one class. **/
	static function analyze(node:InitNode, known:Map<String, InitNode>, pureRuby:Bool):Void {
		var type = node.type;
		if (type.superClass != null) {
			addKnown(node.hierarchy, RubyTypeSnapshots.classOf(type.superClass.t), node, known);
		}
		for (implemented in type.interfaces) {
			addKnown(node.hierarchy, RubyTypeSnapshots.classOf(implemented.t), node, known);
		}
		addMixins(node, known);
		// Haxe walks the static fields in name order.
		var fields = type.statics.get().copy();
		fields.sort((a, b) -> Reflect.compare(a.name, b.name));
		var visited:Map<String, Bool> = [];
		var current:Null<ClassField> = null;
		var reach = node.reach;
		function follow(dependencies:Array<Dependency>):Void {
			for (dependency in dependencies) {
				switch (dependency) {
					case ClassUse(target):
						if (reach == node.reach || !node.reach.contains(typeKey(target.pack, target.name))) {
							addKnown(reach, target, node, known);
						}
						var key = typeKey(target.pack, target.name);
						if (current != null && !node.reachedBy.exists(key)) {
							node.reachedBy.set(key, current);
						}
					case EnumUse(target):
						if (!Lambda.exists(node.enums, seen -> typeKey(seen.pack, seen.name) == typeKey(target.pack, target.name))) {
							node.enums.push(target);
						}
					case Call(owner, field, isStatic):
						var key = typeKey(owner.pack, owner.name) + (isStatic ? "." : "#") + field.name;
						if (visited.exists(key)) {
							continue;
						}
						visited.set(key, true);
						if (!isStatic && field.name != "new" && field.kind.match(FMethod(_))) {
							node.dispatched.push({owner: owner, method: field.name});
						}
						var body = bodyDependencies(key, field);
						if (body != null) {
							node.callsOwnCode = node.callsOwnCode || typeKey(owner.pack, owner.name) == node.key;
							follow(body);
						}
					case Creation(target):
						created.set(typeKey(target.pack, target.name), target);
				}
			}
		}
		var classInit = RubyClassInit.codeOf(type);
		node.hasClassInit = classInit != null && RubyClassInit.isWritable(type);
		if (node.hasClassInit) {
			node.hasInits = true;
			if (pureRuby) {
				// Haxe visits this code before the static variables.
				node.direct = dependenciesOf(classInit);
				follow(node.direct);
			}
		}
		for (field in fields) {
			var initializer = field.kind.match(FVar(_, _)) ? field.expr() : null;
			// A compile-time-only static (a model ref table) never runs in Ruby.
			if (initializer == null || field.meta.has(":rubyNoEmit")) {
				continue;
			}
			node.hasInits = true;
			current = field;
			var dependencies = dependenciesOf(initializer);
			node.direct = node.direct.concat(dependencies);
			follow(dependencies);
			if (!pureRuby) {
				for (used in RailsLoadCycles.certainUses(initializer)) {
					var key = typeKey(used.pack, used.name);
					if (key != node.key) {
						node.certainUses.push({key: key, field: field});
					}
				}
			}
		}
		if (node.hasClassInit && !pureRuby) {
			current = null;
			reach = node.classInitReach;
			follow(dependenciesOf(classInit));
		}
	}

	/**
		Adds the Haxe-authored modules that the class body includes, prepends,
		or extends (`@:rubyInclude(Module)` and its siblings). The class body
		names their constants, so they load first, like a superclass. An extern
		contract has no node with a file and adds nothing.
	**/
	static function addMixins(node:InitNode, known:Map<String, InitNode>):Void {
		for (metaName in [":rubyInclude", ":rubyPrepend", ":rubyExtend"]) {
			for (entry in node.type.meta.extract(metaName)) {
				if (entry.params == null || entry.params.length == 0) {
					continue;
				}
				var path = TypeNames.pathOf(entry.params[0]);
				var mixin = path == null ? null : TypeNames.metadataClass(path, node.type);
				if (mixin != null) {
					addKnown(node.hierarchy, mixin, node, known);
					addKnown(node.mixins, mixin, node, known);
				}
			}
		}
	}

	static function addKnown(target:Array<String>, type:ClassType, from:InitNode, known:Map<String, InitNode>):Void {
		var key = typeKey(type.pack, type.name);
		if (key != from.key && known.exists(key) && target.indexOf(key) == -1) {
			target.push(key);
		}
	}

	/** The dependencies of a function body, or null when `field` is not code. **/
	static function bodyDependencies(key:String, field:ClassField):Null<Array<Dependency>> {
		if (summaries.exists(key)) {
			return summaries.get(key);
		}
		var body = field.expr();
		var summary = body != null && body.expr.match(TFunction(_)) ? dependenciesOf(body) : null;
		summaries.set(key, summary);
		return summary;
	}

	/** Lists what `expr` needs, without entering the functions that it calls. **/
	static function dependenciesOf(expr:TypedExpr):Array<Dependency> {
		var found:Array<Dependency> = [];
		function visit(current:TypedExpr):Void {
			switch (current.expr) {
				case TTypeExpr(TClassDecl(ref)):
					found.push(ClassUse(RubyTypeSnapshots.classOf(ref)));
				case TTypeExpr(TEnumDecl(ref)):
					found.push(EnumUse(RubyTypeSnapshots.enumOf(ref)));
				case TNew(ref, _, _):
					var created = RubyTypeSnapshots.classOf(ref);
					found.push(ClassUse(created));
					found.push(Creation(created));
					// A constructor runs the constructors of its superclasses.
					var owner:Null<ClassType> = created;
					while (owner != null) {
						if (owner.constructor != null) {
							found.push(Call(owner, owner.constructor.get(), false));
						}
						owner = owner.superClass == null ? null : RubyTypeSnapshots.classOf(owner.superClass.t);
					}
				case TField(_, FStatic(ref, field)):
					var owner = RubyTypeSnapshots.classOf(ref);
					found.push(ClassUse(owner));
					found.push(Call(owner, field.get(), true));
				case TField(_, FInstance(ref, _, field)):
					found.push(Call(RubyTypeSnapshots.classOf(ref), field.get(), false));
				case TField(_, FClosure(owner, field)) if (owner != null):
					found.push(Call(RubyTypeSnapshots.classOf(owner.c), field.get(), false));
				case TField(_, FEnum(ref, _)):
					found.push(EnumUse(RubyTypeSnapshots.enumOf(ref)));
				case _:
			}
			TypedExprTools.iter(current, visit);
		}
		visit(expr);
		return found;
	}

	/**
		Marks the classes whose initializers cannot run while files load.

		A class is deferred when its file dependencies form a cycle (found as a
		strongly connected component of more than one class), or when its
		initializers reach a deferred class, whose static variables are still
		unset while files load. Deferring a class removes its initializer
		edges, and the hierarchy alone has no cycle, so the rest can load in
		dependency order. A private interface that the class body requires
		(`requiredInBody`) needs only the class line, so it closes no cycle.
	**/
	static function markDeferred(ordered:Array<InitNode>, known:Map<String, InitNode>, pureRuby:Bool):Void {
		var index:Map<String, Int> = [];
		var low:Map<String, Int> = [];
		var onStack:Map<String, Bool> = [];
		var stack:Array<InitNode> = [];
		var counter = 0;
		// Tarjan's algorithm.
		function connect(node:InitNode):Void {
			index.set(node.key, counter);
			low.set(node.key, counter);
			counter++;
			stack.push(node);
			onStack.set(node.key, true);
			var inBody = parentsInBody(node, pureRuby).filter(parent -> !parent.hasInits);
			for (key in node.hierarchy.filter(key -> !inBody.contains(known.get(key))).concat(node.reach)) {
				if (!index.exists(key)) {
					connect(known.get(key));
					low.set(node.key, low.get(node.key) < low.get(key) ? low.get(node.key) : low.get(key));
				} else if (onStack.exists(key)) {
					low.set(node.key, low.get(node.key) < index.get(key) ? low.get(node.key) : index.get(key));
				}
			}
			if (low.get(node.key) != index.get(node.key)) {
				return;
			}
			var component:Array<InitNode> = [];
			var member:InitNode;
			do {
				member = stack.pop();
				onStack.remove(member.key);
				component.push(member);
			} while (member != node);
			if (component.length == 1) {
				return;
			}
			for (member in component) {
				if (member.hasInits) {
					var other = Lambda.find(component, candidate -> candidate != member
						&& member.reach.indexOf(candidate.key) != -1) ?? component[0];
					member.deferred = true;
					member.deferReason = "They use " + other.type.name + ", and " + other.type.name + " needs this class in turn,";
				}
			}
		}
		for (node in ordered) {
			if (!index.exists(node.key)) {
				connect(node);
			}
		}
		var changed = true;
		while (changed) {
			changed = false;
			for (node in ordered) {
				if (node.deferred || !node.hasInits) {
					continue;
				}
				var cause = Lambda.find(node.reach, key -> known.get(key).deferred);
				if (cause != null) {
					node.deferred = true;
					node.deferReason = "They use " + known.get(cause).type.name + ", whose static initializers are deferred too,";
					changed = true;
				}
			}
		}
	}

	/**
		Orders the classes as Haxe initializes them: depth first from the
		sorted modules, each class after the classes it depends on. A class
		that is already being visited is skipped, as Haxe does for a cycle.
	**/
	static function dependencyOrder(ordered:Array<InitNode>, known:Map<String, InitNode>):Array<InitNode> {
		var state:Map<String, Bool> = [];
		var result:Array<InitNode> = [];
		function visit(node:InitNode):Void {
			if (state.exists(node.key)) {
				return;
			}
			state.set(node.key, true);
			for (key in node.hierarchy.concat(node.reach)) {
				visit(known.get(key));
			}
			result.push(node);
		}
		for (node in ordered) {
			visit(node);
		}
		return result;
	}
}
#end
