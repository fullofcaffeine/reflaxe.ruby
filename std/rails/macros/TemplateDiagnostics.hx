package rails.macros;

#if macro
import haxe.macro.Type;
import haxe.macro.TypeTools;
import rails.macros.RailsDiagnosticCodes;

/**
	Message text for the template-reference macros.

	`Template.of`, `Template.layout`, `Component.of`, `ViewMacro` and
	`MailerMacro` each resolve a view class and check render locals. This
	module owns the wording of the errors they share, so that every entry
	point gives the same rule, the same fix and the same example.

	Each message starts with its stable code as a tag (`RailsDiagnosticCodes`),
	then the short rule that the API has always reported. Documentation and
	tests match on that first sentence. The sentences after it say what to
	change.

	The functions only build strings. The caller reports the error at its own
	position.
**/
class TemplateDiagnostics {
	/** `api` is the call as the author wrote it, for example `Template.of/layout`. **/
	public static function notAViewClass(api:String):String {
		return RailsDiagnosticCodes.tag(RailsDiagnosticCodes.NOT_A_VIEW_CLASS)
			+ api
			+ " expects a RailsHx view class reference. Pass the view class itself, for example "
			+ exampleCall(api)
			+ ". For a Rails-owned ERB file, use Template.existing(\"todos/list\").";
	}

	public static function missingTemplatePath(api:String, className:String):String {
		return RailsDiagnosticCodes.tag(RailsDiagnosticCodes.VIEW_CLASS_WITHOUT_TEMPLATE)
			+ api
			+ " expects a class annotated with @:railsTemplate(\"path\"). "
			+ className
			+ " has no @:railsTemplate metadata. Add @:railsTemplate(\"todos/list\") and @:railsTemplateAst(\"render\") to "
			+ className
			+ ", or pass a class that has them.";
	}

	/**
		Explains a render whose locals do not match the contract of the view.

		When both sides are anonymous objects, the message names the missing
		and the unknown locals. That is the common case and the type names
		alone do not show it. For any other pair it prints both types.
		`reference` is the class that carries the contract: `Template` or
		`Component`.
	**/
	public static function localsMismatch(context:String, expected:Type, actual:Type, reference:String = "Template"):String {
		var rule = RailsDiagnosticCodes.tag(RailsDiagnosticCodes.TEMPLATE_LOCALS_MISMATCH)
			+ context
			+ " locals do not match the "
			+ reference
			+ "<TLocals> contract.";
		var expectedFields = anonymousFields(expected);
		var actualFields = anonymousFields(actual);
		if (expectedFields == null || actualFields == null) {
			return rule
				+ " The template expects "
				+ TypeTools.toString(expected)
				+ " and the call passes "
				+ TypeTools.toString(actual)
				+ ".";
		}
		var actualNames = [for (field in actualFields) field.name];
		var expectedNames = [for (field in expectedFields) field.name];
		var missing = [
			for (field in expectedFields)
				if (!field.meta.has(":optional") && actualNames.indexOf(field.name) < 0) field.name
		];
		var unknown = [for (name in actualNames) if (expectedNames.indexOf(name) < 0) name];
		var parts:Array<String> = [];
		if (missing.length > 0) {
			parts.push("Missing: " + missing.join(", ") + ".");
		}
		if (unknown.length > 0) {
			parts.push("Not declared by the template: " + unknown.join(", ") + ".");
		}
		if (parts.length == 0) {
			return rule + " A local has the wrong type. The template expects " + TypeTools.toString(expected) + " and the call passes "
				+ TypeTools.toString(actual) + ".";
		}
		return rule + " " + parts.join(" ") + " Pass exactly the locals that the locals type of the view class declares.";
	}

	/** The locals `names` of a render that the locals type of the view does not declare. `context` is the call, for example `MailerMacro.mailHtml`. **/
	public static function undeclaredLocals(context:String, names:Array<String>):String {
		return RailsDiagnosticCodes.tag(RailsDiagnosticCodes.TEMPLATE_LOCALS_MISMATCH)
			+ context
			+ " passes locals that the template does not declare: "
			+ names.join(", ")
			+ ". The view cannot read them. Remove each one, or add it to the locals type of the view class if the view or its layout reads it.";
	}

	static function anonymousFields(type:Type):Null<Array<ClassField>> {
		return switch (TypeTools.follow(type)) {
			case TAnonymous(anonymous): anonymous.get().fields;
			case _: null;
		}
	}

	static function exampleCall(api:String):String {
		return api == "Component.of" ? "Component.of(TodoCardView)" : "Template.of(TodoListView)";
	}
}
#end
