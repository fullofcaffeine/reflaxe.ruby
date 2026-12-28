package rails.macros;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;
import reflaxe.macros.UserCode;

/**
	`@:broadcastsRefreshes` on a `@:railsModel`: after each commit, the open pages
	that show the record load their content again (a Turbo page refresh).

	| Place | Ruby | Stream |
	| --- | --- | --- |
	| a `@:belongsTo` or `@:hasOne` field | `broadcasts_refreshes_to :board` | the other record |
	| a method that returns a `StreamName` | `broadcasts_refreshes_to :changes` | the returned name |
	| the class | `broadcasts_refreshes` | the record; for a new one, the plural model name |

	turbo-rails owns the callbacks, the job and the debounce. RailsHx checks only
	that the name leads to a stream. Rails itself accepts any symbol, and a wrong
	one sends to a stream that no page can subscribe to, or fails after the commit.

	`validateField` and `validateClass` run in the model macro. `lines` runs at
	generation time, because only then the return type of a method is known.
**/
class ModelBroadcasts {
	public static inline final META = ":broadcastsRefreshes";

	/** Checks the metadata on one field. `association` is `:belongsTo`, `:hasOne`, `:hasMany` or empty. **/
	public static function validateField(field:Field, meta:MetadataEntry, association:String):Void {
		noArguments(meta);
		switch (field.kind) {
			case FFun(fun):
				if (field.name == "new" || (field.access ?? []).contains(AStatic)) {
					UserCode.fail("@:broadcastsRefreshes needs an instance method. Rails calls it for the record that was saved.", meta.pos);
				}
				if (fun.args.length > 0) {
					UserCode.fail("@:broadcastsRefreshes methods must not declare arguments. Rails calls the method without arguments.", meta.pos);
				}
			case _:
				if (association == ":hasMany") {
					UserCode.fail("@:broadcastsRefreshes cannot stand on @:hasMany, because a list of records is not one stream. "
						+ "Put it on the @:belongsTo field of the other model.",
						meta.pos);
				}
				if (association == "") {
					UserCode.fail("@:broadcastsRefreshes belongs on the model, on a @:belongsTo or @:hasOne field, or on a method that returns a StreamName.",
						meta.pos);
				}
		}
	}

	/** Checks the metadata on the class. **/
	public static function validateClass(model:ClassType):Void {
		for (meta in model.meta.extract(META)) {
			noArguments(meta);
		}
		if (model.isExtern && model.meta.has(META)) {
			UserCode.fail("@:broadcastsRefreshes has no effect on the Rails-owned model "
				+ model.name
				+ ", because RailsHx writes no Ruby for it. Write broadcasts_refreshes in the Ruby class.",
				model.pos);
		}
	}

	/** The Ruby lines of an emitted model. `rubyName` gives the name of a field in Ruby. **/
	public static function lines(model:ClassType, fields:Array<ClassField>, rubyName:String->String):Array<String> {
		var result = model.meta.has(META) ? ["broadcasts_refreshes"] : [];
		for (field in fields) {
			if (!field.meta.has(META)) {
				continue;
			}
			switch (Context.follow(field.type)) {
				case TFun(_, returned) if (!isStreamName(returned)):
					Context.error("@:broadcastsRefreshes needs a method that returns a rails.turbo.StreamName, for example StreamName.record(board).",
						field.pos);
				case _:
					result.push("broadcasts_refreshes_to :" + rubyName(field.name));
			}
		}
		return result;
	}

	static function isStreamName(type:Type):Bool {
		return switch (type) {
			case TAbstract(_.get() => {pack: ["rails", "turbo"], name: "StreamName"}, _): true;
			// A method can return null. The job of turbo-rails then broadcasts nothing.
			case TAbstract(_.get() => {pack: [], name: "Null"}, [inner]): isStreamName(inner);
			case TType(_, _) | TLazy(_) | TMono(_): isStreamName(Context.follow(type, true));
			case _: false;
		}
	}

	static function noArguments(meta:MetadataEntry):Void {
		if (meta.params != null && meta.params.length > 0) {
			UserCode.fail("@:broadcastsRefreshes takes no arguments. Its place names the stream: the model, an association, or a method that returns a StreamName.",
				meta.params[0].pos);
		}
	}
}
#end
