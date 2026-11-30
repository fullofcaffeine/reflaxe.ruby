// Checks Float literals written as `.5`, `1e-3`, and `5.`. From the 2026-11-29 architecture
// review.
class Main {
	static function f(x:Float):Float
		return x;

	static function main():Void {
		trace(f(.5) + f(1e-3) + f(5.));
	}
}
