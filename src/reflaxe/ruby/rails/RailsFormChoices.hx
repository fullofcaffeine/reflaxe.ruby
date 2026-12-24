package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Type;
import haxe.macro.Type.TypedExpr;
import rails.macros.QueryRefs;
import reflaxe.ruby.ast.RubySymbolLiteral;
import reflaxe.ruby.compiler.RubyMetadataLiterals.unwrapTypedExpr as unwrap;
import reflaxe.ruby.naming.RubyNaming;

/** One attribute of a tag, with its value as template Ruby. **/
typedef RailsTemplateAttr = {
	final name:String;
	final value:String;
}

/** What the template printer gives to this module. **/
typedef RailsFormChoicesHost = {
	/** A value as template Ruby for a call argument. **/
	final print:TypedExpr->String;

	/** A function, or rows that a query makes, with the lowering of ordinary code. **/
	final ruby:TypedExpr->String;

	/** The Ruby name of a field, method, or association. **/
	final memberName:FieldAccess->String;

	/** The attributes of a tag as Ruby keywords. **/
	final keywords:Array<RailsTemplateAttr>->Array<String>;
}

/** One `{label, value}` that the source of the view names. **/
private typedef Choice = {
	final label:TypedExpr;
	final value:TypedExpr;
}

/** The arguments of a Rails helper after the field name, and the variant of the helper that takes them. **/
private typedef HelperChoices = {
	/** `""` for `select` with a list, `"collection_"`, or `"grouped_collection_"`. **/
	final prefix:String;

	final args:Array<String>;
}

/**
	Prints the choice tags of a form as Rails form-builder helpers.

	`<select>` with a list is `form.select :role, [["Admin", "admin"]]`. Rows give
	`form.collection_select :user_id, users, :id, :name`, and groups give
	`form.grouped_collection_select`. The radio buttons and check boxes of a list
	are the same helpers over its pairs, with `:last` and `:first`.

	Rails escapes each label and value, and it reads the selected value from the
	record of the form. A reader of a row is the name of its Ruby method when it
	only reads one, and a lambda otherwise.

	`rails.macros.FormChoicesMacro` chooses the source and checks the types, so
	every error here is about a hand-written `HtmlNode`.
**/
class RailsFormChoices {
	/** The attributes that Rails takes as options of the helper and not as HTML attributes. **/
	static final SELECT_OPTIONS = ["selected", "prompt", "include_blank", "include_hidden"];

	static final COLLECTION_OPTIONS = ["checked", "include_hidden"];

	/** The call for `HtmlNode.FormSelect(name, options, attrs)`, without the form builder. **/
	public static function select(field:String, options:TypedExpr, attrs:Array<RailsTemplateAttr>, host:RailsFormChoicesHost):String {
		return call("select", [field, pairs(options, "HtmlNode.FormSelect", host)], attrs, SELECT_OPTIONS, host);
	}

	/** The call for `HtmlNode.FormChoices(control, name, source, attrs)`, without the form builder. **/
	public static function choices(control:TypedExpr, field:String, source:TypedExpr, attrs:Array<RailsTemplateAttr>, host:RailsFormChoicesHost):String {
		var isSelect = false;
		var helper = switch (constructorOf(control).name) {
			case "RadioButtons": "radio_buttons";
			case "CheckBoxes": "check_boxes";
			case _:
				isSelect = true;
				"select";
		}
		var read = sourceArgs(source, isSelect, host);
		return call(read.prefix + helper, [field].concat(read.args), attrs, isSelect ? SELECT_OPTIONS : COLLECTION_OPTIONS, host);
	}

	static function sourceArgs(source:TypedExpr, isSelect:Bool, host:RailsFormChoicesHost):HelperChoices {
		var made = constructorOf(source);
		return switch [made.name, made.params] {
			case ["Listed", [options]] if (isSelect):
				{prefix: "", args: [pairs(options, "ChoiceSource.Listed", host)]};
			case ["Listed", [options]]:
				{prefix: "collection_", args: [pairs(options, "ChoiceSource.Listed", host), ":last", ":first"]};
			case ["Rows", [rows, value, label]]: var readers = [reader(value, host), reader(label, host)]; // A list of texts: Rails shows and posts each one.
				isSelect && readers[0] == ITSELF && readers[1] == ITSELF ? {prefix: "", args: [rowsOf(rows, host)]} : {
					prefix: "collection_",
					args: [rowsOf(rows, host)].concat(readers)
				};
			case ["Groups", [groups, rows, groupLabel, value, label]]:
				{
					prefix: "grouped_collection_",
					args: [rowsOf(groups, host)].concat([for (read in [rows, groupLabel, value, label]) reader(read, host)])
				};
			case _:
				Context.error("HtmlNode.FormChoices expects a rails.action_view.ChoiceSource constructor.", source.pos);
				{prefix: "", args: []};
		}
	}

