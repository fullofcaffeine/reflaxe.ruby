package lib;

class Use {
	public static function run():Void {
		var kind:Type = 3;
		Sys.println(std.Type.getClassName(Use) + (kind : Int));
	}
}
