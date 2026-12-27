package app.auth;

import devisehx.Auth;
import devisehx.AuthFilter;
import devisehx.DeviseScope;
import devisehx.RouteResource;
import devisehx.ScopeName;
import models.User;
import rails.action_controller.Base;

// The signed-in user. Devise signs the user in and out.
@:rubyNoEmit
final class UserAuth {
	@:deviseHxRoute({
		schema: 1,
		routeAuthorable: true,
		resource: "users",
		mappingScope: "user",
		rubyClass: "User",
		haxeModel: "models.User"
	})
	public static final scope:DeviseScope<User> = DeviseScope.of(ScopeName.named("user"), RouteResource.named("users"), User);

	@:railsFilterMethod("authenticate_user!")
	public static final authenticate:AuthFilter<User> = Auth.require(scope);

	public static inline function current(controller:Base):Null<User> {
		return Auth.current(controller, scope);
	}

	// Try it: call `UserAuth.currentRequired(this)` in
	// `SessionsController.createGuest`, which has no `beforeAction`. Haxe stops with
	// `Controller action "createGuest" calls a value requiring filter
	// "authenticate_user!"`. In Rails, `current_user` is nil when a user signs in.

	@:railsRequiresFilter("authenticate_user!")
	public static inline function currentRequired(controller:Base):User {
		return Auth.currentRequired(controller, scope);
	}

	public static inline function signedIn(controller:Base):Bool {
		return Auth.signedIn(controller, scope);
	}

	public static inline function signIn(controller:Base, resource:User):Void {
		Auth.signIn(controller, scope, resource);
	}

	public static inline function signOut(controller:Base):Void {
		Auth.signOut(controller, scope);
	}
}
