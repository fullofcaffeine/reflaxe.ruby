import models.ColumnlessNote;
import models.Draft;
import models.GuardedNote;
import models.Note;
import models.Report;
import models.Tier;

class Main {
	static function main() {
		var notes = ColumnlessNote.where({title: "kept"});
		Sys.println(notes == null);
		Sys.println(Note == null);
		Sys.println(GuardedNote == null);
		Sys.println(Report.limitValue + Report.name.length);
		Sys.println(Draft == null);
		Sys.println(Tier == null);
	}
}
