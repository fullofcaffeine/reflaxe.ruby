package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Type.ClassType;
import haxe.macro.Type.FieldAccess;
import haxe.macro.Type.Ref;
import reflaxe.ruby.compiler.RubySpecialCalls.RubyCallMatcher;
import reflaxe.ruby.compiler.RubyTypeSnapshots;

/**
	Decides whether a call such as `x.where(...)` can be a call of ActiveRecord.

	Why: the relation matcher finds its calls by their name, and `create`,
	`exists`, `order` or `transaction` are also good names in other code. A
	method that is written in Haxe runs as it is written: `store.exists()` is not
	`exists?`, and a structure argument keeps the names of its fields.

	So the declaration of the method decides. ActiveRecord methods come from the
	`rails` package, from an `extern` class that an app writes for a Ruby class,
	or from a stub that `ModelMacro` adds to a model. A value without a known
	class (`Dynamic`) can be a relation, as in earlier releases.
**/
class RailsActiveRecordOwner {
	/** `lower` for the calls that can be calls of ActiveRecord; every other call stays an ordinary call. **/
	public static function only(lower:RubyCallMatcher):RubyCallMatcher {
		return (callee, params) -> switch (callee.expr) {
			case TField(_, access) if (declaredInRuby(access)): lower(callee, params);
			case _: null;
		}
	}

	static function declaredInRuby(access:FieldAccess):Bool {
		return switch (access) {
			case FStatic(owner, field): isRuby(owner, field.toString(), field.get().meta.has(":rubyExternStub"));
			case FInstance(owner, _, field) | FClosure({c: owner}, field): isRuby(owner, field.toString(), field.get().meta.has(":rubyExternStub"));
			case FDynamic(_): true;
			case FAnon(_) | FClosure(null, _) | FEnum(_, _): false;
		}
	}

	static function isRuby(owner:Ref<ClassType>, name:String, isStub:Bool):Bool {
		if (isStub) {
			return true;
		}
		// The method can be that of a Ruby class above the class of the value.
		var type = RubyTypeSnapshots.classOf(owner);
		while (!declares(type, name) && type.superClass != null) {
			type = RubyTypeSnapshots.classOf(type.superClass.t);
		}
		return type.isExtern || type.pack[0] == "rails";
	}

	static function declares(type:ClassType, name:String):Bool {
		return Lambda.exists(type.fields.get(), field -> field.name == name)
			|| Lambda.exists(type.statics.get(), field -> field.name == name);
	}
}
#end
