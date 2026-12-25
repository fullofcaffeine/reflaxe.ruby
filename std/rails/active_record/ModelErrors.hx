package rails.active_record;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.TypeTools;
import rails.macros.QueryRefs;
import reflaxe.macros.EditorRequest;
import reflaxe.macros.UserCode;
#else
import haxe.macro.Expr;
#end

/**
	The validation errors of a record (`ActiveModel::Errors`).

	A `@:validate` method of a model adds an error when a rule fails, and Rails
	then does not save the record:

	```haxe
	import rails.active_record.ModelErrors.errors;

	@:validate
	function checkDates():Void {
		if (endsOn < startsOn) {
			errors(this).add(Trip.f.endsOn, "is before the start");
		}
	}
	```
**/
#if !macro extern #end class ModelErrors<TModel> {
	#if !macro
	/** `record.errors` **/
	public static inline function errors<TModel>(record:Base<TModel>):ModelErrors<TModel> {
		// `Base` does not declare `errors`, because a model of an app can already
		// have a field with that name. The cast stays in this function.
		return (cast record : RecordWithErrors<TModel>).errors;
	}

	/** The call that `add` emits. **/
	@:native("add")
	@:noCompletion
	public function addMessage(attribute:ruby.Symbol, message:String):Void;

	/** The messages with the name of their attribute, such as "Title can't be blank". Each message is one entry. **/
	@:native("full_messages")
	public function fullMessages():Array<String>;
	#end

	/**
		`errors(this).add(Todo.f.title, "is too long")` emits
		`errors.add(:title, "is too long")`.

		The attribute is a field of the same model. In Rails, a misspelled name
		compiles, and `NoMethodError` comes when the message is read. Rails puts
		the name of the attribute before the message in `full_messages`.
	**/
	public macro function add(self:Expr, attribute:Expr, ?message:ExprOf<String>):Expr {
		var unfinished = EditorRequest.unfinishedCall(message, "message:ExprOf<String>", [attribute]);
		if (unfinished != null) {
			return unfinished;
		}
		return UserCode.expand(() -> {
			var typed = UserCode.typeExpr(attribute);
			var name = QueryRefs.columnName(typed);
			switch [Context.follow(UserCode.typeof(self)), Context.follow(typed.t)] {
				case [TInst(_, [model]), TAbstract(_, params)] if (name != null && params.length > 0):
					if (!Context.unify(params[0], model)) {
						Context.error('errors(record).add: the record is a ${TypeTools.toString(model)}, but the field belongs to ${TypeTools.toString(params[0])}.',
							attribute.pos);
					}
				case _:
					Context.error("errors(record).add expects a field of the model, for example Todo.f.title.", attribute.pos);
			}
			return macro $self.addMessage($v{QueryRefs.rubyName(name)}, $message);
		});
	}
}

#if !macro
private extern class RecordWithErrors<TModel> {
	public var errors(default, never):ModelErrors<TModel>;
}
#end
