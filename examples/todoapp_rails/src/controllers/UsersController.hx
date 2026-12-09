package controllers;

import app.auth.UserAuth;
import models.User;
import rails.action_controller.Status;
import rails.action_view.Template;
import rails.macros.ControllerDsl.beforeAction;
import rails.macros.ParamsMacro;
import rails.macros.ViewMacro;
import routes.Routes;
import views.ApplicationLayoutView;
import views.UserManagementView;

typedef UserIndexLocals = {
	var users:Array<User>;
	var currentUser:User;
	var formUser:User;
}

// Typed user management controller.
//
// Demonstrates: a second RailsHx controller/view route in the todoapp, still
// rendered through typed locals and HHX.
// Type safety: `User.f.name.asc()` keeps ordering tied to the typed model field,
// and `Template.of(UserManagementView) : Template<UserIndexLocals>` checks the
// rendered locals object.
// IntelliSense: editors should complete `User.f.*`, relation chains, and
// `UserIndexLocals` fields.
// Ruby/Rails output: a normal Rails controller rendering a generated ERB view.

@:railsController
class UsersController extends ApplicationController {
	static final lifecycle = {
		// Order matters, as in Rails: Devise signs the user in first, then the
		// app-owned admin guard runs. `requireAdmin` is a typed method ref, so a
		// renamed or removed guard is a compile error, not a Rails boot error.
		beforeAction(UserAuth.authenticate);
		beforeAction(requireAdmin);
	};

	public function index() {
		renderIndex(UserAuth.currentRequired(this), User.build({role: "member"}), null);
	}

	// The two password keys are raw strings because Devise owns them as
	// transient attributes, not columns, so there is no `User.f.password` ref.
	// Known limit: raw permit strings are not checked. A typo such as
	// "pasword" compiles and Rails silently drops the param.
	public function create() {
		var attrs = ParamsMacro.requirePermit(this.params(), User.railsParamKey, [User.f.name, User.f.email, User.f.role, "password", "password_confirmation"]);
		var user = User.create(attrs);
		if (!user.persisted()) {
			this.flash.alertNow("Could not save user. Review the highlighted details and try again.");
			renderIndexUnprocessable(UserAuth.currentRequired(this), user, null);
			return;
		}
		this.flash.notice("User saved");
		redirectToLocation(Routes.usersPath(), {status: Status.seeOther});
	}

	public function update() {
		var attrs = ParamsMacro.requirePermit(this.params(), User.railsParamKey, [User.f.name, User.f.email, User.f.role]);
		var user = User.find(paramId());
		if (!user.update(attrs)) {
			this.flash.alertNow("Could not update user. Review the details and try again.");
			// Re-render with the record that failed. `update` leaves the
			// submitted values and the validation errors on `user`, so its card
			// shows both. A fresh `User.build` here would drop them.
			renderIndexUnprocessable(UserAuth.currentRequired(this), User.build({role: "member"}), user);
			return;
		}
		this.flash.notice("User updated");
		redirectToLocation(Routes.usersPath(), {status: Status.seeOther});
	}

	public function destroy() {
		var user = User.find(paramId());
		if (user.id == UserAuth.currentRequired(this).id) {
			this.flash.alert("Admins cannot delete their own active session");
		} else {
			user.destroy();
			this.flash.notice("User removed");
		}
		redirectToLocation(Routes.usersPath(), {status: Status.seeOther});
	}

	function renderIndex(currentUser:User, formUser:User, rejectedUser:Null<User>):Void {
		ViewMacro.renderTemplateWithLayout(this, (Template.of(UserManagementView) : Template<UserIndexLocals>), {
			users: usersForIndex(rejectedUser),
			currentUser: currentUser,
			formUser: formUser
		}, Template.layout(ApplicationLayoutView));
	}

	function renderIndexUnprocessable(currentUser:User, formUser:User, rejectedUser:Null<User>):Void {
		ViewMacro.renderTemplateWithLayoutStatus(this, (Template.of(UserManagementView) : Template<UserIndexLocals>), {
			users: usersForIndex(rejectedUser),
			currentUser: currentUser,
			formUser: formUser
		}, Template.layout(ApplicationLayoutView), Status.unprocessableEntity);
	}

	// The user list for the page. After a failed update, the rejected record
	// takes the place of its stored row, so that user's card renders the
	// submitted values and the validation errors instead of the database state.
	function usersForIndex(rejectedUser:Null<User>):Array<User> {
		var users:Array<User> = [];
		for (user in User.order(User.f.name.asc()).toArray()) {
			users.push(rejectedUser != null && user.id == rejectedUser.id ? rejectedUser : user);
		}
		return users;
	}

	// `before_action :require_admin`. Rails halts the action when a filter
	// redirects, so the actions above never run for a non-admin.
	function requireAdmin():Void {
		if (UserAuth.currentRequired(this).canManageUsers()) {
			return;
		}
		this.flash.alert("Admin access is required for user management");
		redirectToLocation(Routes.todosPath(), {status: Status.seeOther});
	}

	function paramId():Int {
		var raw = this.params().get("id");
		var parsed = raw == null ? null : Std.parseInt(raw);
		return parsed == null ? 0 : parsed;
	}
}
