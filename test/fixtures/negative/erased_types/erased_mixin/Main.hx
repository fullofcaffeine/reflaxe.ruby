@:rubyNoEmit @:rubyModule class Erased {}

@:rubyInclude(Erased)
class Main {
	static function main() {
		Sys.println("ok");
	}
}
