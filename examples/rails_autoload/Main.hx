import admin.TodoDefaults;

// Rails autoload smoke entrypoint.
//
// Demonstrates: Rails mode output under the generated support root with
// Zeitwerk-friendly constants/packages, and static initializers that load in
// a safe order without a loader file (`admin.TodoDefaults`).
// Type safety: `admin.TodoItem` is resolved as a Haxe package/class, so package
// or class renames fail before Rails boots.
// IntelliSense: editors should complete `admin.TodoItem` from the Haxe package.
// Ruby output: `Admin::TodoItem` in the generated Rails autoload tree.
class Main {
	static function main() {
		var todo:admin.TodoItem = null;
		Sys.println(todo == null);
		Sys.println(TodoDefaults.title);
		Sys.println(TodoDefaults.limit);
		Sys.println(TodoDefaults.summary);
	}
}
