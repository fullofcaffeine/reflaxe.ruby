// The initializers call the constructor and a static function of their own class.
class Selfie {
	public static var inst:Selfie = new Selfie("self");
	public static var twice:Int = doubled(21);

	public var n:String;

	public function new(n:String) {
		this.n = n;
	}

	static function doubled(v:Int):Int {
		return v * 2;
	}
}
