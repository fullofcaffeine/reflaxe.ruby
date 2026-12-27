package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
/**
	The form tags that have the same shape: a field name and attributes. The tag
	has the name of the Rails form-builder method.

	`RailsInlineMarkup` reads the `HtmlNode` constructor of a tag from this table,
	and the template lowering reads the Rails method of a constructor. A new
	input needs one line here, its constructor and its `H` function.
**/
class RailsFormInputs {
	static final NODES = [
		"text_field" => "FormTextField",
		"search_field" => "FormSearchField",
		"email_field" => "FormEmailField",
		"password_field" => "FormPasswordField",
		"number_field" => "FormNumberField",
		"date_field" => "FormDateField",
		"datetime_field" => "FormDatetimeField",
		"time_field" => "FormTimeField",
		"file_field" => "FormFileField",
		"text_area" => "FormTextArea",
		"check_box" => "FormCheckBox"
	];

	static final HELPERS = [for (tag => node in NODES) node => tag];

	/** The `HtmlNode` constructor of a tag, or null when the tag is no plain input. **/
	public static function nodeOf(tag:String):Null<String> {
		return NODES.get(tag);
	}

	/** The form-builder method of an `HtmlNode` constructor, or null when it is no plain input. **/
	public static function helperOf(node:String):Null<String> {
		return HELPERS.get(node);
	}

	/** The message for a name that is no literal and no field ref. `H.textField` is the function of `text_field`. **/
	public static function nameMessage(helper:String):String {
		var words = helper.split("_");
		var name = words[0] + [for (word in words.slice(1)) word.charAt(0).toUpperCase() + word.substr(1)].join("");
		return "H."
			+ name
			+ " name must be a string literal"
			+ (helper == "file_field" ? ", RailsHx model field ref, or RailsHx attachment ref." : " or RailsHx model field ref.");
	}
}
#end
