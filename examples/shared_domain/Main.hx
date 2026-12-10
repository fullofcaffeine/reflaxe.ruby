import domain.TodoDraftVectors;

/**
	Ruby entrypoint for the executable two-target domain contract.

	The vectors and behavior remain target-neutral. Only stdout belongs here
	because `Sys.print` is a system-target API rather than a browser API.

	Mistake prevented: validation rules that differ between the server and the
	browser, and a new error kind that one side forgets to handle.

	Try it: in `domain/TodoDraftContract.hx`, delete the
	`case PriorityOutOfRange(...)` branch of `encodeError`
	-> Unmatched patterns: PriorityOutOfRange

	Negative fixture: `negative/UnhandledErrorKind.hx` makes that mistake and
	must fail to compile on Ruby and on JavaScript;
	`npm run test:full-stack-shared-behavior` checks it.
**/
class Main {
	static function main():Void {
		Sys.print(TodoDraftVectors.render());
	}
}
