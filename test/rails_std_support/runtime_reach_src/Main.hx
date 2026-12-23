import models.NoteKind;
import services.KindText;

/**
	One file of each kind that Rails loads by path or through Zeitwerk. No class
	that is compiled here requires `hxruby/core.rb` for the preview or the test.
**/
class Main {
	static function main() {
		Sys.println(KindText.of(Named("n")));
	}
}
