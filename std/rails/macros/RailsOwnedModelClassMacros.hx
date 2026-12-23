package rails.macros;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type.ClassType;
import reflaxe.macros.TypingWarnings;
import reflaxe.macros.UserCode;
import reflaxe.ruby.rails.RailsArtifactNamespace;

/**
	Reports a Rails class macro on a Rails-owned model (RHX2046).

	Why: `@:railsClassMacro("acts_as_list", [...])` writes one line in the
	generated `app/models/*.rb`. An `extern` `@:railsModel` has no generated
	file, so the line went nowhere and nothing said so. A companion layer whose
	metadata stands for a class macro calls `report` itself.

	What: a warning, because such code compiled in earlier 1.x releases and is
	correct when the Ruby model already has the macro.
	`-D reflaxe_ruby_strict_rails_owned_models` makes it an error.
**/
class RailsOwnedModelClassMacros {
	public static inline final STRICT_DEFINE = "reflaxe_ruby_strict_rails_owned_models";

	/** Reports each `@:railsClassMacro` that the author wrote on an `extern` model. **/
	public static function check(model:ClassType):Void {
		for (entry in model.meta.extract(":railsClassMacro")) {
			var method = switch (entry.params) {
				case [{expr: EConst(CString(name, _))}, _]: name;
				case _: "the class macro";
			}
			report(model, "@:railsClassMacro", method, entry.pos);
		}
	}

	/** `metadata` is what the author wrote, and `rubyMacro` is the Ruby class macro that it stands for. **/
	public static function report(model:ClassType, metadata:String, rubyMacro:String, pos:Position):Void {
		var path = RailsArtifactNamespace.outputPath(model.pack, "models", model.name);
		var message = RailsDiagnosticCodes.tag(RailsDiagnosticCodes.RAILS_OWNED_MODEL_CLASS_MACRO)
			+ metadata
			+ " adds nothing to "
			+ path
			+ ": "
			+ model.name
			+ " is a Rails-owned model (`extern` with @:railsModel), so RailsHx emits no Ruby for it. Call `"
			+ rubyMacro
			+ "` in that file and remove the metadata here.";
		if (Context.defined(STRICT_DEFINE)) {
			UserCode.fail(message, pos);
		} else {
			TypingWarnings.warn(message + " Define " + STRICT_DEFINE + " to make this an error.", pos);
		}
	}
}
#end
