package rails.active_record;

import haxe.macro.Expr;
#if macro
import haxe.macro.Context;
import haxe.macro.TypeTools;
import rails.macros.QueryRefs;
import reflaxe.macros.UserCode;
#end

/**
	The values of one nested record, before Rails builds it.

	A model that accepts nested attributes can ignore some of the records of a
	request. The method that `rejectIf` names gets the values and returns true for
	a record to ignore:

	```haxe
	@:hasMany
	@:acceptsNestedAttributes({rejectIf: withoutTitle})
	public var cards:HasMany<Card>;

	function withoutTitle(values:NestedValues<Card>):Bool {
		return values.isBlank(Card.f.title);
	}
	```

	A value comes from a form as text or from Haxe code with the type of its
	column, so this class does not give the value itself.
**/
#if !macro @:native("ActiveSupport::HashWithIndifferentAccess") extern #end class NestedValues<TModel> {
	/** `values.isBlank(Card.f.title)` emits `values["title"].blank?`: true for no value, `null`, `false`, or only white space. **/
	public macro function isBlank(self:Expr, field:Expr):Expr {
		return UserCode.expand(() -> {
			var typed = UserCode.typeExpr(field);
			var name = QueryRefs.columnName(typed);
			switch [Context.follow(UserCode.typeof(self)), Context.follow(typed.t)] {
				case [TInst(_, [model]), TAbstract(_, params)] if (name != null && params.length > 0):
					if (!Context.unify(params[0], model)) {
						Context.error('isBlank: the values are of a ${TypeTools.toString(model)}, but the field belongs to ${TypeTools.toString(params[0])}.',
							field.pos);
					}
				case _:
					Context.error("isBlank expects a field of the nested model, for example Card.f.title.", field.pos);
			}
			return macro @:pos(field.pos) rails.active_record.NestedValues.NestedValueFragments.isBlank($self, $v{QueryRefs.rubyName(name)});
		});
	}
}

#if !macro
/**
	Only for the expansion of `isBlank`. The template is fixed here, and the name
	is a checked column. ActiveSupport gives `blank?` to each object, also to `nil`.
**/
@:rubyNoEmit
@:rubyAllowRaw
@:noCompletion
extern class NestedValueFragments {
	@:rubyExtensionExpr({schema: 1, template: "{0}[{1}].blank?"})
	static function isBlank<TModel>(values:NestedValues<TModel>, attribute:String):Bool;
}
#end
