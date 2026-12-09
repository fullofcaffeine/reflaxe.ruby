import models.ScopeAuthor;

// Negative fixture: this file must NOT compile.
//
// An attachment ref has no Ruby value either: `ScopeAuthor.attachments` is
// not in the Ruby model.
class InvalidRefValueAttachmentMain {
	static function main():Void {
		var avatar = ScopeAuthor.attachments.avatar;
		Sys.println(avatar != null);
	}
}
