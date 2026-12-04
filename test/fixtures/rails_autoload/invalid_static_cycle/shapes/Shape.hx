package shapes;

// The base class of the negative fixture: its static initializer creates the
// subclass `Circle`.
class Shape {
	public static var fallback:Shape = new Circle();

	public function new() {}

	public function name():String {
		return "shape";
	}
}
