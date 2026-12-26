package rails.macros;

import haxe.macro.Expr;
#if macro
import haxe.macro.Context;
import haxe.macro.Type;
import haxe.macro.TypeTools;
import reflaxe.macros.EditorRequest;
import reflaxe.macros.UserCode;

/** The attributes of the tag that say how to read one choice. Null when the author did not write it. **/
private typedef ChoiceParts = {
	final value:Null<Expr>;
	final label:Null<Expr>;
	final group:Null<Expr>;
	final groupLabel:Null<Expr>;
}

/** The choices and the type of the value that they post. `source` is null for the 1.x list that `HtmlNode.FormSelect` prints. **/
private typedef Choices = {
	final source:Null<Expr>;
	final value:Null<Type>;
}

/** One declared value of an `enum abstract`. **/
private typedef EnumChoice = {
	final name:String;
	final literal:Expr;
	final label:String;
}
#end

/**
	The choices of `<select>`, `<collection_radio_buttons>`, and
	`<collection_check_boxes>`.

	`options` takes the rows of a relation or an array, an `enum abstract`, or a
	list of `{label, value}`. The meaning depends on its type, which Haxe does not
	know when `RailsInlineMarkup` rewrites the markup. So the markup calls this
	macro, and Haxe expands it to a `HtmlNode` when it types the view.

	The macro compares the type of the posted value with the type of the column.
	Rails does not: it stores another value, or it shows no choice as selected.
**/
class FormChoicesMacro {
	public static macro function node(tag:String, control:Expr, field:Expr, options:Expr, parts:Expr, many:Bool, attrs:Expr):Expr {
		#if macro
		var read = partsOf(parts);
		if (EditorRequest.active()) {
			return unfinished(field, options, read, attrs);
		}
		return UserCode.expand(() -> {
			var choices = tag == "select" && isListOfTexts(options) ? null : choicesOf(tag, options, read);
			if (choices?.source == null) {
				return macro @:pos(options.pos) rails.action_view.HtmlNode.FormSelect($field, $options, $attrs);
			}
			var value = choices.value ?? switch (UserCode.typeof(choices.source)) {
				case TEnum(_, [type]): type;
				case _: null;
			}
			checkColumn(tag, field, value, many, read.value ?? options);
			return macro @:pos(options.pos) rails.action_view.HtmlNode.FormChoices($control, $field, ${choices.source}, $attrs);
		});
		#else
		return macro null;
		#end
	}

	#if macro
	static function partsOf(parts:Expr):ChoiceParts {
		var given:Map<String, Expr> = switch (parts.expr) {
			case EObjectDecl(fields): [for (field in fields) field.field => field.expr];
			case _: [];
		}
		return {
			value: given["value"],
			label: given["label"],
			group: given["group"],
			groupLabel: given["group_label"]
		};
	}

	static function choicesOf(tag:String, options:Expr, read:ChoiceParts):Choices {
		var pos = options.pos;
		if (read.group != null || read.groupLabel != null) {
			return {source: groups(tag, options, read), value: null};
		}
		var typed = UserCode.typeExpr(options);
		var enumType = enumBehind(typed);
		if (enumType != null) {
			return {source: enumChoicesOf(tag, options, enumType.get(), read), value: TAbstract(enumType, [])};
		}
		var row = rowType(typed.t);
		if (row == null) {
			Context.error(incomplete(tag)
				+ "options has the type "
				+ TypeTools.toString(typed.t)
				+ ". Pass the rows of a relation or an array, an enum abstract such as Priority, or a list of {label, value}.",
				pos);
		}
		if (read.value == null && read.label == null && isLabelledPair(row)) {
			var isLiteral = isArrayLiteral(typed);
			if (isLiteral) {
				var isFormSelect = tag == "select" && !postsNumberOrBool(row);
				return {source: isFormSelect ? null : macro @:pos(pos) rails.action_view.ChoiceSource.Listed($options), value: null};
			}
			return {
				source: macro @:pos(pos) rails.action_view.ChoiceSource.Rows($options, rails.action_view.ChoiceSource.RowRead.Read(choice -> choice.value),
					rails.action_view.ChoiceSource.RowRead.Read(choice -> choice.label)),
				value: null
			};
		}
		var isPlainValue = isText(row);
		if (read.value == null && !isPlainValue) {
			Context.error(incomplete(tag)
				+ "it does not know which value the form posts for one "
				+ shortName(row)
				+ ". Add value="
				+ example(row, "id")
				+ (read.label == null ? " and label=" + example(row, "name") : "")
				+ ".",
				pos);
		}
		if (read.label == null && (!isPlainValue || isAbstractValue(row))) {
			Context.error(incomplete(tag)
				+ "it does not know which text to show for one "
				+ shortName(row)
				+ (isAbstractValue(row) ? ". Use options=${" + shortName(row) + "} for all its values, or add label=${value -> ...}." : ". Add label="
					+ example(row, "name")
					+ "."),
				pos);
		}
		var itself = macro @:pos(pos) rails.action_view.ChoiceSource.RowRead.Read(row -> row);
		return {
			source: macro @:pos(pos) rails.action_view.ChoiceSource.Rows($options, ${read.value == null ? itself : reader(tag, "value", read.value, row)},
				${read.label == null ? itself : reader(tag, "label", read.label, row)}),
			value: null
		};
	}

