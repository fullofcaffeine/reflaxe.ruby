class Impl implements Labelled {
	public function new() {}

	public static function make():Labelled
		return new Impl();

	public function label():String
		return "impl" + Yard.name();
}
