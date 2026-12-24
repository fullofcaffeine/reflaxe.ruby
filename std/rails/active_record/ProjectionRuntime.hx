package rails.active_record;

/**
	The calls that the `Projection` macros emit. `RubyCompiler` lowers each one;
	no Ruby method with these names exists. A column path is `title`, or
	`customer.name` for a column of the joined association `customer`. A reader
	is a name from `reflaxe.ruby.rails.RailsQueryRows`.
**/
@:noCompletion
class ProjectionRuntime {
	public static function pluck(source:Dynamic, columns:Array<String>, keys:Array<String>):Dynamic {
		return null;
	}

	public static function group(source:Dynamic, columns:Array<String>, keys:Array<String>, values:Array<Dynamic>, readers:Array<String>):Dynamic {
		return null;
	}

	public static function aggregate(source:Dynamic, keys:Array<String>, values:Array<Dynamic>, readers:Array<String>):Dynamic {
		return null;
	}
}
