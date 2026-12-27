package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
/**
	Writes `add_column ... if_not_exists: true`.

	The SQLite adapter of Rails rebuilds the table to add a `NOT NULL` column
	without a default, and it then does not read `if_not_exists`: the migration
	fails when the column exists. So such a line asks for the column itself.

	`column_exists?` must not decide during a rollback. There Rails records the
	line and runs its inverse, `remove_column`, for a column that does exist.
**/
class RailsMigrationColumnGuard {
	public static function addColumnLines(table:String, column:String, type:String, options:Array<String>):Array<String> {
		var add = "add_column :" + table + ", :" + column + ", :" + type + ", " + options.concat(["if_not_exists: true"]).join(", ");
		if (options.indexOf("null: false") == -1 || Lambda.exists(options, option -> StringTools.startsWith(option, "default: "))) {
			return [add];
		}
		return ["# Rails on SQLite does not read if_not_exists for a NOT NULL column.",
			add
			+ " if reverting? || !column_exists?(:"
			+ table
			+ ", :"
			+ column
			+ ")"];
	}

	/** `AddTimestampsIfNotExists`. `add_timestamps` reads `if_not_exists` on no database. **/
	public static function addTimestampsLines(table:String, options:Array<String>):Array<String> {
		var nullable = Lambda.exists(options, option -> StringTools.startsWith(option, "null: "));
		var all = nullable ? options : ["null: false"].concat(options);
		return addColumnLines(table, "created_at", "datetime", all).concat(addColumnLines(table, "updated_at", "datetime", all));
	}
}
#end
