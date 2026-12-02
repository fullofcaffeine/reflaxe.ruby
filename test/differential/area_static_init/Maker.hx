class Maker {
	public function new() {}

	public function make():String {
		return new Widget().name;
	}
}
