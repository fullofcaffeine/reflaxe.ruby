enum Shape {
	Circle;
	Square(side:Int);
}

class Shapes {
	public static var all:Array<Shape> = [Circle, Square(2)];
	public static var first:Shape = all[0];
}
