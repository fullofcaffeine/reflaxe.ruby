// The superclass and the enum that the gate changes after a failed compile.
class Shapes {
	public var width:Int;
	public var height:Int;

	public function new(width:Int, height:Int) {
		this.width = width;
		this.height = height;
	}

	public function area():Int {
		return width * height;
	}

	public function scaled(options:{by:Int}):Int {
		return width * options.by;
	}
}

enum Outline {
	Square(side:Int);
	Line;
}
