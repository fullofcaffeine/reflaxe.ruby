package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Expr.Position;
import haxe.macro.Type;
import reflaxe.ruby.naming.RubyNativePath;
import reflaxe.ruby.naming.RubyMemberNames;
import haxe.macro.TypedExprTools;
import rails.macros.RailsDiagnosticCodes;
import reflaxe.ruby.compiler.RubyErasedTypeUses;
import reflaxe.ruby.compiler.RubyFieldBodies;
import reflaxe.ruby.compiler.RubyTypeSnapshots;

/**
	Keeps Rails-mode output from naming a Ruby constant that no file defines.

	Rails mode does not write one Ruby class per Haxe class. Two groups of
	application classes have no constant of their own:

	1. Artifact declarations. A `@:railsTemplate` class becomes ERB, a
	   `@:railsRoutes` class becomes `config/routes.rb`, and migrations, tests,
	   and mailer previews become files that Rails loads by path or only in
	   the test environment. Runtime code that names such a class would raise
	   `NameError`, so RHX2076 reports the use at its Haxe position. This includes
	   type checks, checked casts and typed catches.
	   Compile-time APIs such as `Template.of(ViewClass)` are macros: they
	   consume the class before typing, and no use reaches this check.
	   Inside its own test file a `@:railsTest` class is the test object,
	   whose helpers are methods (`RailsTestHelpers`), so that use is not
	   reported. A Haxe base class of Rails tests, which extends a
	   `rails.test` base (`RailsTestHelpers.isTestOnlyBase`), has no
	   constant either: its functions become methods of the tests that reach
	   them, and in their files it is `self` too.
	   The report is a warning in major 1: apps from earlier generators hold
	   such a use in a `Main` that never runs, and they must keep compiling.
	   `-D reflaxe_ruby_strict_erased_values` makes it an error.
	2. Support classes without variables whose functions are all static
	   inline. Every call is inlined, so normally nothing names the class and
	   Rails mode drops it. `isNamedByCode` finds the exception: code that
	   still names the class (`var f = Util.inlineFn`, `var c = Util`). The
	   compiler then emits the class like any other, and the constant exists.

	A third group is the classes under `rails.*` that are not extern: RailsHx
	facades and markers, which the compiler replaces at each call, and an
	application class that was put in that package. Rails mode writes none of
	them. Most uses leave no trace in the Ruby text. A use that no lowering
	replaces, such as `var f = StreamName.named`, prints a constant that nothing
	defines. `noteUse` keeps the position of each use, and `reportDropped`
	warns only when the constant is in the written text
	(`RailsStdSupport.resolve`), so code that works gets no warning.

	The second answer needs every use before the first class is compiled, so
	it reads the typed expressions of the whole build once, on first use.
**/
class RailsRuntimeConstants {
	/** Turns the erased-class-value warning into a compile error. **/
	public static inline final STRICT_DEFINE = "reflaxe_ruby_strict_erased_values";

	/** Artifact metadata whose class has no Ruby constant that runtime code can name. **/
	static final ERASED_ARTIFACTS = [
		{meta: ":railsTemplate", becomes: "an ERB template under app/views", api: "pass the class to a typed API such as Template.of(%), or "},
		{meta: ":railsRoutes", becomes: "config/routes.rb", api: ""},
		{meta: ":railsMigration", becomes: "a db/migrate file that only the Rails migrator loads", api: ""},
		{meta: ":railsTest", becomes: "a Rails test file that only the test runner loads", api: ""},
		{meta: ":railsMailerPreview", becomes: "a mailer preview file that only Rails previews load", api: ""}
	];

	/**
		The constants that Rails and its HTML gems define in the `Rails` module.
		A Haxe class that prints one of them, or a name below it, names real Ruby
		code and is not reported.
	**/
	static final RUBY_OWNED = [
		"AppLoader",
		"Application",
		"Autoloaders",
		"BacktraceCleaner",
		"CodeStatistics",
		"CodeStatisticsCalculator",
		"Command",
		"Configuration",
		"DevCaching",
		"Dom",
		"Engine",
		"Generators",
		"HTML",
		"HTML4",
		"HTML5",
		"HealthController",
		"Html",
		"Info",
		"InfoController",
		"Initializable",
		"LineFiltering",
		"MailersController",
		"Paths",
		"PwaController",
		"Rack",
		"Railtie",
		"SourceAnnotationExtractor",
		"TestUnit",
		"TestUnitRailtie",
		"WelcomeController"
	];

