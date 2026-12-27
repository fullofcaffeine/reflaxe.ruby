package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Type.TypedExpr;
import reflaxe.ruby.compiler.RubyMetadataLiterals.metaStringParam;
import reflaxe.ruby.compiler.RubyMetadataLiterals.unwrapTypedExpr as unwrap;

/** The kind and the Rails name of a model registry ref; see `RailsTemplateRefPolicy.modelRef`. **/
private typedef ModelRef = {
	final kind:String;
	final name:String;
}

/**
	Fail-closed policy for a model registry ref that reaches a printed value of
	a `@:railsTemplateAst` body.

	`Todo.f.title`, `Todo.fields.title`, `Todo.titleField`,
	`Todo.attachments.cover` and the association refs are compile-time names.
	`ModelMacro` marks each one with `@:railsField`, `@:railsAttachment` or
	`@:railsAssociation`, and a field tag reads the Rails name from that
	metadata (`<text_field name=${Todo.f.title} />` emits `:title`). The
	registry itself has no Ruby form. The ref abstracts unify with `String`, so
	Haxe also accepts a ref as a label or as element text, and the template
	printer would then write the Haxe path as Ruby (`form.submit Todo.f.title`).
	That is a `NameError` at render time, or a call on an unrelated Ruby
	constant that has the same name.

	A column ref has no clear meaning as text: the Rails label of a column is
	a translation (`human_attribute_name`), not the column name. So a ref in a
	printed position is a compile error, in two layers:

	- `checkLabel` runs in the typed walk of `RailsTemplateSinkPolicy`, before
	  lowering. It covers the label positions and names the tag.
	- `rejectPrinted` is the backstop inside the template printer. It covers
	  every other printed position: element text, attribute values, helper
	  arguments and operands of a larger expression.

	Neither check changes the tree or emits Ruby.
**/
class RailsTemplateRefPolicy {
	// HtmlNode constructor => index of its label argument and the tag
	// position that the diagnostic names.
	static final LABELS = [
		"FormSubmit" => {index: 0, sink: "<submit> text"},
		"FormLabel" => {index: 1, sink: "<field_label> text"},
		"LinkTo" => {index: 0, sink: "<link_to> text"},
		"ButtonTo" => {index: 0, sink: "<button_to> text"},
		"SubmitTag" => {index: 0, sink: "<submit_tag> value"},
		"ButtonTag" => {index: 0, sink: "<button_tag> text"},
		"MailTo" => {index: 1, sink: "<mail_to> text"},
		"PhoneTo" => {index: 1, sink: "<phone_to> text"},
		"SmsTo" => {index: 1, sink: "<sms_to> text"},
		"TimeTag" => {index: 1, sink: "<time_tag> text"}
	];

	/** Reports a model registry ref used as the label of the `HtmlNode` constructor `nodeName`. **/
	public static function checkLabel(nodeName:String, params:Array<TypedExpr>):Void {
		var label = LABELS.get(nodeName);
		if (label == null || label.index >= params.length) {
			return;
		}
		var value = params[label.index];
		var ref = modelRef(value);
		if (ref != null) {
			Context.error("Rails HHX " + label.sink + " cannot be " + describe(ref) + ": " + REASON + " Pass the label as a String, for example text=\""
				+ humanize(ref.name) + "\".",
				value.pos);
		}
	}

	/**
		Reports a model registry ref, or a text of a locale file without its
		call, that the template printer is about to write as Ruby, and returns
		true so the caller can stop printing. Returns false for every other
		expression.
	**/
	public static function rejectPrinted(expr:TypedExpr):Bool {
		var ref = modelRef(expr);
		if (ref == null) {
			return RailsTranslationCalls.rejectValue(expr);
		}
		Context.error("Rails HHX cannot print "
			+ describe(ref)
			+ " inside a text or attribute expression: "
			+ REASON
			+ " Write the text as a String, for example \""
			+ humanize(ref.name)
			+ "\", or pass the ref to a tag attribute that takes one, such as <text_field name=${...} />.",
			expr.pos);
		return true;
	}

	static final REASON = "a ref names a column, attachment or association for the compiler and has no Ruby value, so the generated ERB would call a constant path that Rails does not have.";

	static function describe(ref:ModelRef):String {
		return "the model " + ref.kind + " ref \"" + ref.name + "\"";
	}

	/** `passwordConfirmation` and `password_confirmation` both become `Password confirmation`, the shape of a Rails label. **/
	static function humanize(name:String):String {
		var words = ~/([a-z0-9])([A-Z])/g.replace(name, "$1 $2").split("_").join(" ").toLowerCase();
		return words.charAt(0).toUpperCase() + words.substr(1);
	}

	/**
		The ref that `expr` reads, or null when `expr` is not a direct read of a
		model registry member. `RailsModelRefValuePolicy` uses the same detection
		for refs outside templates.
	**/
	public static function modelRef(expr:TypedExpr):Null<ModelRef> {
		var meta = switch (unwrap(expr).expr) {
			case TField(_, FInstance(_, _, field) | FStatic(_, field) | FAnon(field) | FClosure(_, field)): field.get().meta;
			case _: null;
		}
		if (meta == null) {
			return null;
		}
		for (kind in [
			"field" => ":railsField",
			"attachment" => ":railsAttachment",
			"association" => ":railsAssociation"
		].keyValueIterator()) {
			var name = metaStringParam(meta, kind.value, 0);
			if (name != null) {
				return {kind: kind.key, name: name};
			}
		}
		return null;
	}
}
#end
