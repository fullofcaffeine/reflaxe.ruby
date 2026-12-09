import models.ScopeAuthor;

// Positive fixture for model refs in ordinary code: each ref below goes
// straight to a typed ActiveRecord API, which reads the Rails name from the
// ref metadata. The inline ref `ScopeAuthor.emailField` is a String constant,
// so it is a valid value. The smoke compares the generated Ruby.
class ModelRefApiMain {
	static function main():Void {
		var ordered = ScopeAuthor.order(ScopeAuthor.f.email.asc()).limit(2);
		var emails = ScopeAuthor.pluck(ScopeAuthor.fields.email);
		var matching = ScopeAuthor.where({email: "ada@example.test"});
		var column:String = ScopeAuthor.emailField;
		Sys.println(ordered == null || emails == null || matching == null);
		Sys.println(column);
	}
}
