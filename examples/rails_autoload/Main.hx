// Compiler fixture: Rails output paths that Zeitwerk can load.
//
// Demonstrates: Rails mode writes a plain Haxe class under
// `app/lib/railshx/generated`, with a file path and constant name that
// Zeitwerk accepts. (`app/haxe_gen` is the legacy layout.)
// Mistake prevented: a class rename that leaves a stale reference.
// In plain Rails (general knowledge): `NameError: uninitialized constant`
// when the constant is first used.
// Type safety: `admin.TodoItem` is resolved as a Haxe package/class, so package
// or class renames fail before Rails boots.
// Try it: change `admin.TodoItem` to `admin.TodoItm`
// -> Type not found : admin.TodoItm
// IntelliSense: editors should complete `admin.TodoItem` from the Haxe package.
// Ruby output: `Admin::TodoItem` in
// `app/lib/railshx/generated/admin/todo_item.rb`. The `hxruby` runtime goes to
// `app/lib/railshx/runtime/hxruby`.
class Main {
	static function main() {
		var todo:admin.TodoItem = null;
		Sys.println(todo == null);
	}
}
