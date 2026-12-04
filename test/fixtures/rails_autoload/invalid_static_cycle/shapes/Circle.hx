package shapes;

// The subclass of the negative fixture. It needs `Shape` loaded first.
class Circle extends Shape {
	public function new() {
		super();
	}

	override public function name():String {
		return "circle";
	}
}
