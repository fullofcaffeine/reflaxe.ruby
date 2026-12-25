package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Expr.Position;
import haxe.macro.Type;
import rails.macros.NestedAttributes;
import reflaxe.ruby.compiler.RubyTypeSnapshots;
import reflaxe.ruby.rails.RailsFormScopePolicy.RailsFormScopeModel;

/** The parts of a `<fields_for>` that the template lowering needs. **/
typedef RailsFieldsForParts = {
	/** The name of the inner form builder, a Ruby local of the template. **/
	final builder:String;

	/** The model that the inputs inside the tag belong to. **/
	final model:RailsFormScopeModel;
}

/**
	`<fields_for name=${Board.a.cards}>`: the inputs of the records of an
	association, inside the form of their owner.

	Rails names these inputs `board[cards_attributes][0][title]` only when the
	form has a record and the model accepts nested attributes. In each other
	case it uses `board[cards][title]`, which no controller expects, and reports
	nothing. So a form without `model` is an error here, and a model that does not
	accept the attributes gives RHX2056. So does an input for `_destroy` when the
	association does not allow it.
**/
class RailsFieldsFor {
	/**
		Checks the association ref of the tag. `field` is its Ruby name, and `used`
		has the Ruby locals of the template.
	**/
	public static function read(association:TypedExpr, field:String, formHasRecord:Bool, used:Array<String>):RailsFieldsForParts {
		if (!formHasRecord) {
			Context.error("<fields_for> needs a <form_with model=${record}> around it. Without a record, Rails does not give the inputs the names of nested attributes.",
				association.pos);
		}
		var models = modelsOf(association);
		if (models == null) {
			Context.error("<fields_for name=...> must be a generated association ref such as Board.a.cards.", association.pos);
		}
		var warn = (text:String, pos:Position) -> Context.warning(text, pos);
		var owner = RubyTypeSnapshots.classOf(models.owner);
		var reported = NestedAttributes.checkUse(owner, field + "_attributes", [], association.pos, warn);
		var name = RailsInflections.singularize(field) + "_form";
		while (used.contains(name)) {
			name += "_fields";
		}
		return {
			builder: name,
			model: {
				path: models.target.toString(),
				isNested: true,
				// When the model accepts no attributes, the first report covers the input.
				checkDestroy: reported ? null : pos -> {
					NestedAttributes.checkUse(owner, field + "_attributes", [{name: "_destroy", pos: pos}], pos, warn);
				}
			}
		};
	}

	/** The type parameters of the ref. The typer can put a cast around it. **/
	static function modelsOf(expr:TypedExpr):Null<{owner:Ref<ClassType>, target:Ref<ClassType>}> {
		return switch (expr.t) {
			case TAbstract(_.toString() => "rails.active_record.Association", [Context.follow(_) => TInst(owner, _), Context.follow(_) => TInst(target, _)]):
				{owner: owner, target: target};
			case _:
				switch (expr.expr) {
					case TMeta(_, inner) | TParenthesis(inner) | TCast(inner, _): modelsOf(inner);
					case _: null;
				}
		}
	}
}
#end
