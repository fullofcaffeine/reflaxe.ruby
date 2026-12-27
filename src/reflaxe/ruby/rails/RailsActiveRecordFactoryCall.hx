package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Type.ClassField;
import haxe.macro.Type.FieldAccess;
import reflaxe.ruby.compiler.RubyTypeSnapshots;

/** The generated `create`, `createBang` or `build` of a model, and the ActiveRecord method behind it. **/
typedef RailsModelFactoryStub = {
	final field:ClassField;
	final rubyName:String;
}

/**
	Names the ActiveRecord class method behind a typed model factory stub.

	`ModelMacro` generates `Model.create`, `Model.createBang` and `Model.build`.
	Rails spells them `create`, `create!` and `new`. `RubyCompiler` owns the
	call shape; this service owns only the name decision.

	A stub takes keywords, or the permitted params of a request as they are, so
	the compiler lowers its call as each other `@:rubyKwargs` method. A method
	that the model declares itself keeps its name and its own arguments.
**/
class RailsActiveRecordFactoryCall {
	/** Ruby method name for the Haxe stub name `create`, `createBang` or `build`. **/
	public static function methodName(haxeName:String):String {
		return switch (haxeName) {
			case "createBang": "create!";
			case "build": "new";
			case _: "create";
		}
	}

	/** The generated factory stub that `access` names, or null for each other method. **/
	public static function modelStub(access:FieldAccess):Null<RailsModelFactoryStub> {
		return switch (access) {
			case FStatic(classRef, fieldRef)
				if (["create", "createBang", "build"].contains(fieldRef.toString())
					&& RubyTypeSnapshots.classOf(classRef).meta.has(":railsModel")):
				var field = fieldRef.get();
				field.meta.has(":rubyExternStub") ? {field: field, rubyName: methodName(field.name)} : null;
			case _: null;
		}
	}
}
#end
