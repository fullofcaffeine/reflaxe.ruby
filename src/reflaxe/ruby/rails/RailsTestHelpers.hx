package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Expr.Position;
import haxe.macro.Type;
import haxe.macro.TypedExprTools;
import reflaxe.data.ClassFuncData;
import reflaxe.ruby.compiler.RubyMetadataLiterals.fullTypeName;
import reflaxe.ruby.compiler.RubyMetadataLiterals.hasMeta;
import reflaxe.ruby.naming.RubyMemberNames;
import reflaxe.ruby.naming.RubyNaming;

using reflaxe.helpers.ClassFieldHelper;

/** A class whose functions the tests of a `@:railsTest` class can reach: the class itself or one of its Haxe base classes. **/
private typedef HelperSource = {
	/** The `@:railsTest` class itself, or a base without a Ruby constant (`isTestOnlyBase`): its static functions are helpers too. **/
	var ownsStatics:Bool;
}

/**
	The helper functions of a Haxe-authored Rails test (`@:railsTest`).

	Why: a test may call a function that its class declares: a static
	function from a `@:railsTests` block, or also an instance function from a
	`@:test` method. Earlier releases wrote only the test blocks, so the call
	named a Ruby constant or method that no file defines, and Rails raised
	NameError or NoMethodError when the test ran (haxe_ruby-5ef1.40).

	How: Rails runs each test block as an instance method of the test class.
	A helper therefore becomes what a hand-written Rails test has: a private
	instance method below the tests, also when the Haxe function is static.
	`reached` selects the functions that the tests call or take as a value,
	directly or through other helpers. A function that no test reaches is not
	written, as before. While `within` runs, `RubyCompiler` writes the class
	constant as `self` (`selfOwner`), so a call is `self.create_user(...)` and
	a function value is `self.method(:create_user)`. Ruby accepts both for a
	private method (Ruby 2.7 and later). Minitest runs only the public
	`test_*` methods, so a private helper is never a test, whatever its name.
	In an RSpec file the method is defined in the `describe` block, and its
	examples call it in the same way.

	Haxe base classes (haxe_ruby-5ef1.47). The generated class extends the
	Rails test case (`ActiveSupport::TestCase`), not the Haxe superclass of
	the test class, so a function inherited from a Haxe base class was not a
	method of the test object either. `reached` walks the Haxe superclass
	chain up to the `rails.test` base (`ModelTestCase`, `RequestTestCase`,
	...) and emits each reached function once:

	- An instance function is found by name from the test class, as Ruby
	  dispatch finds it, so the nearest override wins, also for a call inside
	  a base function.
	- A static function of a test-only base (`isTestOnlyBase`) is a helper,
	  and `selfOwner` writes that base as `self` too. Such a base had no
	  working Ruby class: its file named the `rails.test` superclass, which no
	  file defines, so loading it raised NameError. RailsHx now emits no file
	  for it (`RubyCompiler.shouldSuppressRailsRubyType`), and
	  `RailsRuntimeConstants` warns about a use outside its tests.
	- A base class that does not extend a `rails.test` class keeps its Ruby
	  class, so its static members are reached through its constant, as
	  before.

	Limits, each reported at the use with a coded error. The old output
	raised NameError or NoMethodError at that use, so no working test stops
	compiling:

	- A test class has no variables in Rails. Each test runs on a new test
	  object, and the file declares no class state. A read or write of a
	  variable of the class or of a Haxe base class, static (except on a base
	  with its own Ruby class) or instance, or of a `dynamic` function, is an
	  error (`RHX2026`).
	- A helper of another `@:railsTest` class is a private method of that
	  class's file, which this test cannot call (`RHX2027`).
	- Two reached functions with the same Ruby name (a static function of a
	  base and a nearer function of that name), and a call through `super`,
	  have no place in one Ruby class that does not extend the base
	  (`RHX2030`).

	The class used as a value (`var c = TodoHaxeTest;`) is still not the
	test object; `RailsRuntimeConstants` warns about it as before.

	A helper gets the Ruby name of any method of the class. As in a
	hand-written Rails test, a helper named like a method of the Rails test
	case (`setup`, `message`) replaces that method.
**/
class RailsTestHelpers {
	/** The full Haxe name of the `@:railsTest` class whose file `within` lowers, or null. **/
	static var lowering:Null<String> = null;

	/** The test-only bases of that class, which its file also writes as `self`. **/
	static var loweringBases:Array<String> = [];

	/** `isTestOnlyBase` by full Haxe name: Rails mode asks it for each class reference. **/
	static var testOnlyBases:Map<String, Bool> = [];

	/**
		`self` for `classType` while `within` lowers its own test file or the
		file of a test that extends it, else null. In that file the class is
		the test object, not a constant.
	**/
	public static function selfOwner(classType:ClassType):Null<String> {
		if (lowering == null) {
			return null;
		}
		var name = fullTypeName(classType.pack, classType.name);
		return name == lowering || loweringBases.contains(name) ? "self" : null;
	}

