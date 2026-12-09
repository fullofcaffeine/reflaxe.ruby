import shapes.Circle;
import shapes.Shape;

// Negative fixture: a static initializer in a load cycle must not compile in
// Rails mode.
//
// `Shape.fallback` creates a `Circle`, and `Circle` extends `Shape`. Pure Ruby
// output defers such an initializer to its loader. Rails has no loader:
// Zeitwerk loads a class on first use. When `Circle` loads first, it loads
// `Shape`, the body of `Shape` runs, and `Circle` does not exist yet
// (`NameError`). `npm run test:rails-autoload` expects the compile error.
class Main {
	static function main():Void {
		Sys.println(new Circle().name());
		Sys.println(Shape.fallback.name());
	}
}
