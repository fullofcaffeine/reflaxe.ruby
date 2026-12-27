package routes;

import controllers.HealthController;
import controllers.PostsController;
import controllers.ProfilesController;
import controllers.admin.PostsController as AdminPostsController;
import models.Post;
import models.Profile;
import rails.macros.RoutesDsl.*;

// Haxe-owned routes are source-of-truth for this fixture. The compiler checks
// typed controller/action refs, checked route names/paths/constants, and then
// emits ordinary Rails config/routes.rb plus a route manifest for parity checks.
@:railsRoutes
class AppRoutes {
	static final routes = {
		root(to(PostsController, index));
		// Direct verb routes demonstrate typed targets plus checked route names.
		get("posts/archive", to(PostsController, archive), {asName: routeName("archived_posts")});
		post("posts", to(PostsController, create));
		match("posts/search", to(PostsController, search), [GET, POST], {asName: routeName("post_search")});
		// Rails path features stay string-shaped because Rails owns the syntax,
		// but RailsHx parses/checks literals for optional and glob segment safety.
		get("photos(/:id)", to(PostsController, showOptional), {asName: routeName("photo_display")});
		get("files/*path", to(PostsController, file), {asName: routeName("file")});
		// Adoption seams can use checked external controller targets while still
		// emitting hand-written-looking Rails routes.
		get("legacy/posts/:id", externalTo("legacy/posts#show"), {asName: routeName("legacy_post")});
		// Mounted Rack apps are explicit Ruby constants so arbitrary Ruby route
		// code does not sneak into canonical typed examples.
		mountExternal(rubyConst("Sidekiq::Web"), at("/sidekiq"), {asName: routeName("sidekiq")});
		defaults({format: "json"}, {
			constraints({id: rx("[0-9]+")}, {
				get("numeric_posts/:id", to(PostsController, show), {asName: routeName("numeric_post")});
			});
		});
		resources(Post, PostsController, {except: [destroy], param: paramName("slug")}, {
			collection({
				get("archived", to(PostsController, archive), {asName: routeName("archived_collection")});
			});
			member({
				patch("publish", to(PostsController, publish), {asName: routeName("publish_post")});
			});
		});
		// This covers the @:native("new") mapping from Haxe newAction to Rails :new.
		resources(resourceName("draft_posts"), PostsController, {only: [newAction]});
		resource(Profile, ProfilesController, {only: [show, update]});
		// `controllers.admin.PostsController` compiles to `Admin::PostsController`
		// in `app/controllers/admin/posts_controller.rb`: the packages below
		// `controllers` are the Rails namespace. Rails resolves a route target
		// relative to the enclosing namespace, so the compiler prints `posts#audit`.
		namespace("admin", {
			get("posts/audit", to(AdminPostsController, audit), {asName: routeName("admin_post_audit")});
			// An `externalTo` literal is printed as written, so Rails reads it
			// relative to the namespace: this is `Admin::Legacy::ReportsController`.
			// The route manifest records the absolute `admin/legacy/reports#index`.
			get("reports", externalTo("legacy/reports#index"), {asName: routeName("admin_legacy_reports")});
		});
		// A typed target always names its own class. `HealthController` is not in
		// the `api` module, so the compiler prints the absolute `/health#show`;
		// a plain `health#show` here would mean `Api::HealthController` to Rails.
		scope("/api", {moduleName: "api", asName: routeName("api")}, {
			get("status", to(HealthController, show), {asName: routeName("status")});
		});
		// An empty `{}` means no options, as in Rails.
		scope("/internal", {}, {
			get("health", to(HealthController, show), {asName: routeName("internal_health")});
		});
		controller(HealthController, {
			get("up", to(HealthController, show), {asName: routeName("health")});
		});
	};
}
