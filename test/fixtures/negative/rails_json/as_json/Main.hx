import rails.macros.ControllerDsl.asJson;

@:railsModel("users")
class User extends rails.active_record.Base<User> {
	@:railsColumn
	public var name:String;

	@:railsColumn({nullable: true})
	public var bornOn:Null<ruby.Date>;

	@:railsColumn
	public var age:Int;

	@:hasMany
	public var notes:rails.ActiveRecord.HasMany<Note>;

	@:hasOne
	public var firstNote:rails.ActiveRecord.HasOne<Note>;

	@:validates({presence: true})
	public var nameValidation:rails.ActiveRecord.Validation<String>;

	public function nickname():Null<String> {
		return null;
	}

	function secret():String {
		return name;
	}

	public function older(years:Int):Int {
		return age + years;
	}
}

@:railsModel("notes")
class Note extends rails.active_record.Base<Note> {
	@:railsColumn
	public var text:String;

	@:railsColumn
	public var userId:Int;

	@:belongsTo
	public var user:rails.ActiveRecord.BelongsTo<User>;
}

typedef Misspelled = {nmae:String}
typedef WithoutKey = {id:Int}
typedef WithArgument = {older:Int}
typedef OfRails = {save:Bool}
typedef OfPrivate = {secret:String}
typedef WrongType = {age:String}
typedef CanBeNull = {bornOn:String}
typedef MethodCanBeNull = {nickname:String}
typedef AssociationCanBeNull = {firstNote:{text:String}}
typedef OneOfMany = {notes:{text:String}}
typedef AsText = {?firstNote:String}
typedef InnerMistake = {notes:Array<NoteJson>}
typedef NoteJson = {txt:String}
typedef Endless = {notes:Array<EndlessNote>}
typedef EndlessNote = {user:Endless}
typedef WithRecord = {notes:Array<Note>}
typedef Correct = {name:String, notes:Array<{text:String}>}

class Main {
	static function main() {
		var user = User.first();
		var users = User.all();
		trace(asJson(user, Misspelled));
		trace(asJson(user, WithoutKey));
		trace(asJson(user, WithArgument));
		trace(asJson(user, OfRails));
		trace(asJson(user, OfPrivate));
		trace(asJson(user, WrongType));
		trace(asJson(user, CanBeNull));
		trace(asJson(user, MethodCanBeNull));
		trace(asJson(user, AssociationCanBeNull));
		trace(asJson(user, OneOfMany));
		trace(asJson(user, AsText));
		trace(asJson(users, InnerMistake));
		trace(asJson(users, Endless));
		trace(asJson(user, WithRecord));
		trace(asJson(user, String));
		trace(asJson(user, Missing));
		trace(asJson(user, [Correct]));
		trace(asJson(user.nmae, Correct));
		trace(asJson("Ada", Correct));
		trace(asJson(User, Correct));
		trace(asJson(users.toArray(), Correct));
		trace(asJson(user));
		// The result has the type, so a wrong use of it does not compile.
		var row = asJson(user, Correct);
		trace(row.passwordDigest);
		trace(row.notes[0].txt);
	}
}
