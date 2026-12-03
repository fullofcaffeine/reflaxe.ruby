package pkg;

// The initializer reaches the private enum only through a function of its own class, in a package.
private enum Tooth {
	Sharp;
	Worn(by:Int);
}

class Gear extends Util {
	public static var teeth:Array<Tooth> = cut(2);

	static function cut(count:Int):Array<Tooth> {
		return [for (index in 0...count) index == 0 ? Sharp : Worn(index)];
	}

	public static function describe():String {
		return teeth.map(tooth -> Std.string(tooth)).join("+");
	}
}
