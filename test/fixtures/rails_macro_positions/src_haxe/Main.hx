import channels.PersonConnection;
import controllers.EntriesController;
import jobs.EntryJob;
import mailers.EntryMailer;

/** The valid base of the cases in `../cases.json`. Each case edits one file of it. **/
class Main {
	static function main():Void {
		Sys.println(EntryMailer == null || EntriesController == null || EntryJob == null || PersonConnection == null);
	}
}
