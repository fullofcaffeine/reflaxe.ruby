package reflaxe.ruby.compiler;

#if (macro || reflaxe_runtime)
import haxe.macro.Type.ClassField;
import haxe.macro.Type.ClassType;
import haxe.macro.Type.TypedExpr;
import haxe.macro.TypedExprTools;
import reflaxe.data.ClassFuncData;
import reflaxe.data.ClassVarData;
import reflaxe.ruby.ast.RubyAST;
import reflaxe.ruby.naming.RubyMemberNames;

using reflaxe.helpers.ClassFieldHelper;

/**
	The `def self.__hx_fields` method of a compiled class: the Haxe names that
	`Type.getInstanceFields`, `Type.getClassFields` and `Reflect.fields` list.

	A `static inline var` needs its own rule. The compiler writes its value at
	each use, so the class has no Ruby member for it and Reflaxe does not offer
	it as a variable. Haxe still counts it as a field: the interpreter and
	Python list it, and `Reflect.field` reads it. So its name goes into the
	static list, and its value goes into the `inline` table of the same method,
	which `HXRuby.reflect_field` reads. A table entry cannot collide with a Ruby
	method (`static inline var name`), and the class gets no new accessor.

	The statics of an abstract are not listed: Haxe code cannot name the class
	that holds them.
**/
class RubyClassFieldLists {
	/** The metadata method. `compileExpr` lowers the value of an inline variable. **/
	public static function metadata(classType:ClassType, varFields:Array<ClassVarData>, funcFields:Array<ClassFuncData>,
			compileExpr:TypedExpr->RubyExpr):RubyStatement {
		var inlineVars = classType.kind.match(KAbstractImpl(_)) ? [] : classType.statics.get().filter(RubyMemberNames.isInlineVar);
		var entries = [
			{key: "instance", value: nameList(varFields, funcFields, false, [])},
			{key: "static", value: nameList(varFields, funcFields, true, inlineVars)}
		];
		if (inlineVars.length > 0) {
			entries.push({key: "inline", value: RubyHash(inlineValues(inlineVars, compileExpr))});
		}
		return RubySingletonMethodDecl("__hx_fields", [], [RubyExprStatement(RubySymbolHash(entries))]);
	}

	/**
		Variables with storage, inline variables, and methods. A property accessor
		(`get_x`) is a method and is listed, as on every Haxe target
		(haxe_ruby-jlqg.85).
	**/
	static function nameList(varFields:Array<ClassVarData>, funcFields:Array<ClassFuncData>, isStatic:Bool, inlineVars:Array<ClassField>):RubyExpr {
		var names:Array<String> = [];
		function add(name:String):Void {
			if (names.indexOf(name) == -1) {
				names.push(name);
			}
		}
		for (field in varFields) {
			if (field.isStatic == isStatic) {
				add(field.field.getHaxeName());
			}
		}
		for (field in inlineVars) {
			add(field.getHaxeName());
		}
		for (field in funcFields) {
			var name = field.field.getHaxeName();
			if (field.isStatic == isStatic && name != "new" && name != "__init__") {
				add(name);
			}
		}
		names.sort(Reflect.compare);
		return RubyArray([for (name in names) RubyString(name)]);
	}

	/** Both names of a `@:native` inline variable find its value, as for other members (`RubyMemberNames.listNativeNames`). **/
	static function inlineValues(inlineVars:Array<ClassField>, compileExpr:TypedExpr->RubyExpr):Array<RubyHashField> {
		var values:Map<String, RubyExpr> = [];
		for (field in inlineVars) {
			var constant = field.expr();
			var value = constant == null ? RubyNil : compileExpr(constant);
			if (constant != null && namesType(constant)) {
				// The file of that type can load after this method is first
				// called, so the value is found when it is read. A constant is
				// never a function, so the runtime can tell the two apart.
				value = RubyLambda([], [RubyExprStatement(value)]);
			}
			values.set(field.getHaxeName(), value);
			values.set(field.name, value);
		}
		var keys = [for (key in values.keys()) key];
		keys.sort(Reflect.compare);
		return [for (key in keys) {key: key, value: values.get(key)}];
	}

	/** True for an enum value or a type used as the constant; Haxe permits no other value that is not a literal. **/
	static function namesType(expr:TypedExpr):Bool {
		var found = expr.expr.match(TTypeExpr(_));
		TypedExprTools.iter(expr, (child) -> found = found || namesType(child));
		return found;
	}
}
#end