	static function groups(tag:String, options:Expr, read:ChoiceParts):Expr {
		var pos = options.pos;
		if (tag != "select") {
			Context.error(incomplete(tag) + "it cannot show groups. Only <select> takes group and group_label.", (read.group ?? read.groupLabel).pos);
		}
		for (part in [
			{name: "group", given: read.group},
			{name: "group_label", given: read.groupLabel},
			{name: "value", given: read.value},
			{name: "label", given: read.label}
		]) {
			if (part.given == null) {
				Context.error(incomplete(tag)
					+ "a <select> with groups also needs "
					+ part.name
					+ ", for example options=${regions} group=${Region.a.cities} group_label=${Region.f.name} value=${City.f.id} label=${City.f.name}.",
					pos);
			}
		}
		var group = rowType(UserCode.typeof(options));
		return macro @:pos(pos) rails.action_view.ChoiceSource.Groups($options, ${reader(tag, "group", read.group, group)},
			${reader(tag, "group_label", read.groupLabel, group)}, ${reader(tag, "value", read.value, null)}, ${reader(tag, "label", read.label, null)});
	}

	/**
		`User.f.id`, `Region.a.cities`, or `user -> user.id` as a `RowRead`. Haxe
		has an error of its own for a ref of another model, but that error does not
		name the tag, so a known `row` is compared here.
	**/
	static function reader(tag:String, part:String, read:Expr, row:Null<Type>):Expr {
		var pos = read.pos;
		if (read.expr.match(EFunction(_, _))) {
			return macro @:pos(pos) rails.action_view.ChoiceSource.RowRead.Read($read);
		}
		var constructor = switch (UserCode.typeof(read)) {
			case TAbstract(_.toString() => path, [owner, _])
				if (path == "rails.active_record.Field"
					|| path == "rails.active_record.NullableField"
					|| path == "rails.active_record.Association"):
				if (row != null && !sameType(owner, row)) {
					Context.error(incomplete(tag) + part + " reads a field of " + TypeTools.toString(owner) + ", but each row is a "
						+ TypeTools.toString(row) + ". Use a field of " + shortName(row) + ".",
						pos);
				}
				path == "rails.active_record.Association" ? "Associated" : "Column";
			case _: "Read";
		}
		return macro @:pos(pos) rails.action_view.ChoiceSource.RowRead.$constructor($read);
	}

	/** Each value of an `enum abstract`, in the order of its source. **/
	static function enumChoicesOf(tag:String, options:Expr, type:AbstractType, read:ChoiceParts):Expr {
		var pos = options.pos;
		if (read.value != null) {
			Context.error(incomplete(tag) + "the form posts the values of " + type.name + ". Remove value.", read.value.pos);
		}
		var choices = declaredValues(type);
		if (choices.length == 0) {
			Context.error(incomplete(tag) + type.name + " has no values with a String or Int literal.", pos);
		}
		if (read.label != null) {
			var values = {expr: EArrayDecl([for (choice in choices) {expr: EField(options, choice.name), pos: pos}]), pos: pos};
			return macro @:pos(pos) rails.action_view.ChoiceSource.Rows($values, rails.action_view.ChoiceSource.RowRead.Read(row -> row),
				${reader(tag, "label", read.label, null)});
		}
		var pairs = [
			for (choice in choices)
				macro @:pos(pos) {label: $v{choice.label}, value: ${choice.literal}}
		];
		var list:Expr = {expr: EArrayDecl(pairs), pos: pos};
		return macro @:pos(pos) rails.action_view.ChoiceSource.Listed($list);
	}

