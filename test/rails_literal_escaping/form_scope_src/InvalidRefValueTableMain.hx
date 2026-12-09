import models.ScopeAuthor;

// Negative fixture: this file must NOT compile.
//
// The whole ref table is compile-time only. This would emit `ScopeAuthor.f`,
// a method that the Ruby model does not have.
class InvalidRefValueTableMain {
	static function main():Void {
		var table = ScopeAuthor.f;
		Sys.println(table != null);
	}
}
