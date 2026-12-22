import Shapes.Outline;

// Its overrides take their Ruby names and argument forms from the declarations
// in the superclass, so a stale superclass declaration changes this output.
class NamedShape extends Shapes {
	public var outline:Outline = Line;

	override public function area():Int {
		return super.area() + width;
	}

	override public function scaled(options:{by:Int}):Int {
		return super.scaled(options) + 1;
	}
}
