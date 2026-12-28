@:runtimeValue
@:rubyNoEmit
abstract Token(String) {}

class Main {
	static function main() {
		try {
			throw "text";
		} catch (_:Token) {
			Sys.println("caught");
		}
	}
}
