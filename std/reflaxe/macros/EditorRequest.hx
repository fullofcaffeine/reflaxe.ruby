package reflaxe.macros;

#if macro
import haxe.macro.Compiler;
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type.ClassField;

/** One name that can come next in an object literal. **/
typedef UnfinishedName = {
	name:String,
	type:ComplexType,
	pos:Position
}

/**
	What a macro does differently while Haxe answers an editor, such as a request
	for completion, for the type under the cursor, or for a definition.

	Why: for such a request Haxe types the declarations of the program, and only
	the function at the cursor. `ClassField.expr()` of any other field with a
	declared type gives null. A macro that needs the value stops, and one error in
	any class ends the request without an answer. Haxe itself keeps the errors of a
	request to itself, because half of the code is unfinished while a user types.

	The rule: a macro gives the same declarations as in a compile, and no error.
	Read a constant with `StaticStrings`, put the rules of a build macro that add
	no field in `check`, and run the whole build macro in `declare`.

	The errors that an editor shows come from its diagnostics request. For that one
	Haxe types everything, `active` is false, and no error is left out.
	`npm run test:editor-requests` sends the requests to real apps.
**/
class EditorRequest {
	/** True while Haxe collects the errors of one file or of the whole app for an editor. **/
	static final diagnostics = {
		var args = Compiler.getConfiguration().args;
		args.contains("--display")
		&& ~/display\/diagnostics|@diagnostics/.match(args[args.indexOf("--display") + 1]);
	};

	/** True while Haxe answers an editor. False in a compile and in a diagnostics request. **/
	public static function active():Bool {
		return !Context.getDisplayMode().match(None);
	}

	/**
		Runs a rule of a build macro that adds no field to the type. The error of
		the rule ends the build macro in a compile. An editor request goes on, so a
		model with a wrong option still has its columns in completion.
	**/
	public static function check(rule:Void->Void):Void {
		if (!active()) {
			collect(rule);
			return;
		}
		try {
			rule();
		} catch (_:haxe.macro.Expr.Error) {}
	}

	/**
		Runs the work of a build macro. When it stops in an editor request, the type
		keeps the fields that the user wrote, so the rest of the app has completion.
	**/
	public static function declare(build:Void->Null<Array<Field>>):Null<Array<Field>> {
		if (diagnostics) {
			var fields:Null<Array<Field>> = null;
			collect(() -> fields = build());
			return fields;
		}
		if (!active()) {
			return build();
		}
		// `var title:` without its type is a field with an empty type name. Haxe
		// cannot read such a field from a macro.
		if (Lambda.exists(Context.getBuildFields(), hasUnfinishedType)) {
			return null;
		}
		return try build() catch (_:haxe.macro.Expr.Error) null;
	}

	/**
		Runs work that can stop with an error. In a diagnostics request the error is
		reported after typing, and the request goes on.

		Why: Haxe 4.3 loses an error that a macro gives while another macro types
		code, or it stops with "Assertion failed". The editor then shows no error at
		all, in no file.
	**/
	public static function collect(work:Void->Void):Void {
		if (!diagnostics) {
			work();
			return;
		}
		try {
			work();
		} catch (error:haxe.macro.Expr.Error) {
			var reported = false;
			// Haxe calls it again when another callback adds a type.
			Context.onAfterTyping(_ -> {
				if (!reported) {
					reported = true;
					Context.reportError(error.message, error.pos);
				}
			});
		}
	}

	/**
		The position of the name in the declaration of `field`. A macro gives it to
		each field that it generates for `field`, such as `Todo.f.title` for
		`public var title`. Then "go to definition" opens the declaration, and "find
		usages" of the one also finds the other.
	**/
	public static function namePosition(field:Field):Position {
		// Haxe gives this position to each build macro, but `Field` has no type for
		// it. Only the position is read, and a missing one has a safe replacement.
		var name:Null<Position> = Reflect.field(field, "name_pos");
		return name ?? field.pos;
	}

