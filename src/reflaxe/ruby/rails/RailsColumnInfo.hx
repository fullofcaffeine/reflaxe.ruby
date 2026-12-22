package reflaxe.ruby.rails;

/**
	Parsed `@:railsColumn` options of one ActiveRecord model field.

	The compiler root builds this value from model metadata and uses it for the
	model's column registry. `RailsMigrationCompiler` reads the same value for
	`create_table` columns and indexes, so the type lives here where both can
	import it. `defaultValue` is already Ruby source text;
	`defaultText` is the text of a String default that is not empty, else null.
**/
typedef RailsColumnInfo = {
	haxeName:String,
	rubyName:String,
	haxeType:String,
	railsType:String,
	nullable:Bool,
	defaultValue:Null<String>,
	defaultText:Null<String>,
	primaryKey:Bool,
	index:Bool,
	unique:Bool,
	dbType:Null<String>,
	precision:Null<Int>,
	scale:Null<Int>
}
