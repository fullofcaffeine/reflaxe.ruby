package models;

// A constructor that only calls super is allowed: the emitted model has no initialize method.
// Its callbacks also show the four after_*_commit names.
@:railsModel("drafts")
class Draft extends rails.active_record.Base<Draft> {
	@:railsColumn public var title:Null<String>;

	public function new() {
		super();
	}

	@:railsCallback("after_initialize")
	public function applyDefaults():Void {
		if (title == null) {
			title = "untitled";
		}
	}

	@:railsCallback("after_create_commit") function created():Void {}

	@:railsCallback("after_update_commit") function updated():Void {}

	@:railsCallback("after_destroy_commit") function removed():Void {}

	@:railsCallback("after_save_commit") function stored():Void {}
}
