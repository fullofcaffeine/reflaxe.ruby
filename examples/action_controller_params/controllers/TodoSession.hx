package controllers;

import rails.action_controller.SessionKey;

// Typed session keys of the example controller.
//
// Demonstrates: each key fixes its Rails name and its value type in one place.
// `TodosController.sessionVisit` reads them back on the next request.
// Type safety: `session().set(TodoSession.visitCount, "1")` does not compile
// (String should be Int), and there is no factory for a value type that the
// Rails cookie store would change on the way back, such as an object (it
// returns as a Hash with String keys) or a Symbol (it returns as a String).
// `SessionKey.int("visitCount")` is a compile error: the argument is the Rails
// name, written as Ruby writes it.
// IntelliSense: `SessionKey.` lists one factory per allowed value type.
// Ruby output: nothing for this class. The keys are `static inline final`, so
// Haxe copies each one into its use, and the compiler emits
// `session[:visit_count]`.
class TodoSession {
	public static inline final visitCount = SessionKey.int("visit_count");
	public static inline final visitTrail = SessionKey.intArray("visit_trail");
	public static inline final visitRatio = SessionKey.float("visit_ratio");
	public static inline final returningVisitor = SessionKey.bool("returning_visitor");
	public static inline final lastPath = SessionKey.string("last_path");
}
