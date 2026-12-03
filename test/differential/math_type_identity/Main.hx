// Haxe `Math` compiles to the Ruby constant `HxMath`, so that Ruby's own
// `Math` module stays native. The rename must not be visible from Haxe: the
// type keeps its name, resolves by that name, and every member (including
// `exp`, whose body is a plain call to Ruby's `Math.exp`) works as a direct
// call, a function value, and a reflective call.
class Main {
	static function apply(f:Float->Float, v:Float):Float {
		return f(v);
	}

	static function main() {
		trace(Type.getClassName(Math));
		var resolved:Dynamic = Type.resolveClass("Math");
		trace(resolved != null);
		trace(resolved == Math);
		trace(Type.getClassName(resolved));
		trace(Type.getClassName(Date));
		trace(Type.resolveClass("Date") == Date);

		trace(Math.exp(0.0) == 1.0);
		trace(apply(Math.exp, 0.0) == 1.0);
		trace(apply(Math.sqrt, 16.0) == 4.0);
		trace(Math.isNaN(apply(Math.sqrt, -1.0)));
		trace(Math.isNaN(Math.log(-1.0)));
		trace(Math.floor(2.5) + Math.ceil(2.5) + Math.round(2.5));
		trace(Math.abs(-3) == 3);

		var dynamicMath:Dynamic = Math;
		trace(Reflect.hasField(dynamicMath, "sqrt"));
		trace(Reflect.callMethod(dynamicMath, Reflect.field(dynamicMath, "sqrt"), [9.0]) == 3.0);
		trace(Reflect.callMethod(dynamicMath, Reflect.field(dynamicMath, "exp"), [0.0]) == 1.0);
		trace(dynamicMath.floor(2.5) == 2);
	}
}
