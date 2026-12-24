package controllers;

import app.auth.UserAuth;
import models.User;
import rails.action_controller.Status;
import rails.macros.ControllerDsl.*;
import routes.Routes;
import views.UserManagementView;

// User management, for admins only.
@:railsController
class UsersController extends ApplicationController {
	static final lifecycle = {
		beforeAction(UserAuth.authenticate);
		beforeAction(requireAdmin);
	};

	public function index() {
		renderIndex(User.build({role: Member}), null, Status.ok);
	}

	public function create() {
		var user = User.build(permit(User, [name, email, role, password, passwordConfirmation]));
		if (!user.save()) {
			flash.alertNow("Could not save user. Review the highlighted details and try again.");
			renderIndex(user, null, Status.unprocessableEntity);
			return;
		}
		flash.notice("User saved");
		redirectToLocation(Routes.usersPath(), {status: Status.seeOther});
	}

	public function update() {
		var user = User.find(params().route("id"));
		if (!user.update(permit(User, [name, email, role]))) {
			flash.alertNow("Could not update user. Review the details and try again.");
			renderIndex(User.build({role: Member}), user, Status.unprocessableEntity);
			return;
		}
		flash.notice("User updated");
		redirectToLocation(Routes.usersPath(), {status: Status.seeOther});
	}

	public function destroy() {
		var user = User.find(params().route("id"));
		if (user.id == UserAuth.currentRequired(this).id) {
			flash.alert("Admins cannot delete their own active session");
		} else {
			user.destroy();
			flash.notice("User removed");
		}
		redirectToLocation(Routes.usersPath(), {status: Status.seeOther});
	}

	// `rejected` replaces its stored row, so the card of that user shows the
	// submitted values and their errors.
	function renderIndex(formUser:User, rejected:Null<User>, status:Status):Void {
		var users = User.order(User.f.name.asc()).toArray();
		renderView(UserManagementView, {
			users: [for (user in users) rejected != null && user.id == rejected.id ? rejected : user],
			openWork: User.openWork(),
			currentUser: UserAuth.currentRequired(this),
			formUser: formUser
		}, {status: status});
	}

	function requireAdmin():Void {
		if (!UserAuth.currentRequired(this).canManageUsers()) {
			flash.alert("Admin access is required for user management");
			redirectToLocation(Routes.todosPath(), {status: Status.seeOther});
		}
	}
}
