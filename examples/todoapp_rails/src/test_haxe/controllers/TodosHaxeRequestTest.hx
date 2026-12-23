package test_haxe.controllers;

import app.auth.UserAuth;
import devisehx.test.IntegrationHelpers;
import models.ChatMessage;
import models.Priority;
import models.Role;
import models.Todo;
import models.User;
import rails.action_controller.Status;
import rails.test.ActionCableAssert.*;
import rails.test.Assert.*;
import rails.test.Dsl.*;
import rails.test.Request.*;
import rails.test.RequestParams;
import rails.test.RequestTestCase;
import routes.Routes;
import shared.ChatRoomContract;

// Haxe-authored Rails request test.
//
// Demonstrates: typed request helpers lower to ordinary ActionDispatch calls
// (`get`, `post`, `assert_response`, `assert_redirected_to`) while the test
// still reuses typed Devise scopes and generated route/model refs.
// Type safety: `UserAuth.scope`, `Routes.todosPath`, `Todo.where`, and
// `Todo.f.title` are compile-time checked; the generated Ruby stays vanilla
// Rails/Minitest and includes Devise's native integration helpers.
@:railsTest("controllers/todos_haxe_request_test")
class TodosHaxeRequestTest extends RequestTestCase {
	// A helper that the tests share is an ordinary static function. RailsHx
	// emits each function that a test reaches as a private method below the
	// tests, the place a hand-written Rails test keeps its helpers, so
	// `createUser(...)` becomes `self.create_user(...)` in
	// `test/generated/controllers/todos_haxe_request_test.rb`. A function that
	// no test reaches is not emitted.
	// Type safety: `role` is a `Role`, so a test cannot pass a role that the
	// model does not declare.
	static function createUser(name:String, email:String, role:Role):User {
		return User.create({
			name: name,
			email: email,
			role: role,
			password: "password123",
			passwordConfirmation: "password123"
		});
	}

	@:railsTests
	static function define():Void {
		test("signed-in users can view their board", () -> {
			var user = createUser("Haxe Request User", "request-viewer@example.test", Member);

			IntegrationHelpers.signIn(UserAuth.scope, user);
			assertNoDifference(() -> Todo.count(), () -> {
				get(Routes.todosPath());
				assertResponse(Status.ok);
			});
			includes(responseBody(), "Typed Rails, polished Ruby.");
			includes(responseBody(), "Haxe Request User");
			IntegrationHelpers.signOut(UserAuth.scope);
		});

		test("create accepts typed route and request params", () -> {
			var user = createUser("Haxe Request User", "request-creator@example.test", Member);

			IntegrationHelpers.signIn(UserAuth.scope, user);
			assertDifference(() -> Todo.count(), 1, () -> {
				post(Routes.todosPath(), {
					params: RequestParams.model(Todo.railsParamKey, {
						title: "from haxe request",
						priority: Priority.Urgent,
						notes: "typed request params"
					})
				});
			});

			assertRedirectedTo(Routes.todosPath());
			equal(["from haxe request"], Todo.where({userId: user.id, priority: Urgent}).pluck(Todo.f.title));
			get(Routes.todosPath());
			includes(responseBody(), '<span class="priority-pill is-urgent">Urgent</span>');
			IntegrationHelpers.signOut(UserAuth.scope);
		});

		// Demonstrates the classic Rails failed-create contract from typed Haxe:
		// 422, the record's validation message in the re-rendered form, and the
		// submitted value still in the bound input. The title is only spaces, so
		// `Todo.normalizeTitle` trims it and `presence` rejects it.
		test("invalid create re-renders the bound form with its errors", () -> {
			var user = createUser("Haxe Request User", "request-invalid-creator@example.test", Member);

			IntegrationHelpers.signIn(UserAuth.scope, user);
			assertNoDifference(() -> Todo.count(), () -> {
				post(Routes.todosPath(), {
					params: RequestParams.model(Todo.railsParamKey, {
						title: "   ",
						priority: Priority.High,
						notes: "kept after the failed save"
					})
				});
			});

			assertResponse(Status.unprocessableEntity);
			includes(responseBody(), "field-error");
			includes(responseBody(), "can&#39;t be blank");
			includes(responseBody(), "kept after the failed save");
			includes(responseBody(), '<option selected="selected" value="high">High</option>');
			IntegrationHelpers.signOut(UserAuth.scope);
		});

		test("route param actions expose typed response helpers", () -> {
			var user = createUser("Haxe Route User", "request-routes@example.test", Member);
			Todo.create({
				title: "haxe completed route",
				notes: "typed response helper",
				isCompleted: true,
				userId: user.id
			});

			IntegrationHelpers.signIn(UserAuth.scope, user);
			get(Routes.completedTodosPath());
			assertResponse(Status.ok);
			equal("Completed todos: haxe completed route", responseBody());

			get(Routes.filePath("docs/readme"));
			assertResponse(Status.ok);
			equal("text/plain", responseMediaType());
			equal("RailsHx file route: docs/readme\n", responseBody());
			IntegrationHelpers.signOut(UserAuth.scope);
		});

		// Demonstrates typed association traversal from a Haxe test:
		// `message.user` is a `User` and `user.chatMessages` is a typed
		// `ChatMessage` relation. The generated Ruby is `message.user.name` and
		// `user.chat_messages.pluck(:body)`.
		test("chat rows show the author through the typed association", () -> {
			var user = createUser("Haxe Chat Author", "request-chat-author@example.test", Member);
			var message = ChatMessage.create({body: "typed association row", userId: user.id});
			equal("Haxe Chat Author", message.user.name);
			equal(["typed association row"], user.chatMessages.pluck(ChatMessage.f.body));

			IntegrationHelpers.signIn(UserAuth.scope, user);
			get(Routes.todosPath());
			assertResponse(Status.ok);
			includes(responseBody(), "<strong>Haxe Chat Author</strong>");
			includes(responseBody(), "typed association row");
			IntegrationHelpers.signOut(UserAuth.scope);
		});

		test("chat create broadcasts through the typed Hotwire stream", () -> {
			var user = createUser("Haxe Cable User", "request-cable@example.test", Member);

			IntegrationHelpers.signIn(UserAuth.scope, user);
			assertBroadcasts(ChatRoomContract.streamName(), 1, () -> {
				// A Turbo form submit asks for a Turbo Stream. Without this header
				// the controller takes the HTML fallback and redirects.
				post(Routes.chatMessagesPath(), {
					params: RequestParams.model(ChatMessage.railsParamKey, {body: "typed broadcast"}),
					headers: {Accept: "text/vnd.turbo-stream.html"}
				});
			});
			assertResponse(Status.noContent);
			IntegrationHelpers.signOut(UserAuth.scope);
		});
	}
}
