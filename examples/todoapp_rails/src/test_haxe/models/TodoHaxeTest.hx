package test_haxe.models;

import models.Priority;
import models.Todo;
import rails.test.Assert.*;
import rails.test.Dsl.*;

// Haxe-authored Rails model test.
//
// Demonstrates: `@:railsTest` materializes an ordinary Rails Minitest file
// under `test/generated`, while the source stays typed Haxe.
// Type safety: model creation uses typed field names (`isCompleted`, `userId`)
// that lower to Rails-native columns, and `Todo.f.title` makes `pluck` reject
// fields from the wrong model at Haxe compile time.
// IntelliSense: editors should complete `Todo.create`, `Todo.incomplete`,
// `Todo.f.title`, and assertion helpers such as `equal`.
// Ruby/Rails output: `test/generated/models/todo_haxe_test.rb` with
// `ActiveSupport::TestCase` methods and Minitest assertions. The user comes
// from `TodoappModelTest.createUser`, a helper of the shared Haxe base of the
// model tests, which the file defines as a private method.
@:railsTest("models/todo_haxe_test")
class TodoHaxeTest extends TodoappModelTest {
	// `@:railsTests` marks a compile-time declaration host. RailsHx consumes
	// top-level `test(...)` calls here and emits idiomatic Rails `test "..." do`
	// blocks, so authors do not have to invent redundant Haxe method names.
	@:railsTests
	static function define():Void {
		test("typed incomplete scope returns typed titles", () -> {
			var user = TodoappModelTest.createUser("haxe test owner", "haxe-test-owner@example.test", Admin);
			Todo.create({
				title: "ship haxe tests",
				notes: "generated Minitest",
				isCompleted: false,
				userId: user.id
			});
			Todo.create({
				title: "hide completed work",
				notes: "done",
				isCompleted: true,
				userId: user.id
			});

			equal(["ship haxe tests"], Todo.incomplete().pluck(Todo.f.title));
		});

		test("openFor lists the open todos of one user, urgent work first", () -> {
			var user = TodoappModelTest.createUser("haxe owner", "haxe-open-owner@example.test", Admin);
			var other = TodoappModelTest.createUser("haxe other", "haxe-open-other@example.test", Member);
			var first = Todo.create({title: "b later", userId: user.id});
			Todo.create({title: "a later", userId: user.id});
			Todo.create({title: "soon", priority: High, userId: user.id});
			Todo.create({title: "now", priority: Urgent, userId: user.id});
			Todo.create({
				title: "finished",
				priority: Urgent,
				isCompleted: true,
				userId: user.id
			});
			Todo.create({title: "someone else", priority: Urgent, userId: other.id});

			equal(Priority.Normal, first.priority);
			equal(["now", "soon", "a later", "b later"], Todo.openFor(user.id).pluck(Todo.f.title));
		});
	}
}
