package reflaxe.ruby.compiler;

#if (macro || reflaxe_runtime)
import haxe.macro.Type.TypedExpr;
import reflaxe.data.ClassFuncData;
import reflaxe.ruby.compiler.RubyMetadataLiterals.hasMeta;
import reflaxe.ruby.compiler.RubyMetadataLiterals.unwrapTypedExpr;

using reflaxe.helpers.ClassFieldHelper;

/**
	Tells the Haxe constructor of a class apart from a method whose Ruby name is
	`new`, and selects the methods a Rails artifact class defines.

	Why: after typing, Haxe stores a `@:native` field under its native name and
	keeps the source name in `@:realPath`. The Rails form action is written
	`@:native("new") public function newAction()`, so it reaches the compiler as
	an instance method named `new`: the name the constructor has. Code that
	tested `field.name == "new"` took the action for the constructor and did not
	emit it (or emitted it as `initialize`).

	How: Haxe does not rename a constructor, and no other member can be called
	`new` in Haxe source. So the constructor is the instance method whose source
	name (`getHaxeName`, which reads `@:realPath`) is `new`.

	Ruby meaning: an instance method named `new` is legal Ruby and does not
	change construction. `Klass.new` is a class method; it allocates the object
	and calls `initialize`. Only the constructor becomes `initialize`; a
	`@:native("new")` instance method stays `def new`.
**/
class RubyMethodFields {
	/** True for the constructor of the class; false for a method that `@:native` renamed to `new`. **/
	public static function isHaxeConstructor(field:ClassFuncData):Bool {
		return !field.isStatic && field.field.getHaxeName() == "new";
	}

	/**
		True when a constructor only passes its own arguments, in order, to the
		superclass constructor (`super(a, b)`), or has an empty body.

		Haxe gives a class without a constructor one that calls `super` with the
		same arguments, and it moves instance field initializers into the
		constructor. So a constructor that passes this test has nothing of its
		own to run. A Rails model uses it to leave `initialize` to ActiveRecord.
	**/
	public static function onlyForwardsToSuper(field:ClassFuncData):Bool {
		if (field.expr == null) {
			return true;
		}
		var statements = switch (unwrapTypedExpr(field.expr).expr) {
			case TBlock(exprs): exprs;
			case _: [field.expr];
		}
		return switch (statements.map(unwrapTypedExpr)) {
			case []: true;
			case [{expr: TCall({expr: TConst(TSuper)}, params)}]: forwardsArgs(params, field);
			case _: false;
		}
	}

	static function forwardsArgs(params:Array<TypedExpr>, field:ClassFuncData):Bool {
		if (params.length != field.args.length) {
			return false;
		}
		for (index in 0...params.length) {
			var arg = field.args[index].tvar;
			var forwarded = switch (unwrapTypedExpr(params[index]).expr) {
				case TLocal(local): arg != null && local.id == arg.id;
				case _: false;
			}
			if (!forwarded) {
				return false;
			}
		}
		return true;
	}

	/**
		The methods that a Rails artifact class (controller, mailer, job, channel,
		or cable connection) defines: each method with a body, without the Haxe
		constructor and without `@:rubyExternStub` declarations. Rails creates
		these objects itself, so a Haxe constructor body is not emitted. A
		`@:native("new")` action is a method and is kept, except in a mailer,
		where Rails cannot call it (`RailsReservedMethodNames.mailerMethods`).
	**/
	public static function railsArtifactMethods(funcFields:Array<ClassFuncData>):Array<ClassFuncData> {
		return [
			for (field in funcFields)
				if (!isHaxeConstructor(field) && field.expr != null && !hasMeta(field.field.meta, ":rubyExternStub")) field
		];
	}
}
#end
