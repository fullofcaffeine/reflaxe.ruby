package legacy;

@:native("LegacyCode")
class Code {
	final text:String;

	public function new(text:String) {
		this.text = text;
	}

	public function shown():String {
		return "#" + text;
	}
}