	static function declaredValues(type:AbstractType):Array<EnumChoice> {
		var impl = type.impl == null ? null : type.impl.get();
		return impl == null ? [] : [
			for (field in impl.statics.get())
				if (field.meta.has(":enum") && field.meta.has(":impl")) switch (literalOf(UserCode.body(field))) {
					case TString(text):
						{name: field.name, literal: macro $v{text}, label: isRailsName(text) ? humanize(text) : text};
					case TInt(number):
						{name: field.name, literal: macro $v{number}, label: humanize(~/([a-z0-9])([A-Z])/g.replace(field.name, "$1_$2").toLowerCase())};
					case _:
						continue;
				}
		];
	}

	static function literalOf(value:Null<TypedExpr>):Null<TConstant> {
		return switch (value?.expr) {
			case TConst(constant): constant;
			case TParenthesis(inner) | TMeta(_, inner) | TCast(inner, _): literalOf(inner);
			case _: null;
		}
	}

	/** A value such as `in_review` is a name. A value such as `XL` is already a text. **/
	static function isRailsName(text:String):Bool {
		return ~/^[a-z][a-z0-9_]*$/.match(text);
	}

	/** The text that Rails `humanize` gives: `in_review` is `In review`. **/
	static function humanize(name:String):String {
		var words = StringTools.trim(name.split("_").join(" "));
		return words.charAt(0).toUpperCase() + words.substr(1);
	}

	/**
		Stops when the column cannot hold the posted value. A String literal name and
		a `@:railsField` name have no column type, so they are not checked.
	**/
	static function checkColumn(tag:String, field:Expr, value:Null<Type>, many:Bool, at:Expr):Void {
		var column = switch (UserCode.typeof(field)) {
			case TAbstract(_.toString() => "rails.active_record.Field" | "rails.active_record.NullableField", [_, type]): withoutNull(type);
			case _: null;
		}
		if (column == null) {
			return;
		}
		var tagText = RailsDiagnosticCodes.tag(RailsDiagnosticCodes.FORM_CHOICE_TYPE) + "<" + tag + "> ";
		if (many) {
			var element = rowType(column);
			if (element == null) {
				Context.error(tagText
					+ "posts a list of values, but the column holds one "
					+ TypeTools.toString(column)
					+ ". Rails would store no value. Use a <select> without multiple, or <collection_radio_buttons>.",
					field.pos);
			}
			column = withoutNull(element);
		}
		if (value == null || fits(withoutNull(value), column)) {
			return;
		}
		Context.error(tagText
			+ "posts a value of the type "
			+ TypeTools.toString(withoutNull(value))
			+ ", but the column holds "
			+ TypeTools.toString(column)
			+ ". Rails would store another value, or show no choice as selected. Choose a value of the type "
			+ TypeTools.toString(column)
			+ ".",
			at.pos);
	}

	/** A value of an abstract over String or Int also fits the plain type, because the form posts the value behind it. **/
	static function fits(value:Type, column:Type):Bool {
		return value.match(TMono(_))
			|| value.match(TDynamic(_))
			|| Context.unify(value, column)
			|| Context.unify(Context.followWithAbstracts(value), column);
	}

	/** The enum type in `options=${Priority}`, or null for a value. **/
	static function enumBehind(options:TypedExpr):Null<Ref<AbstractType>> {
		return switch (Context.follow(options.t)) {
			case TAnonymous(_.get().status => AClassStatics(_.get().kind => KAbstractImpl(type))) if (type.get().meta.has(":enum")): type;
			case _: null;
		}
	}

	/** The type of one row of an `Iterable`, such as a relation or an array, or null. **/
	static function rowType(rows:Type):Null<Type> {
		return switch (Context.getType("Iterable")) {
			case TType(iterable, _):
				var row = Context.makeMonomorph();
				Context.unify(rows, TType(iterable, [row])) ? row : null;
			case _: null;
		}
	}

	static function isLabelledPair(row:Type):Bool {
		return switch (Context.follow(row)) {
			case TAnonymous(_.get().fields => fields): Lambda.exists(fields,
					field -> field.name == "label") && Lambda.exists(fields, field -> field.name == "value");
			case _: false;
		}
	}

