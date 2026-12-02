// The base class creates its subclass, and the subclass needs the base class.
class ZBase {
	public static var registry:Array<ZBase> = [new Child()];

	public function new() {}

	public function label():String {
		return "base";
	}
}
