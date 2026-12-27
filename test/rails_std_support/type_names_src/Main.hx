/** Uses `Type`, but not `Type.typeof`: Rails output must not get the `ValueType` enum. A method of the application named `typeof` changes nothing. **/
class Main {
	static function typeof(value:String):String {
		return Type.getClassName(Type.getClass(value));
	}

	static function main():Void {
		Sys.println(Main.typeof("text"));
	}
}