	static function hasUnfinishedType(field:Field):Bool {
		return switch (field.kind) {
			case FVar(type, _) | FProp(_, _, type, _): isUnfinished(type);
			case FFun(fun): isUnfinished(fun.ret) || Lambda.exists(fun.args, arg -> isUnfinished(arg.type));
		}
	}

	static function isUnfinished(type:Null<ComplexType>):Bool {
		return switch (type) {
			case TPath({name: ""}): true;
			case TPath({params: params}) if (params != null): Lambda.exists(params, param -> switch (param) {
					case TPType(inner): isUnfinished(inner);
					case TPExpr(_): false;
				});
			case TParent(inner) | TOptional(inner) | TNamed(_, inner): isUnfinished(inner);
			case _: false;
		}
	}

	/** True when the cursor of an editor is at `argument` itself, and not deeper inside it. **/
	public static function atCursor(argument:Null<Expr>):Bool {
		return argument != null && argument.expr.match(EDisplay(_, _));
	}

	/**
		The type of an object literal that the user is writing: `fields`, all
		optional. A macro gives the literal at the cursor this type, so the editor
		has the names that can come next.
	**/
	public static function unfinishedObject(fields:Array<ClassField>):ComplexType {
		return unfinishedNames([
			for (field in fields)
				{name: field.name, type: Context.toComplexType(field.type), pos: field.pos}
		]);
	}

	/** As `unfinishedObject`, for names that are not all fields of a class. **/
	public static function unfinishedNames(fields:Array<UnfinishedName>):ComplexType {
		return TAnonymous([
			for (field in fields)
				{
					name: field.name,
					kind: FVar(field.type),
					// Haxe compares only the offsets of a metadata position with the cursor,
					// and not the files. An empty range cannot contain the cursor.
					meta: [
						{name: ":optional", pos: Context.makePosition({file: Context.getPosInfos(field.pos).file, min: 0, max: 0})}
					],
					pos: field.pos
				}
		]);
	}

	/**
		The expansion of an expression macro for a call that has no `last` argument
		yet, such as `errors(this).add(Todo.f.`. It is null when `last` is there.

		Haxe does not call a macro with too few arguments, so nothing answers the
		editor. The macro declares `last` as optional and starts with this method.
		For an editor it gives the arguments as they are, and Haxe types them like
		ordinary values. In a compile it gives the error that Haxe has for the call.
	**/
	public static function unfinishedCall(last:Null<Expr>, description:String, written:Array<Expr>):Null<Expr> {
		if (!isMissing(last)) {
			return null;
		}
		if (!active()) {
			Context.error("Not enough arguments, expected " + description, Context.currentPos());
		}
		return {expr: EBlock(written.filter(argument -> !isMissing(argument))), pos: Context.currentPos()};
	}

	/** Haxe gives a macro `null` for an argument that is not there, with the position of the whole call. **/
	static function isMissing(argument:Null<Expr>):Bool {
		return argument == null
			|| (argument.expr.match(EConst(CIdent("null"))) && Std.string(argument.pos) == Std.string(Context.currentPos()));
	}

	/**
		The expansion of an expression macro whose argument is a plain name, such as
		`title` in `permit(Todo, [title])`, while the cursor is at that name. It is
		null when the cursor is not there. Haxe does not know what the name means,
		so the macro gives `owner`, a type that has all possible names as its fields.
	**/
	public static function nameAtCursor(argument:Expr, owner:ComplexType):Null<Expr> {
		return switch (argument.expr) {
			case EDisplay(name, _):
				var pos = argument.pos;
				var fields = macro @:pos(pos) (null : $owner);
				switch (name.expr) {
					case EConst(CIdent(text)) if (!Context.getDisplayMode().match(Default)):
						{expr: EDisplay({expr: EField(fields, text), pos: pos}, DKMarked), pos: pos};
					case _:
						{expr: EDisplay(fields, DKDot), pos: pos};
				}
			case _: null;
		}
	}
}
#end
