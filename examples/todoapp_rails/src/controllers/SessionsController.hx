package controllers;

import app.auth.UserAuth;
import models.User;
import rails.action_controller.Status;
import routes.Routes;

// The guest session. Devise owns the usual sign in and sign out.
@:railsController
class SessionsController extends ApplicationController {
	public function createGuest() {
		var guest:Null<User> = User.findBy({email: "guest@example.test"});
		if (guest == null) {
			guest = User.create({
				name: "Guest Workspace",
				email: "guest@example.test",
				role: Guest,
				password: "password123",
				passwordConfirmation: "password123"
			});
		}
		if (!guest.persisted()) {
			flash.alert("The guest workspace could not be prepared. Please sign in with the seeded demo account.");
			redirectToLocation(Routes.newUserSessionPath(), {status: Status.seeOther});
			return;
		}
		UserAuth.signIn(this, guest);
		flash.notice("Signed in as the guest workspace");
		redirectToLocation(Routes.todosPath(), {status: Status.seeOther});
	}
}
