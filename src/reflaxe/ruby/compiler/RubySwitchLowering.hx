package reflaxe.ruby.compiler;

#if (macro || reflaxe_runtime)
import haxe.macro.Type;
import haxe.macro.TypeTools;
import reflaxe.ruby.ast.RubyAST.RubyCaseBranch;
import reflaxe.ruby.ast.RubyAST.RubyExpr;
import reflaxe.ruby.ast.RubyAST.RubyStatement;
import reflaxe.ruby.compiler.RubyValueTailLowering.RubyValueTailBody;
import reflaxe.ruby.compiler.RubyValueTailLowering.RubyValueTailCase;

/**
	Lowers a typed Haxe `switch` to a Ruby `case`.

	Ruby `case subject` / `when value` asks `value === subject`. For a number, a
	String, or an enum constructor index that is the Haxe comparison. For a class
	or enum type it is not: `String === subject` asks whether the subject is an
	instance of String, so a `switch` on a `Class<T>` value would never match.

	A `switch` that compares type values therefore becomes a `case` without a
	subject, where each `when` holds an explicit `subject == Type`:

	```ruby
	case
	when type == String
	  "string"
	when type == Array, type == Hash
	  "collection"
	else
	  "other"
	end
	```

	`==` is the comparison `RubyEqualityLowering` chooses for `Class` and `Enum`
	operands (Ruby `Module#==` is identity), so a `switch` and an `if` chain agree.
**/
class RubySwitchLowering {
	/**
		Builds the Ruby `case` for one `switch`.

		`allocateLocal` names the local that holds the subject when the subject is
		compared more than once and is not already a plain local.
	**/
	public static function compile(switchExpr:TypedExpr, cases:Array<RubyValueTailCase>, edef:Null<TypedExpr>, compileExpr:TypedExpr->RubyExpr,
			compileBody:RubyValueTailBody, allocateLocal:String->String):RubyExpr {
		switch (switchExpr.expr) {
			case TEnumIndex(enumExpr):
				var scrutinee = RubyMember(compileExpr(enumExpr), "__hx_index");
				var branches = [
					for (branch in cases)
						{values: [for (value in branch.values) compileExpr(value)], body: compileBody(branch.expr)}
				];
				return RubyCase(scrutinee, branches, edef == null ? null : compileBody(edef));
			case _:
		}
		var scrutinee = compileExpr(switchExpr);
		if (comparesTypeValues(switchExpr, cases)) {
			return compileEqualityCase(scrutinee, cases, edef, compileExpr, compileBody, allocateLocal);
		}
		var branches = [
			for (branch in cases)
				{values: [for (value in branch.values) compileCaseValue(value, compileExpr)], body: compileBody(branch.expr)}
		];
		return RubyCase(scrutinee, branches, edef == null ? null : compileBody(edef));
	}

	static function compileCaseValue(value:TypedExpr, compileExpr:TypedExpr->RubyExpr):RubyExpr {
		return switch (value.expr) {
			case TField(_, FEnum(_, field)): RubyString(field.name);
			case _: compileExpr(value);
		}
	}

	/**
		Builds the `case` without a subject. A subject that is not a plain local
		is stored first, so it is evaluated one time as in Haxe.
	**/
	static function compileEqualityCase(scrutinee:RubyExpr, cases:Array<RubyValueTailCase>, edef:Null<TypedExpr>, compileExpr:TypedExpr->RubyExpr,
			compileBody:RubyValueTailBody, allocateLocal:String->String):RubyExpr {
		var subject = scrutinee;
		var prelude:Array<RubyStatement> = [];
		if (!scrutinee.match(RubyLocal(_))) {
			subject = RubyLocal(allocateLocal("subject"));
			prelude.push(RubyAssign(subject, scrutinee));
		}
		var branches:Array<RubyCaseBranch> = [];
		for (branch in cases) {
			var conditions = [
				for (value in branch.values)
					RubyBinary("==", subject, compileCaseValue(value, compileExpr))
			];
			branches.push({values: conditions, body: compileBody(branch.expr)});
		}
		var equalityCase = RubyCase(null, branches, edef == null ? null : compileBody(edef));
		return prelude.length == 0 ? equalityCase : RubyBegin(prelude.concat([RubyExprStatement(equalityCase)]));
	}

	/** Reports whether the subject or a case value is a class or enum type. **/
	static function comparesTypeValues(switchExpr:TypedExpr, cases:Array<RubyValueTailCase>):Bool {
		if (isTypeValueType(switchExpr.t)) {
			return true;
		}
		for (branch in cases) {
			for (value in branch.values) {
				if (isTypeExpr(value)) {
					return true;
				}
			}
		}
		return false;
	}

	static function isTypeExpr(expr:TypedExpr):Bool {
		return switch (expr.expr) {
			case TTypeExpr(_): true;
			case TParenthesis(inner) | TMeta(_, inner) | TCast(inner, null): isTypeExpr(inner);
			case _: false;
		}
	}

	static function isTypeValueType(type:Type):Bool {
		return switch (TypeTools.follow(type)) {
			case TAbstract(abstractRef, params):
				var abstractType = abstractRef.get();
				if (abstractType.pack.length != 0) {
					false;
				} else {
					switch (abstractType.name) {
						case "Class" | "Enum": true;
						case "Null": isTypeValueType(params[0]);
						case _: false;
					}
				}
			case _: false;
		}
	}
}
#end
