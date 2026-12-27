@:railsTemplate("todos/bad")
class BadRawErbView {
	public static var body:String = "<%= dangerous %>";
}

class Main {
	static function main() {}
}
