package services;

class Holder {
	public static function make()
		return new Method().run() + Std.string(Random.Coin);
}

private class Method {
	public function new() {}

	public function run()
		return "method";
}

private enum Random {
	Coin;
}
