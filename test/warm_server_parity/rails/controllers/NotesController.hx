package controllers;

// Emits `app/controllers/notes_controller.rb`. The gate edits the body of
// `index` without touching any other file.
@:railsController
class NotesController extends rails.action_controller.Base {
	static final lifecycle = [];

	public function index():Void {}
}
