package negative;

import domain.TodoDraftContract;

// Negative fixture: this file must not compile, for Ruby or for JavaScript.
//
// Mistake: a message table, of the kind a server or a browser keeps next to
// the shared contract, that was written before `PriorityOutOfRange` existed
// and so does not handle it.
// Without a shared closed type: the Ruby side and the JavaScript side each
// keep their own list of error codes, and the side that forgets the new code
// shows no message, or a generic one, with no failure. Here the `switch` over
// `TodoDraftError` has no catch-all case, so the compile lists the missing
// constructor. The check uses no target API, so it holds on both targets.
// Checked by `npm run test:full-stack-shared-behavior`, which compiles this
// file for Ruby and for JavaScript and requires the error below at this file.
// Expected compile error: Unmatched patterns: PriorityOutOfRange
class UnhandledErrorKind {
	static function main():Void {
		message(TitleRequired);
	}

	static function message(error:TodoDraftError):String {
		return switch (error) {
			case TitleRequired: "Enter a title.";
			case TitleTooLong(_, maximum): 'Use at most $maximum characters.';
		};
	}
}
