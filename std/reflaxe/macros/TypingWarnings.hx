package reflaxe.macros;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;

/**
	The one way for a macro that runs while Haxe types code to print a warning.

	Why: `Context.warning` prints in the compile that runs the macro, and only
	there. The Haxe compile server (`haxe --wait`) does not type an unchanged
	module again, so it does not run the macro again, and the warning
	disappeared from every rebuild after an edit in another file. Haxe has the
	same fault with its own warnings of the typing phase, such as an unused
	case or a deprecated type.

	What it does: `warn` prints at once, as `Context.warning` does, and also
	records the text and the position in metadata of the type that Haxe is
	typing. The server keeps that metadata with the typed module. In each
	compile, `replay` prints after typing the recorded warnings that no macro
	printed. When a type or a file that it depends on changes, Haxe types it
	again, so the record of a corrected fault is gone with the old type.

	A compile without a server prints exactly what `warn` prints. After a
	partial rebuild, the recorded warnings come after those of the modules that
	Haxe typed again, in the order of the compile that found them.

	Code that runs after typing, such as the Ruby generator, runs in every
	compile for every type and uses `Context.warning`.
	`npm run test:strict-boundaries` rejects `Context.warning` in macro code.

	Limits: a warning of another library's macro is not recorded. Neither is a
	warning that Haxe prints after typing for the modules that it typed; its
	check for calls of deprecated functions reads every type and needs no record.
**/
class TypingWarnings {
	/** Holds one warning: its text at its position, and its place in the order of the compile that found it. **/
	static inline final RECORD = ":reflaxe.typingWarning";

	/** The keys of the warnings that this compile has printed. **/
	static final printed = new Map<String, Bool>();

	static var installed = false;

	/**
		Prints a warning at `pos` and keeps it for the compiles that do not type
		this code again. The same text at the same position prints once.
	**/
	public static function warn(text:String, pos:Position):Void {
		// An initialization macro has no local type. It runs in each compile.
		var type = Context.getLocalType();
		var meta = type == null ? null : metaOf(type);
		if (meta != null) {
			record(meta, text, pos, Context.getMessages().length);
		}
		print(text, pos);
	}

	/** Prints the recorded warnings after typing. Call it in an initialization macro. **/
	public static function install():Void {
		if (installed) {
			return;
		}
		installed = true;
		Context.onAfterTyping(types -> {
			recordHaxeWarnings(types);
			// An editor request asks about one file and has its own answer.
			if (!Context.defined("display")) {
				replay(types);
			}
		});
	}

	static function print(text:String, pos:Position):Void {
		var key = keyOf(text, pos);
		if (!printed.exists(key)) {
			printed.set(key, true);
			Context.warning(text, pos);
		}
	}

	static function replay(types:Array<ModuleType>):Void {
		var warnings:Array<{text:String, pos:Position, order:Int}> = [];
		for (type in types) {
			for (entry in metaOfModuleType(type).extract(RECORD)) {
				switch (entry.params) {
					case [{expr: EConst(CString(text)), pos: pos}, {expr: EConst(CInt(order))}]:
						warnings.push({text: text, pos: pos, order: Std.parseInt(order)});
					case _:
				}
			}
		}
		// Two compiles can use the same number, so the key makes the order certain.
		warnings.sort((left,
				right) -> left.order != right.order ? left.order - right.order : Reflect.compare(keyOf(left.text, left.pos), keyOf(right.text, right.pos)));
		for (warning in warnings) {
			print(warning.text, warning.pos);
		}
	}

	/**
		Records the warnings that Haxe itself has printed during typing. Haxe puts
		their name before the text, as in `(WUnusedPattern)`, and `Context.warning`
		prints that text again as it is.

		Haxe does not say which type it typed, so the position gives the module. A
		module with a macro function is left out: its macros can give their own
		position to code of another module, which then owns the warning.
	**/
	static function recordHaxeWarnings(types:Array<ModuleType>):Void {
		var found = [
			for (order => message in Context.getMessages())
				switch (message) {
					case Warning(text, pos) if (~/^\(W[A-Za-z]+\) /.match(text) && !printed.exists(keyOf(text, pos))):
						{text: text, pos: pos, order: order};
					case _:
						continue;
				}
		];
		if (found.length == 0) {
			return;
		}
		var owners = new Map<String, Null<MetaAccess>>();
		for (type in types) {
			var file = Context.getPosInfos(positionOf(type)).file;
			switch (type) {
				case TClassDecl(_.get() => owner) if (Lambda.exists(owner.statics.get(), field -> field.kind.match(FMethod(MethMacro)))):
					owners.set(file, null);
				// The server restores the metadata of a class for each compile, so
				// a class is the better owner.
				case TClassDecl(_.get().meta => meta) if (!owners.exists(file) || owners.get(file) != null):
					owners.set(file, meta);
				case _ if (!owners.exists(file)):
					owners.set(file, metaOfModuleType(type));
				case _:
			}
		}
		for (warning in found) {
			printed.set(keyOf(warning.text, warning.pos), true);
			var owner = owners.get(Context.getPosInfos(warning.pos).file);
			if (owner != null) {
				record(owner, warning.text, warning.pos, warning.order);
			}
		}
	}

	/** `order` is the number of messages that Haxe had before this one. **/
	static function record(meta:MetaAccess, text:String, pos:Position, order:Int):Void {
		meta.add(RECORD, [{expr: EConst(CString(text)), pos: pos}, macro $v{order}], pos);
	}

	static function keyOf(text:String, pos:Position):String {
		var place = Context.getPosInfos(pos);
		return place.file + ":" + place.min + ":" + place.max + ":" + text;
	}

	static function metaOf(type:Type):Null<MetaAccess> {
		return switch (type) {
			case TInst(_.get().meta => meta, _) | TEnum(_.get().meta => meta, _) | TType(_.get().meta => meta, _) | TAbstract(_.get().meta => meta, _): meta;
			case _: null;
		}
	}

	static function metaOfModuleType(type:ModuleType):MetaAccess {
		return switch (type) {
			case TClassDecl(_.get().meta => meta) | TEnumDecl(_.get().meta => meta) | TTypeDecl(_.get().meta => meta) | TAbstract(_.get().meta => meta): meta;
		}
	}

	static function positionOf(type:ModuleType):Position {
		return switch (type) {
			case TClassDecl(_.get().pos => pos) | TEnumDecl(_.get().pos => pos) | TTypeDecl(_.get().pos => pos) | TAbstract(_.get().pos => pos): pos;
		}
	}
}
#end
