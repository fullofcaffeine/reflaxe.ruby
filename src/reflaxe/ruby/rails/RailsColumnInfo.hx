package reflaxe.ruby.rails;

/**
	Parsed `@:railsColumn` options of one ActiveRecord model field.

	`RailsColumnTypes` builds this value, and the migration services write
	`create_table` columns and indexes from it. `railsType` is the column type,
	or null when the Haxe type has none and `dbType` is missing: only a migration
	that writes the column reports that. `defaultValue` is already Ruby source
	text; `defaultText` is the text of a String default that is not empty, else
	null.
**/
typedef RailsColumnInfo = {
	rubyName:String,
	railsType:Null<String>,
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
