import models.ScopeAuthor;

// Negative fixture: this file must NOT compile.
//
// `describe` is an ordinary function, not a typed ref API, so the ref would
// be compiled as a value.
class InvalidRefValueArgumentMain {
	static function describe(column:String):String {
		return "column " + column;
	}

	static function main():Void {
		Sys.println(describe(ScopeAuthor.fields.email));
	}
}
