package admin;

/**
	The typed mixin on TodoItem is the only reference to this empty module.
	Rails must still be able to load Admin::Trackable when Ruby runs include.
**/
@:rubyModule
class Trackable {}
