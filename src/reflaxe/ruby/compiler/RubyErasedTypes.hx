package reflaxe.ruby.compiler;

#if (macro || reflaxe_runtime)
import haxe.macro.Type.ClassType;
import reflaxe.data.ClassFuncData;
import reflaxe.data.ClassVarData;

/**
	Decides which Haxe types compile to no Ruby file of their own because every
	use of them is inlined at the call site.

	Two groups qualify. Stateless `sys` std facades inline to Ruby
	`File`/`Dir`/process calls in every mode. In Rails mode, a support class
	made only of static inline functions has nothing left to call at runtime,
	so emitting it would only add an empty Ruby constant.

	These rules are pure functions of the Haxe type, so they live here instead
	of in `RubyCompiler`, which only asks the question.
**/
class RubyErasedTypes {
	/**
		True for a `sys` std type whose calls all inline to native Ruby.
		Stateful IO handles (`sys.io.FileInput`, `FileOutput`, `FileSeek`) must
		survive as objects; Ruby's top-level `Sys` class can own the nested
		`Sys::Io` carrier constants without a parallel runtime DSL.
	**/
	public static function isErasedSysStdType(pack:Array<String>, name:String):Bool {
		if (pack.length == 0 || pack[0] != "sys") {
			return false;
		}
		return pack.join(".") != "sys.io" || ["FileInput", "FileOutput", "FileSeek"].indexOf(name) == -1;
	}

	/** Externs already name a Ruby constant. Only a compiler-owned facade needs its inline body at a reference. **/
	public static function isSysFacade(owner:ClassType):Bool {
		return !owner.isExtern && isErasedSysStdType(owner.pack, owner.name);
	}

	/** True for a class with no variables and only static inline functions. **/
	public static function isInlineOnlySupportType(varFields:Array<ClassVarData>, funcFields:Array<ClassFuncData>):Bool {
		if (varFields.length > 0) {
			return false;
		}
		for (field in funcFields) {
			if (!field.isStatic || !field.kind.match(MethInline)) {
				return false;
			}
		}
		return true;
	}
}
#end
