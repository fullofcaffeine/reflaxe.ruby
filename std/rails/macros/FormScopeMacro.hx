package rails.macros;

import haxe.macro.Expr;
#if macro
import haxe.macro.Context;
import haxe.macro.Type;
import haxe.macro.TypeTools;
import reflaxe.macros.UserCode;
#end

/**
	The params scope of a record-bound form: `<form_with model=${record} ...>`.

	`RailsInlineMarkup` rewrites markup before Haxe knows the type of a local
	variable, such as the `user` of `<for ${user in locals.users}>`. So it puts a
	call of this class in the `scope` argument of `HtmlNode.FormWithModel`, and
	Haxe expands that call when it types the form. The expansion is the scope
	expression only, so nothing of this class reaches the generated ERB.
**/
class FormScopeMacro {
	/**
		`<form_with model=${user}>` without `scope`: `User.railsParamKey`, read from
		the type of the record. It is the key that `ParamsMacro.requirePermit` and
		`RequestParams.model` use for the same model.
	**/
	public static macro function ofRecord(record:Expr):Expr {
		#if macro
		return UserCode.expand(() -> {
			var type = withoutNull(UserCode.typeof(record));
			var model = modelOf(type);
			if (model == null) {
				UserCode.reject(RailsDiagnosticCodes.tag(RailsDiagnosticCodes.FORM_MODEL_SCOPE)
					+ "<form_with> cannot derive scope from its model: the record has the type "
					+ typeName(type)
					+ ", which is not a @:railsModel class. Pass a record of a model class, or write the scope, for example scope=${Todo.railsParamKey}.",
					record);
			}
			return keyOf(model, record.pos);
		});
		#else
		return macro null;
		#end
	}

	/**
		`<form_with model=${user} scope=${Todo.railsParamKey}>`: the scope as the
		author wrote it. `HtmlNode.FormWithModel<TModel>` already rejects a scope of
		another model, with a type error that does not name the form. This reports
		the same mistake first, in terms of the tag. It never refuses a form that
		the constructor accepts, and it leaves every other error to Haxe.
	**/
	public static macro function checked(record:Expr, scope:Expr):Expr {
		#if macro
		try {
			var model = modelOf(withoutNull(UserCode.typeof(record)));
			var scoped = keyModel(UserCode.typeof(scope));
			if (model != null && scoped != null && pathOf(model) != pathOf(scoped) && !constructorAccepts(record, scope)) {
				Context.error(RailsDiagnosticCodes.tag(RailsDiagnosticCodes.FORM_MODEL_SCOPE)
					+ "<form_with> binds a "
					+ pathOf(model)
					+ " record, but its scope is the param key of "
					+ pathOf(scoped)
					+ ". Rails would fill the inputs from the "
					+ model.name
					+ " and post them as the params of a "
					+ scoped.name
					+ ". Remove scope to derive it from the record, write scope=${"
					+ model.name
					+ ".railsParamKey}, or pass a "
					+ scoped.name
					+ " as model.",
					scope.pos);
			}
		} catch (_:UserCodeError) {
			// Haxe types both expressions again as arguments of the constructor and
			// reports the error with all its messages.
		}
		return scope;
		#else
		return macro null;
		#end
	}

	#if macro
	/** The model class of a record type, or null. A class with the generated `railsParamKey` is a model. **/
	static function modelOf(type:Type):Null<ClassType> {
		return switch (type) {
			case TInst(_.get() => model, _) if (Lambda.exists(model.statics.get(), field -> field.name == "railsParamKey")): model;
			case _: null;
		}
	}

	/** The model class of a `ModelKey<TModel>` scope, or null for a String scope, which names no model. **/
	static function keyModel(type:Type):Null<ClassType> {
		return switch (type) {
			case TLazy(lazy): keyModel(lazy());
			case TAbstract(_.toString() => "rails.active_record.ModelKey", [model]):
				switch (withoutNull(model)) {
					case TInst(_.get() => owner, _): owner;
					case _: null;
				}
			case _: null;
		}
	}

	static function constructorAccepts(record:Expr, scope:Expr):Bool {
		return try {
			Context.typeof(macro rails.action_view.HtmlNode.FormWithModel($record, "", $scope, [], []));
			true;
		} catch (_:haxe.macro.Expr.Error) {
			false;
		}
	}

	/** `Context.follow` keeps `Null<T>`, because it is an abstract. **/
	static function withoutNull(type:Type):Type {
		return switch (Context.follow(type)) {
			case TAbstract(_.toString() => "Null", [inner]): withoutNull(inner);
			case followed: followed;
		}
	}

	static function keyOf(model:ClassType, pos:Position):Expr {
		var path = model.module.split(".");
		if (path[path.length - 1] != model.name) {
			path.push(model.name);
		}
		return macro @:pos(pos) $p{path.concat(["railsParamKey"])};
	}

	static function pathOf(model:ClassType):String {
		return model.pack.concat([model.name]).join(".");
	}

	static function typeName(type:Type):String {
		return switch (type) {
			case TMono(_): "Unknown";
			case _: TypeTools.toString(type);
		}
	}
	#end
}
