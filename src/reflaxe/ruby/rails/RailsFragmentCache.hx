package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Type;
import haxe.macro.Type.TypedExpr;
import haxe.macro.TypedExprTools;
import reflaxe.ruby.compiler.RubyMetadataLiterals.unwrapTypedExpr as unwrap;
import reflaxe.ruby.compiler.RubyTypeSnapshots;
import reflaxe.ruby.naming.RubyNaming;

/**
	Lowers `<cache key=${board}>...</cache>` to `<% cache board do %>...<% end %>`.

	Rails adds a digest of the template and of its partials to the key. Two
	mistakes in a key show an old page, and Rails reports neither. They are
	compile errors: a model without `updated_at`, whose key is the same after each
	change, and a key without the locale around a translated text, which shows the
	language of the first visitor to everyone.
**/
class RailsFragmentCache {
	public static function lower(params:Array<TypedExpr>, print:TypedExpr->String, child:TypedExpr->String):String {
		switch (params) {
			case [key, options, {expr: TArrayDecl(children)}]:
				checkRecords(key, key);
				if (!hasLocale(key)) {
					for (node in children) {
						checkLocale(node);
					}
				}
				var out = "<% cache " + print(key);
				switch (unwrap(options).expr) {
					case TObjectDecl(fields):
						for (field in fields) {
							out += ", " + RubyNaming.toMethodName(field.name) + ": " + print(field.expr);
						}
					case _:
				}
				return out + " do %>" + [for (node in children) child(node)].join("") + "<% end %>";
			case _:
				Context.error("HtmlNode.Cache expects key, options, and an array literal of children.", params[0].pos);
				return "";
		}
	}

	static function checkRecords(part:TypedExpr, key:TypedExpr):Void {
		var value = unwrap(part);
		switch (value.expr) {
			case TArrayDecl(parts):
				for (part in parts) {
					checkRecords(part, key);
				}
			case _:
				var model = switch (Context.follow(value.t)) {
					case TInst(_.toString() => "rails.active_record.Relation", [model, _]): Context.follow(model);
					case found: found;
				}
				switch (model) {
					case TInst(ref, _):
						var found = RubyTypeSnapshots.classOf(ref);
						if (found.meta.has(":railsModel") && !isTimestamped(found)) {
							Context.error(RailsDiagnosticText.cacheKeyWithoutTimestamp(found.name), key.pos);
						}
					case _:
				}
		}
	}

	static function isTimestamped(model:ClassType):Bool {
		return model.meta.has(":railsTimestamps")
			|| Lambda.exists(model.fields.get(), field -> field.name == "updatedAt" || field.name == "updatedOn");
	}

	static function hasLocale(key:TypedExpr):Bool {
		var found = false;
		function visit(expr:TypedExpr):Void {
			found = found || expr.t.match(TAbstract(_.toString() => "rails.i18n.Locale", _));
			TypedExprTools.iter(expr, visit);
		}
		visit(key);
		return found;
	}

	static function checkLocale(node:TypedExpr):Void {
		if (RailsTranslationCalls.readsLocale(node)) {
			Context.error(RailsDiagnosticText.cacheKeyWithoutLocale(), node.pos);
		}
		TypedExprTools.iter(node, checkLocale);
	}
}
#end
