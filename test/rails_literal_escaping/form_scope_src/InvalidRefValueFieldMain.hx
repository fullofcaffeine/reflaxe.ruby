import models.ScopeAuthor;

// Negative fixture: this file must NOT compile.
//
// A field ref unifies with String, but the ref table `ScopeAuthor.f` is not
// in the Ruby model. This would emit
// `HXRuby.reflect_field(ScopeAuthor.f, "email")`.
class InvalidRefValueFieldMain {
	static function main():Void {
		var column:String = ScopeAuthor.f.email;
		Sys.println(column);
	}
}
