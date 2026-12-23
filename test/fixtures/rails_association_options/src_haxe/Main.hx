import migrations.CreateLibrary;
import reports.CommentDigest;

/** Association options: the entry point keeps the report and the migration in the compile. **/
class Main {
	static final createLibrary:Class<CreateLibrary> = null;

	static function main():Void {
		Sys.println(CommentDigest == null);
	}
}
