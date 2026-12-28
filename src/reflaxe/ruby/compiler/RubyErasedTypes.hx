package reflaxe.ruby.compiler;

#if (macro || reflaxe_runtime)
import haxe.macro.Type.ClassType;
import reflaxe.data.ClassFuncData;
import reflaxe.data.ClassVarData;

/** The two inline filesystem facades and the shape of inline-only support classes. **/
class RubyErasedTypes {
	/** The rest of the sys package can contain ordinary classes, interfaces and enums. **/
	public static function isSysFacade(owner:ClassType):Bool {
		if (owner.isExtern)
			return false;
		return switch (owner.pack) {
			case ["sys"]: owner.name == "FileSystem";
			case ["sys", "io"]: owner.name == "File";
			case _: false;
		}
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
