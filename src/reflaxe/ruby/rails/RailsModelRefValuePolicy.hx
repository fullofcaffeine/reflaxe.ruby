package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Type.TypedExpr;
import reflaxe.ruby.compiler.RubyMetadataLiterals.unwrapTypedExpr as unwrap;
import reflaxe.ruby.naming.RubyNaming;

/** The model and the name of a compile-time static; see `RailsModelRefValuePolicy.compileTimeStatic`. **/
private typedef CompileTimeStatic = {
	final model:String;
	final name:String;
}

/**
	Fail-closed policy for a model registry ref that ordinary code uses as a
	value.

	`ModelMacro` gives each model the ref tables `fields`, `f`,
	`associations`, `a` and `attachments`. They carry `@:rubyNoEmit`: the
	tables exist for typing, and the Ruby model has no `Todo.f`. The typed
	APIs (`where`, `order`, `pluck`, `joins`, the params macros, the HHX field
	tags) read the Rails name from the `@:railsField`, `@:railsAssociation` or
	`@:railsAttachment` metadata of the ref and never compile the ref itself.

	The ref abstracts unify with `String`, so Haxe also accepts
	`var column:String = Todo.f.title`, `Todo.f.title.name`, a ref passed to a
	function that is not one of those APIs, and `var table = Todo.f`. Each one
	reached general value lowering and became a read of the missing table
	(`HXRuby.value_field(Todo.f, "title")`), which fails in Ruby with
	`NoMethodError`.

	`reject` is the one rule: a read of a compile-time static of a
	`@:railsModel` class that reaches `RubyCompiler.compileExpr` is a compile
	error. The typed APIs are not affected, because their lowerings consume
	the ref before that point. `RailsTemplateRefPolicy` is the matching rule
	for the printed positions of an HHX template and owns the ref detection.

	The inline refs (`Todo.titleField`) are not part of this rule: Haxe
	replaces each one with its column name before the compiler sees it, so it
	is a working String value.
**/
class RailsModelRefValuePolicy {
	/**
		Reports `expr` when it reads a ref table of a model, or a member of
		one, and returns true so that the caller can stop lowering. Returns
		false for every other expression. `expr` must be a `TField`.
	**/
	public static function reject(expr:TypedExpr):Bool {
		switch (expr.expr) {
			case TField(target, FAnon(_)):
				var table = compileTimeStatic(target);
				if (table == null) {
					return false;
				}
				var path = table.model + "." + table.name + ".";
				var ref = RailsTemplateRefPolicy.modelRef(expr);
				if (ref == null) {
					Context.error("`"
						+ path
						+ "...` cannot be used as a value: "
						+ REASON
						+ " Pass a ref to a typed API such as where, order, pluck or joins.",
						expr.pos);
					return true;
				}
				Context.error("The model "
					+ ref.kind
					+ " ref `"
					+ path
					+ ref.name
					+ "` cannot be used as a value: "
					+ REASON
					+
					" Pass the ref directly to a typed API (where, order, pluck, joins, requirePermit, an HHX field tag), or use the Rails name as a String: \""
					+ RubyNaming.toMethodName(ref.name)
					+ "\".",
					expr.pos);
				return true;
			case TField(_, _):
				var table = compileTimeStatic(expr);
				if (table == null) {
					return RailsTranslationCalls.rejectValue(expr);
				}
				Context.error("`"
					+ table.model
					+ "."
					+ table.name
					+ "` cannot be used as a value: "
					+ REASON
					+ " Read one ref from it and pass that ref directly to a typed API such as where, order, pluck or joins.",
					expr.pos);
				return true;
			case _:
				return false;
		}
	}

	static final REASON = "the ref tables of a model exist at compile time only and are not in the generated Ruby model, so the read would fail in Rails with NoMethodError.";

	/** The static that `expr` reads, when it is a `@:rubyNoEmit` static of a `@:railsModel` class; otherwise null. **/
	static function compileTimeStatic(expr:TypedExpr):Null<CompileTimeStatic> {
		return switch (unwrap(expr).expr) {
			case TField(_, FStatic(classRef, fieldRef)):
				var field = fieldRef.get();
				if (!field.meta.has(":rubyNoEmit")) {
					null;
				} else {
					var classType = classRef.get();
					classType.meta.has(":railsModel") ? {model: classType.name, name: field.name} : null;
				}
			case _:
				null;
		}
	}
}
#end