	static var moduleTypes:Array<ModuleType> = [];
	static var named:Null<Map<String, Bool>> = null;
	// Haxe class under `rails.*` to the places that name it at run time.
	static var facadeUses:Map<String, Array<Position>> = [];

	/** Starts a build with the module types that Reflaxe compiles. **/
	public static function reset(types:Array<ModuleType>):Void {
		moduleTypes = types;
		named = null;
		facadeUses = [];
	}

	/** Keeps a place that names a class under `rails.*`, for `reportDropped`. **/
	public static function noteUse(type:ClassType, pos:Position):Void {
		if (type.pack.length == 0 || type.pack[0] != "rails" || type.isExtern) {
			return;
		}
		var name = typeKey(type);
		var uses = facadeUses.get(name);
		if (uses == null) {
			facadeUses.set(name, uses = []);
		}
		uses.push(pos);
	}

	/** False for a `@:native` class and for a constant that Rails itself defines. **/
	public static function isDroppedFacade(type:ClassType, constantPath:String):Bool {
		return type.pack.length > 0
			&& type.pack[0] == "rails"
			&& !type.meta.has(":native")
			&& RUBY_OWNED.indexOf(constantPath.substr(constantPath.indexOf("Rails::") + "Rails::".length).split("::")[0]) == -1;
	}

	/** Reports a class under `rails.*` whose constant the output file `path` names; no written file defines it. **/
	public static function reportDropped(typeName:String, constantPath:String, path:String, declaredAt:Position):Void {
		// `rails.turbo._StreamName.StreamName_Impl_` holds the functions of the abstract `rails.turbo.StreamName`.
		var shown = ~/\._[A-Za-z0-9_]+\.([A-Za-z0-9_]+)_Impl_$/.replace(typeName, ".$1");
		for (pos in facadeUses.get(typeName) ?? [declaredAt]) {
			report('$shown has no Ruby class when the application runs, but $path names it as `$constantPath`, so this code fails with NameError. '
				+ 'RailsHx writes no class under `rails.*`; it replaces a direct call of its own functions where Rails takes the result. '
				+ 'Call the function in that place instead of storing it or its result, or move your own class to a package that does not start with `rails`.',
				pos);
		}
	}

	/**
		Reports a runtime use of a class that Rails mode compiles to an
		artifact without a Ruby constant. `pos` is the Haxe use site.
	**/
	public static function requireConstant(moduleType:ModuleType, pos:Position):Void {
		switch (moduleType) {
			case TClassDecl(ref):
				requireClassConstant(RubyTypeSnapshots.classOf(ref), pos, TypeValue);
			case _:
		}
	}

	/** `requireConstant` for a class that the caller has already read. **/
	public static function requireClassConstant(type:ClassType, pos:Position, use:RubyTypeUse):Void {
		noteUse(type, pos);
		// In its own Rails test file a test class is `self` (RailsTestHelpers).
		if (type.isExtern || (use.match(TypeValue | StaticMember) && RailsTestHelpers.selfOwner(type) != null)) {
			return;
		}
		for (artifact in ERASED_ARTIFACTS) {
			if (type.meta.has(artifact.meta)) {
				var name = typeKey(type);
				var fix = RubyErasedTypeUses.isTypeTest(use) ? typeTestFix(use) : "For a compile-time reference, "
					+ StringTools.replace(artifact.api, "%", name)
					+ compileTimeReference(name);
				report(lead(name, use) + ": RailsHx compiles a @" + artifact.meta + " class to " + artifact.becomes + " and emits no Ruby constant for it. "
					+ fix,
					pos);
				return;
			}
		}
		if (RailsTestHelpers.isTestOnlyBase(type)) {
			var name = typeKey(type);
			var fix = RubyErasedTypeUses.isTypeTest(use) ? typeTestFix(use) : "Call its functions from a test that extends it. For a compile-time reference, "
				+ compileTimeReference(name);
			report(lead(name, use)
				+ ": it extends a rails.test base class, so it is a Haxe base class of Rails tests. "
				+ "RailsHx emits each of its functions that a test reaches as a method of that Rails test and emits no Ruby constant for it. "
				+ fix,
				pos);
		}
	}