	/** Clears the state at the start of each build. **/
	public static function reset():Void {
		lowering = null;
		loweringBases = [];
		testOnlyBases = [];
	}

	/** Runs `body`, which lowers the test file of `classType`. **/
	public static function within<T>(classType:ClassType, body:() -> T):T {
		var outer = lowering;
		var outerBases = loweringBases;
		lowering = fullTypeName(classType.pack, classType.name);
		loweringBases = [
			for (base in bases(classType))
				if (isTestOnlyBase(base)) fullTypeName(base.pack, base.name)
		];
		// Context.error aborts the build, and `reset` clears the state of the
		// next one, so restoring it after a successful body is enough.
		var result = body();
		lowering = outer;
		loweringBases = outerBases;
		return result;
	}

	/** The Ruby lines that follow the test blocks: `private` and the helper methods, or nothing. **/
	public static function section(helperLines:Array<String>):Array<String> {
		return helperLines.length == 0 ? [] : ["private"].concat(helperLines);
	}

	/**
		True for a Haxe class that only Rails tests can use: a class that is
		not a `@:railsTest` class and extends a `rails.test` base such as
		`ModelTestCase`. Those bases are compile-time markers with no Ruby
		constant, so the class can have no Ruby class of its own. Its
		functions become methods of each test that reaches them (`reached`).
	**/
	public static function isTestOnlyBase(classType:ClassType):Bool {
		if (classType.superClass == null || classType.isExtern || classType.isInterface || classType.meta.has(":railsTest") || isRailsTestBase(classType)) {
			return false;
		}
		var key = typeKey(classType);
		var known = testOnlyBases.get(key);
		if (known != null) {
			return known;
		}
		var found = false;
		var cursor = classType.superClass;
		while (cursor != null && !found) {
			var parent = cursor.t.get();
			found = isRailsTestBase(parent);
			cursor = parent.superClass;
		}
		testOnlyBases.set(key, found);
		return found;
	}

	/**
		The functions of `classType` and of its Haxe base classes that the test
		bodies `roots` reach: those of the class in source order, then those of
		each base, nearest first. Reports each use of a variable, of a helper
		of another test class, of a function through `super`, and two reached
		functions with one Ruby name.
	**/
	public static function reached(classType:ClassType, funcFields:Array<ClassFuncData>, roots:Array<TypedExpr>):Array<ClassFuncData> {
		var ownerName = fullTypeName(classType.pack, classType.name);
		var sources = new Map<String, HelperSource>();
		// An instance function by name, nearest first, as Ruby finds it on the test object.
		var instanceHelpers = new Map<String, ClassFuncData>();
		// A static function by `Owner.name`: statics are not inherited.
		var staticHelpers = new Map<String, ClassFuncData>();
		var candidates:Array<ClassFuncData> = [];
		for (type in [classType].concat(bases(classType))) {
			var typeName = fullTypeName(type.pack, type.name);
			var own = typeName == ownerName;
			// The functions of a @:railsTest base are found only to report them (RHX2027).
			var otherTest = !own && type.meta.has(":railsTest");
			if (!otherTest) {
				sources.set(typeName, {ownsStatics: own || isTestOnlyBase(type)});
			}
			for (field in (own ? funcFields : functionsOf(type))) {
				if (field.expr == null || hasMeta(field.field.meta, ":rubyExternStub") || hasMeta(field.field.meta, ":railsTests")) {
					continue;
				}
				if (field.isStatic) {
					if (!otherTest) {
						staticHelpers.set(typeName + "." + field.field.name, field);
					}
				} else if (!instanceHelpers.exists(field.field.name)) {
					instanceHelpers.set(field.field.name, field);
				}
				candidates.push(field);
			}
		}
		var found = new Map<String, Position>();
		var pending = roots.copy();
		function reach(helper:Null<ClassFuncData>, pos:Position):Void {
			if (helper == null) {
				return;
			}
			var owner = helper.classType;
			var helperOwnerName = fullTypeName(owner.pack, owner.name);
			if (helperOwnerName != ownerName && owner.meta.has(":railsTest")) {
				Context.error(RailsDiagnosticText.testHelperOfOtherClass(helperOwnerName + "." + helper.field.name, classType.name), pos);
			}
			var key = helperKey(helper);
			if (!found.exists(key)) {
				found.set(key, pos);
				pending.push(helper.expr);
			}
		}
		function use(target:ClassType, field:ClassField, isStatic:Bool, pos:Position, viaSuper:Bool):Void {
			var targetName = fullTypeName(target.pack, target.name);
			var source = sources.get(targetName);
			if (source == null) {
				if (!target.isExtern && target.meta.has(":railsTest")) {
					Context.error(RailsDiagnosticText.testHelperOfOtherClass(targetName + "." + field.name, classType.name), pos);
				}
				return;
			}
			// A base with a Ruby class of its own keeps it for its static members.
			if (isStatic && !source.ownsStatics) {
				return;
			}
			switch (field.kind) {
				case FMethod(MethNormal | MethInline) if (isStatic):
					reach(staticHelpers.get(targetName + "." + field.name), pos);
				case FMethod(MethNormal | MethInline):
					if (viaSuper) {
						Context.error(RailsDiagnosticText.testHelperSuperCall(target.name + "." + field.name, classType.name), pos);
					}
					reach(instanceHelpers.get(field.name), pos);
				case FMethod(MethMacro):
				case FMethod(MethDynamic):
					Context.error(RailsDiagnosticText.testClassVariable("Dynamic function", target.name + "." + field.name), pos);
				case FVar(_, _):
					Context.error(RailsDiagnosticText.testClassVariable(isStatic ? "Static variable" : "Instance variable", target.name + "." + field.name),
						pos);
			}
		}
		function visit(expr:TypedExpr):Void {
			switch (expr.expr) {
				case TField(receiver, FStatic(classRef, fieldRef)):
					use(classRef.get(), fieldRef.get(), true, expr.pos, false);
					// The class here only owns the member; it is not a value.
					if (!receiver.expr.match(TTypeExpr(_))) {
						visit(receiver);
					}
					return;
				case TTypeExpr(moduleType = TClassDecl(classRef)) if (sources.get(typeKey(classRef.get()))?.ownsStatics == true):
					// The class as a value is still not the test object. This runs
					// before `within`, so `RailsRuntimeConstants` reports it as before.
					RailsRuntimeConstants.requireConstant(moduleType, expr.pos);
				case TField({expr: TConst(TSuper)}, FInstance(classRef, _, fieldRef)):
					use(classRef.get(), fieldRef.get(), false, expr.pos, true);
					return;
				case TField(_, FInstance(classRef, _, fieldRef)):
					use(classRef.get(), fieldRef.get(), false, expr.pos, false);
				case TField(_, FClosure(closureOwner, fieldRef)) if (closureOwner != null):
					use(closureOwner.c.get(), fieldRef.get(), false, expr.pos, false);
				case _:
			}
			TypedExprTools.iter(expr, visit);
		}
		while (pending.length > 0) {
			visit(pending.shift());
		}
		var helpers = [for (field in candidates) if (found.exists(helperKey(field))) field];
		var byRubyName = new Map<String, ClassFuncData>();
		for (helper in helpers) {
			var rubyName = rubyMethodName(helper);
			var other = byRubyName.get(rubyName);
			if (other != null) {
				Context.error(RailsDiagnosticText.testHelperNameConflict(haxeName(other), haxeName(helper), rubyName, classType.name),
					found.get(helperKey(helper)));
			}
			byRubyName.set(rubyName, helper);
		}
		return helpers;
	}

