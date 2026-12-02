import controllers.OwnedNotesController;
import models.OwnedNote;

// The same app after its HHX view class was removed. Compiling this entry
// point over the output of `Main` proves that the stale ERB file is deleted
// and that its manifest entry is dropped.
class WithoutViewMain {
	static function main():Void {
		var controller:Class<OwnedNotesController> = OwnedNotesController;
		var model:Class<OwnedNote> = OwnedNote;
		Sys.println(controller != null && model != null);
	}
}
