import undeclared.ColumnlessNote;

/** A model without a @:railsColumn has open query criteria. Code like this can be correct,
	so it compiles with a warning at the model. **/
class Main {
	static function main() {
		var notes = ColumnlessNote.where({title: "kept"});
		Sys.println(notes == null);
	}
}
