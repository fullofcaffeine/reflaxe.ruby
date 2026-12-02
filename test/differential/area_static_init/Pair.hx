// The first class of the module uses the second class of the same module.
class Pair {
	public static var shared:Zulu = new Zulu("z");
	public static var count:Int = Zulu.made + 1;
}

class Zulu {
	public static var made:Int = 0;

	public var name:String;

	public function new(n:String) {
		name = n;
		made++;
	}
}