	/** The start of a report: the class and the kind of use. **/
	static function lead(name:String, use:RubyTypeUse):String {
		return RailsDiagnosticCodes.tag(RailsDiagnosticCodes.ARTIFACT_CLASS_RUNTIME_USE)
			+ name
			+ (RubyErasedTypeUses.isTypeTest(use) ? " cannot be " + RubyErasedTypeUses.typeTestPhrase(use) : " cannot be used as a runtime value");
	}

	/** The fix for a type test: no runtime value has an artifact class. **/
	static function typeTestFix(use:RubyTypeUse):String {
		var other = use == CatchType ? "Catch a class that RailsHx emits." : "Check for a class that RailsHx emits.";
		return "No runtime value has this class, and the generated Ruby would raise NameError at the check. " + other;
	}

	static function compileTimeReference(name:String):String {
		return 'declare a typed null local (var ref:Class<$name> = null). Runtime code belongs in a class that RailsHx emits.';
	}

	/** A warning in major 1, an error with `STRICT_DEFINE`. **/
	static function report(message:String, pos:Position):Void {
		if (Context.defined(STRICT_DEFINE)) {
			Context.error(message, pos);
		} else {
			Context.warning(message + ' This becomes a compile error in the next major release; define $STRICT_DEFINE to make it an error now.', pos);
		}
	}

	/**
		True when a declaration or a typed expression outside `type` needs
		its Ruby constant after inlining.
	**/
	public static function isNamedByCode(type:ClassType):Bool {
		if (named == null) {
			named = collectNamed();
		}
		return named.exists(typeKey(type));
	}

	static function collectNamed():Map<String, Bool> {
		var found:Map<String, Bool> = [];
		for (moduleType in moduleTypes) {
			switch (moduleType) {
				case TClassDecl(ref):
					var owner = RubyTypeSnapshots.classOf(ref);
					// Extern classes have no code. Compiler source (`reflaxe.*`)
					// is typed in a `reflaxe_runtime` build but never emitted.
					if (!RubyNativePath.namesDefinition(owner) || RailsStdSupport.isCompilerInternalType(owner.pack)) {
						continue;
					}
					var ownerKey = typeKey(owner);
					// Cast targets, typed catches and the hierarchy are not TTypeExpr
					// children, but Ruby needs the same constants for them.
					function remember(target:ClassType):Void {
						var key = typeKey(target);
						if (key != ownerKey)
							found.set(key, true);
					}
					if (owner.superClass != null)
						remember(RubyTypeSnapshots.classOf(owner.superClass.t));
					for (implemented in owner.interfaces)
						remember(RubyTypeSnapshots.classOf(implemented.t));
					// Even an empty module must exist when Ruby evaluates include.
					RubyMemberNames.eachMixin(owner, remember);
					function visit(expr:TypedExpr):Void {
						switch (expr.expr) {
							case TTypeExpr(TClassDecl(target)) | TCast(_, TClassDecl(target)):
								remember(RubyTypeSnapshots.classOf(target));
							case TTry(_, catches):
								for (arm in catches) {
									switch (haxe.macro.TypeTools.follow(arm.v.t)) {
										case TInst(target, _): remember(RubyTypeSnapshots.classOf(target));
										case _:
									}
								}
							case _:
						}
						TypedExprTools.iter(expr, visit);
					}
					RubyFieldBodies.each(owner, visit);
					if (owner.init != null) {
						visit(owner.init);
					}
				case _:
			}
		}
		return found;
	}

	static function typeKey(type:BaseType):String {
		return type.pack.concat([type.name]).join(".");
	}
}
#end
