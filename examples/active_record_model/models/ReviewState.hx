package models;

// Enum abstract for a nullable string enum column.
//
// Demonstrates: `@:railsEnum({validate: true})` on a `Null<ReviewState>`
// field. The names and the stored strings are the same, so no `values`
// mapping is needed.
// Ruby output: none. `Todo` emits
// `enum :review, {pending: "pending", approved: "approved"}, validate: {allow_nil: true}`.
enum abstract ReviewState(String) {
	var Pending = "pending";
	var Approved = "approved";
}