	/**
		True for a literal list that fits `HtmlNode.FormSelect`. Haxe can convert each
		value to String there, also when the values have different types.
	**/
	static function isListOfTexts(options:Expr):Bool {
		if (!options.expr.match(EArrayDecl(_))) {
			return false;
		}
		try {
			UserCode.typeof(macro($options : Array<{label:String, value:String}>));
		} catch (_:UserCodeError) {
			return false;
		}
		return true;
	}

	/**
		True when the values of a `{label, value}` list are numbers or `Bool`, which
		`HtmlNode.FormSelect` cannot hold. A value that Haxe converts to String stays
		in the 1.x list.
	**/
	static function postsNumberOrBool(pair:Type):Bool {
		var field = switch (Context.follow(pair)) {
			case TAnonymous(_.get().fields => fields): Lambda.find(fields, field -> field.name == "value");
			case _: null;
		}
		if (field == null) {
			return false;
		}
		var value = withoutNull(field.type);
		var plain = Context.followWithAbstracts(value);
		return plain.match(TAbstract(_.toString() => "Int" | "Float" | "Bool", _)) && !Context.unify(value, Context.getType("String"));
	}

	static function isArrayLiteral(options:TypedExpr):Bool {
		return switch (options.expr) {
			case TArrayDecl(_): true;
			case TParenthesis(inner) | TMeta(_, inner) | TCast(inner, _): isArrayLiteral(inner);
			case _: false;
		}
	}

	/** True for a type that is one String or number in Ruby. **/
	static function isText(type:Type):Bool {
		return switch (Context.followWithAbstracts(withoutNull(type))) {
			case TInst(_.toString() => "String", _) | TAbstract(_.toString() => "Int" | "Float", _): true;
			case _: false;
		}
	}

	/** True for an abstract of the app, whose value is not a text for a person. **/
	static function isAbstractValue(type:Type):Bool {
		return switch (withoutNull(type)) {
			case TAbstract(_.toString() => path, _): path != "Int" && path != "Float";
			case _: false;
		}
	}

	static function withoutNull(type:Type):Type {
		return switch (Context.follow(type)) {
			case TAbstract(_.toString() => "Null", [inner]): withoutNull(inner);
			case followed: followed;
		}
	}

	static function sameType(left:Type, right:Type):Bool {
		return TypeTools.toString(withoutNull(left)) == TypeTools.toString(withoutNull(right));
	}

	static function shortName(row:Type):String {
		return switch (withoutNull(row)) {
			case TInst(_.get().name => name, _) | TAbstract(_.get().name => name, _): name;
			case _: "row";
		}
	}

	/** How to read `name` of a row, in the words of the app: `${User.f.id}` for a model, a function for any other row. **/
	static function example(row:Type, name:String):String {
		return switch (withoutNull(row)) {
			case TInst(_.get() => model, _) if (model.meta.has(":railsModel")):
				var columns = [for (field in model.fields.get()) if (field.meta.has(":railsColumn")) field.name];
				var known = name == "id" ? ["id"] : ["name", "title", "label", "email"];
				"${"
				+ model.name
				+ ".f."
				+ (Lambda.find(known, column -> columns.contains(column)) ?? name)
				+ "}";
			case _: "${row -> row." + name + "}";
		}
	}

	static function incomplete(tag:String):String {
		return RailsDiagnosticCodes.tag(RailsDiagnosticCodes.FORM_CHOICES_INCOMPLETE) + "<" + tag + "> cannot make its choices: ";
	}

	/**
		The expansion for an editor. The code can be unfinished, so the macro asks
		nothing about types. Haxe types each part once, and a function gets the type
		of its row from `options`.
	**/
	static function unfinished(field:Expr, options:Expr, read:ChoiceParts, attrs:Expr):Expr {
		var parts = [field];
		var row = read.group == null ? options : null;
		if (row == null) {
			parts.push(options);
		}
		for (part in [read.group, read.groupLabel, read.value, read.label]) {
			if (part != null) {
				parts.push(row != null
					&& part.expr.match(EFunction(_,
						_)) ? macro rails.action_view.ChoiceSource.Rows($row, rails.action_view.ChoiceSource.RowRead.Read(row -> row),
						rails.action_view.ChoiceSource.RowRead.Read($part)) : part);
			}
		}
		parts.push(options);
		parts.push(attrs);
		parts.push(macro rails.action_view.HtmlNode.Text(""));
		return {expr: EBlock(parts), pos: options.pos};
	}
	#end
}
