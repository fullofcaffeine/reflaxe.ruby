package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Type;
import reflaxe.data.ClassFuncData;
import reflaxe.ruby.compiler.RubyMetadataLiterals.hasMeta;
import reflaxe.ruby.compiler.RubyMetadataLiterals.unwrapTypedExpr;
import reflaxe.ruby.compiler.RubyMethodFields;

/** A Rails artifact whose objects Rails creates with its own constructor arguments. **/
enum RailsConstructedArtifact {
	Controller;
	Mailer;
	Job;
	Channel;
	CableConnection;
}

/**
	Reports the constructor code of a Rails artifact that would never run
	(RHX2029, haxe_ruby-5ef1.48).

	Why: Rails creates controllers, mailers, jobs, channels, and ActionCable
	connections itself, with constructor arguments of its own (a channel gets
	the connection, the identifier, and the params). RailsHx therefore emits
	no `initialize` for them (`RubyMethodFields.railsArtifactMethods`).
	Earlier releases dropped the Haxe constructor body silently, so code
	written there never ran, and an instance variable kept `nil` instead of
	its initial value. The error points at the first such statement and names
	the Rails-native place for the code: a `before_action` callback (a
	controller or a mailer, haxe_ruby-5ef1.49), `perform`, `subscribed()`, or
	`connect()`.

	What is not code: the `super` call, and a constructor that only passes its
	own arguments to `super` (`RubyMethodFields.onlyForwardsToSuper`), which
	is what Haxe adds to a class without a constructor. Haxe also puts the
	initial value of an instance variable into the constructor
	(`isInitialValue`). A model may keep such values, because a literal
	initial value of a `@:railsColumn` is how its type can be inferred
	(`RailsModelShape.constructor`). No example or fixture of the other
	artifact kinds uses one, and the value was never set, so for them it is
	reported too, at the variable.

	1.x: the dropped code never ran, so the old output was broken at runtime
	and an error is allowed. The output of a class without constructor code
	is unchanged.
**/
class RailsArtifactConstructors {
	/** Reports constructor code or an initial value in the constructor of `kind`. **/
	public static function check(kind:RailsConstructedArtifact, funcFields:Array<ClassFuncData>):Void {
		for (field in funcFields) {
			if (!RubyMethodFields.isHaxeConstructor(field)
				|| hasMeta(field.field.meta, ":rubyExternStub")
				|| RubyMethodFields.onlyForwardsToSuper(field)) {
				continue;
			}
			for (statement in statements(field)) {
				if (isSuperCall(statement)) {
					continue;
				}
				var initialized = initialValueField(statement);
				if (initialized == null) {
					Context.error(RailsDiagnosticText.artifactConstructorBody(kind, field.classType.name), statement.pos);
				} else {
					Context.error(RailsDiagnosticText.artifactInitialValue(kind, field.classType.name + "." + initialized.name), initialized.pos);
				}
				return;
			}
		}
	}

	/** The top-level statements of a constructor body. **/
	public static function statements(field:ClassFuncData):Array<TypedExpr> {
		return switch (unwrapTypedExpr(field.expr).expr) {
			case TBlock(exprs): exprs;
			case _: [field.expr];
		}
	}

	/** True for a `super(...)` constructor call. **/
	public static function isSuperCall(statement:TypedExpr):Bool {
		return unwrapTypedExpr(statement).expr.match(TCall({expr: TConst(TSuper)}, _));
	}

	/**
		True for the assignment that Haxe adds to a constructor for the
		initial value of an instance variable.
	**/
	public static function isInitialValue(statement:TypedExpr):Bool {
		return initialValueField(statement) != null;
	}

	/**
		The instance variable whose initial value `statement` assigns, or null.
		Haxe gives that assignment the position of the variable declaration,
		not of code in the constructor, so the positions tell the two apart.
	**/
	static function initialValueField(statement:TypedExpr):Null<ClassField> {
		return switch (unwrapTypedExpr(statement).expr) {
			case TBinop(OpAssign, target = {expr: TField({expr: TConst(TThis)}, FInstance(_, _, fieldRef))}, _): var field = fieldRef.get(); var declared = Context.getPosInfos(field.pos); var assigned = Context.getPosInfos(target.pos); declared.file == assigned.file && declared.min == assigned.min && declared.max == assigned.max ? field : null;
			case _:
				null;
		}
	}
}
#end