	/**
		The Haxe classes between `classType` and the first `rails.test` base
		or extern class, nearest first. Their functions are Haxe code that the
		generated Rails test class does not inherit.
	**/
	static function bases(classType:ClassType):Array<ClassType> {
		var out:Array<ClassType> = [];
		var cursor = classType.superClass;
		while (cursor != null) {
			var parent = cursor.t.get();
			if (parent.isExtern || isRailsTestBase(parent)) {
				break;
			}
			out.push(parent);
			cursor = parent.superClass;
		}
		return out;
	}

	/** The functions of a base class with a body, instance functions first, as Reflaxe lists them for a compiled class. **/
	static function functionsOf(type:ClassType):Array<ClassFuncData> {
		var out:Array<ClassFuncData> = [];
		for (isStatic in [false, true]) {
			for (field in (isStatic ? type.statics.get() : type.fields.get())) {
				if (field.kind.match(FMethod(_))) {
					var data = field.findFuncData(type, isStatic);
					if (data != null) {
						out.push(data);
					}
				}
			}
		}
		return out;
	}

	/** A `rails.test` class (`ModelTestCase`, `RequestTestCase`, ...): a marker whose functions are the Rails test case API. **/
	static function isRailsTestBase(type:ClassType):Bool {
		return type.pack.length == 2 && type.pack[0] == "rails" && type.pack[1] == "test";
	}

	static function helperKey(field:ClassFuncData):String {
		return typeKey(field.classType) + (field.isStatic ? "." : "#") + field.field.name;
	}

	static function typeKey(type:ClassType):String {
		return fullTypeName(type.pack, type.name);
	}

	/** `Class.function`, as diagnostics name a helper. **/
	static function haxeName(field:ClassFuncData):String {
		return field.classType.name + "." + field.field.name;
	}

	/** The Ruby method name of a helper, as `RubyCompiler` spells the name of a method of its class. **/
	static function rubyMethodName(field:ClassFuncData):String {
		var allocated = RubyMemberNames.lookup(field.classType, field.field.name);
		return allocated ?? RubyMemberNames.nativeNameOf(field.field.meta) ?? RubyNaming.toMethodName(field.field.name);
	}
}
#end