	static function call(helper:String, args:Array<String>, attrs:Array<RailsTemplateAttr>, optionNames:Array<String>, host:RailsFormChoicesHost):String {
		attrs = [
			for (attr in attrs)
				attr.name == "include-blank" ? {name: "include_blank", value: attr.value} : attr
		];
		var options = host.keywords([for (attr in attrs) if (optionNames.contains(attr.name)) attr]);
		var html = host.keywords([for (attr in attrs) if (!optionNames.contains(attr.name)) attr]);
		if (options.length > 0 || html.length > 0) {
			args = args.concat(["{" + options.join(", ") + "}"]);
		}
		if (html.length > 0) {
			args = args.concat(["{" + html.join(", ") + "}"]);
		}
		return helper + " " + args.join(", ");
	}

	/** A query in the view needs the lowering of ordinary code, because its column refs have no Ruby value. **/
	static function rowsOf(rows:TypedExpr, host:RailsFormChoicesHost):String {
		return unwrap(rows).expr.match(TCall(_, _)) ? host.ruby(rows) : host.print(rows);
	}

	static inline final ITSELF = ":itself";

	/** A `RowRead` as the argument that Rails calls on each row: `:name`, or a lambda. **/
	static function reader(read:TypedExpr, host:RailsFormChoicesHost):String {
		var made = constructorOf(read);
		return switch [made.name, made.params] {
			case ["Column" | "Associated", [ref]]: refName(ref);
			case ["Read", [fn]]: methodName(fn, host) ?? host.ruby(fn);
			case _:
				Context.error("ChoiceSource expects a rails.action_view.ChoiceSource.RowRead constructor for each reader.", read.pos);
				ITSELF;
		}
	}

	/**
		The symbol for a function that gives the row itself, or one attribute or public
		method without arguments of a model. Rails calls it with `public_send`.
	**/
	static function methodName(fn:TypedExpr, host:RailsFormChoicesHost):Null<String> {
		return switch (unwrap(fn).expr) {
			case TFunction({args: [row], expr: body}):
				switch (returned(body).expr) {
					case TLocal(local) if (local.id == row.v.id): ITSELF;
					case TField({expr: TLocal(local)}, access) | TCall({expr: TField({expr: TLocal(local)}, access)}, [])
						if (local.id == row.v.id && isModelMember(access)): RubySymbolLiteral.rubySymbolLiteral(host.memberName(access));
					case _: null;
				}
			case _: null;
		}
	}

	static function returned(body:TypedExpr):TypedExpr {
		var value = unwrap(body);
		return switch (value.expr) {
			case TReturn(result) if (result != null): returned(result);
			case TBlock([only]): returned(only);
			case _: value;
		}
	}

	/** The Rails name of a column ref or an association ref. **/
	static function refName(ref:TypedExpr):String {
		var association = QueryRefs.associations(ref);
		var name = association == null ? QueryRefs.columnName(ref) : association.length == 1 ? association[0].name : null;
		if (name == null) {
			Context.error("A form choice reads a column or an association through a generated ref such as User.f.name, or through a function such as user -> user.name.",
				ref.pos);
			return ITSELF;
		}
		return RubySymbolLiteral.rubySymbolLiteral(RubyNaming.toMethodName(name));
	}

	static function isModelMember(access:FieldAccess):Bool {
		return switch (access) {
			case FInstance(_.get() => owner, _, _.get() => field): owner.meta.has(":railsModel") && field.isPublic;
			case _: false;
		}
	}

	static function pairs(options:TypedExpr, owner:String, host:RailsFormChoicesHost):String {
		return switch (unwrap(options).expr) {
			case TArrayDecl(values):
				"[" + [
					for (value in values) {
						var choice = choiceOf(value, owner);
						"[" + host.print(choice.label) + ", " + host.print(choice.value) + "]";
					}
				].join(", ") + "]";
			case _:
				Context.error(owner + " options must be an array literal.", options.pos);
				"[]";
		}
	}

	static function choiceOf(option:TypedExpr, owner:String):Choice {
		var given:Map<String, TypedExpr> = [];
		switch (unwrap(option).expr) {
			case TObjectDecl(fields):
				for (field in fields) {
					if (field.name != "label" && field.name != "value") {
						Context.error('$owner option field "${field.name}" is not supported; use label and value.', field.expr.pos);
					}
					given.set(field.name, field.expr);
				}
			case _:
				Context.error(owner + " options must contain object literals with label and value fields.", option.pos);
		}
		if (!given.exists("label") || !given.exists("value")) {
			Context.error(owner + " option literals must include label and value fields.", option.pos);
		}
		return {label: given["label"] ?? option, value: given["value"] ?? option};
	}

	static function constructorOf(expr:TypedExpr):{name:String, params:Array<TypedExpr>} {
		return switch (unwrap(expr).expr) {
			case TCall({expr: TField(_, FEnum(_, constructor))}, params): {name: constructor.name, params: params};
			case TField(_, FEnum(_, constructor)): {name: constructor.name, params: []};
			case _: {name: "", params: []};
		}
	}
}
#end
