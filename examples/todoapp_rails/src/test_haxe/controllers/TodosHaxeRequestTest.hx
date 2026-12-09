package test_haxe.controllers;

import app.auth.UserAuth;
import devisehx.test.IntegrationHelpers;
import models.ChatMessage;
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
	@:railsTests
	static function define():Void {
		test("signed-in users can view their board", () -> {
			var user = User.create({
				name: "Haxe Request User",
				email: "request-viewer@example.test",
				role: Member,
				password: "password123",
				passwordConfirmation: "password123"
			});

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
			var user = User.create({
				name: "Haxe Request User",
				email: "request-creator@example.test",
				role: Member,
				password: "password123",
				passwordConfirmation: "password123"
			});

			IntegrationHelpers.signIn(UserAuth.scope, user);
			assertDifference(() -> Todo.count(), 1, () -> {
				post(Routes.todosPath(), {
					params: RequestParams.model(Todo.railsParamKey, {
						title: "from haxe request",
						notes: "typed request params"
					})
				});
			});

			assertRedirectedTo(Routes.todosPath());
			equal(["from haxe request"], Todo.where({userId: user.id}).pluck(Todo.f.title));
			IntegrationHelpers.signOut(UserAuth.scope);
		});

		// Demonstrates the classic Rails failed-create contract from typed Haxe:
		// 422, the record's validation message in the re-rendered form, and the
		// submitted value still in the bound input. The title is only spaces, so
		// `Todo.normalizeTitle` trims it and `presence` rejects it.
		test("invalid create re-renders the bound form with its errors", () -> {
			var user = User.create({
				name: "Haxe Request User",
				email: "request-invalid-creator@example.test",
				role: Member,
				password: "password123",
				passwordConfirmation: "password123"
			});

			IntegrationHelpers.signIn(UserAuth.scope, user);
			assertNoDifference(() -> Todo.count(), () -> {
				post(Routes.todosPath(), {
					params: RequestParams.model(Todo.railsParamKey, {
						title: "   ",
						notes: "kept after the failed save"
					})
				});
			});

			assertResponse(Status.unprocessableEntity);
			includes(responseBody(), "field-error");
			includes(responseBody(), "can&#39;t be blank");
			includes(responseBody(), "kept after the failed save");
			IntegrationHelpers.signOut(UserAuth.scope);
		});

		test("route param actions expose typed response helpers", () -> {
			var user = User.create({
				name: "Haxe Route User",
				email: "request-routes@example.test",
				role: Member,
				password: "password123",
				passwordConfirmation: "password123"
			});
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
			var user = User.create({
				name: "Haxe Chat Author",
				email: "request-chat-author@example.test",
				role: Member,
				password: "password123",
				passwordConfirmation: "password123"
			});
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
			var user = User.create({
				name: "Haxe Cable User",
				email: "request-cable@example.test",
				role: Member,
				password: "password123",
				passwordConfirmation: "password123"
			});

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
