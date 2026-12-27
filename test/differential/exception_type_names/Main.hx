// The class names of haxe.Exception, and the text of an unknown error in a log.
import haxe.Exception;
import haxe.ValueException;

class AppError extends Exception {}

class Main {
	static function names(type:Null<Class<Dynamic>>):String {
		var out = [];
		while (type != null) {
			out.push(Type.getClassName(type));
			type = Type.getSuperClass(type);
		}
		return out.join(" < ");
	}

	static function main() {
		try {
			throw new Exception("a");
		} catch (e:Dynamic) {
			Sys.println(names(Type.getClass(e)) + ": " + e);
		}
		try {
			throw new AppError("b");
		} catch (e:Exception) {
			Sys.println(names(Type.getClass(e)) + ": " + e.message);
		}
		try {
			throw "text";
		} catch (e:Exception) {
			Sys.println(names(Type.getClass(e)) + ": " + e.message);
		}
		Sys.println(Type.getClassName(Exception));
		Sys.println(Type.getClassName(ValueException));
		Sys.println(Std.string(Exception) + " " + Std.string(ValueException) + " " + Std.string(AppError));
		Sys.println(Type.typeof(new Exception("c")));
		Sys.println(Type.resolveClass("haxe.Exception") == Exception);
		Sys.println(Type.resolveClass("haxe.ValueException") == ValueException);
	}
}
