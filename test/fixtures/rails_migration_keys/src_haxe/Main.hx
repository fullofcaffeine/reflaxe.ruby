import migrations.AddBodyToNotes;
import migrations.CreateBlog;
import migrations.CreateNotes;
import migrations.IndexNoteTitles;
import migrations.NameOwnerForeignKey;
import migrations.RenameNoteTitle;

/** Foreign keys of model-derived migrations, a backfill, and old migrations: the entry point keeps the migrations in the compile. **/
class Main {
	static final migrations:Array<Class<rails.migration.Migration>> = [];

	static function main():Void {
		Sys.println(migrations.length);
	}
}
