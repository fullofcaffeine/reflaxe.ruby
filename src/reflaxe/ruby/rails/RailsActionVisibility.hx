package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Type.ClassType;
import haxe.macro.Type.FieldAccess;
import reflaxe.data.ClassFuncData;
import reflaxe.ruby.ast.RubyAST.RubyCallArgument;
import reflaxe.ruby.ast.RubyAST.RubyExpr;

/**
	Keeps the private Haxe instance methods of a Rails controller, mailer,
	mailer preview, or ActionCable channel out of the methods that Rails runs
	by name.

	Why: Rails treats each public instance method of these classes as an
	action. AbstractController's `action_methods` decides which methods a
	route (also a dynamic `:action` segment) and `Mailer.name(...)` can run,
	ActionCable's `action_methods` decides which methods a client `perform`
	can run, and `ActionMailer::Preview.emails` lists the previews. Earlier
	releases emitted every Haxe method as a public Ruby method, so a private
	helper such as `requireAdmin` was an action, and a request to it skipped the
	filters that `only:` scopes to the real actions (haxe_ruby-fj0j.41).

	How: `methodLines` emits each private Haxe instance method below one Ruby
	`private` line at the end of the class body, the Rails convention. Rails
	calls filters (`before_action :name`), `rescue_from ... with: :name`,
	`helper_method` helpers, and the ActionCable `subscribed`/`unsubscribed`
	callbacks through `send` or without a receiver, which a private method
	allows. The compiler writes calls on the current object as
	`self.name(...)`, which Ruby allows for a private method (Ruby 2.7 and
	later; the gem requires 3.3).

	Haxe also allows a call of a private method on another receiver: in a
	static method of the class, in a class that `@:access`, `@:allow`, or
	`@:privateAccess` opens, through a public property whose getter is
	private, and in an `inline` method expanded in another class. `reach`
	lowers such a call to `receiver.__send__(:name, ...)`. `__send__` and not
	`send`, because a Haxe class may declare its own `send`.

	Why `private` and not `protected`: both keep a method out of the action
	list. `protected` also accepts a call on another instance of the class from
	an instance method, but none of the other receivers above, so `reach` is
	needed in both cases. `private` is the visibility of Rails' own base-class
	callbacks and the one Rails authors write.

	Not affected:

	- Static methods. Rails dispatches instance methods only.
	- Jobs. ActiveJob calls `perform` without a receiver and no client chooses
	  a job method by name.
	- ActionCable connections. ActionCable calls `connect` and `disconnect`
	  only when `respond_to?` is true, and `respond_to?` is false for a private
	  method: a private `connect` would silently skip authentication.
	- Models, tests, and other classes: no Rails dispatch by public name. The
	  opt-in accessor rule for other classes is `RubyPrivateFields`.
	- Reflection: hxruby's `Reflect.field` and `Reflect.getProperty` look up
	  public methods, so they do not see a private method of these classes.
**/
class RailsActionVisibility {
	/** True for a class whose instance methods Rails dispatches by public name; set by `reset`. **/
	static var dispatchesByName:ClassType->Bool = _ -> false;

	/** Called at the start of each build with the compiler's test for controllers, mailers, mailer previews, and channels. **/
	public static function reset(isDispatchClass:ClassType->Bool):Void {
		dispatchesByName = isDispatchClass;
	}

	/**
		True when `field`, a method that a dispatch class emits, is a private
		Ruby method: an instance method that is not public in Haxe.
	**/
	public static function isPrivate(field:ClassFuncData):Bool {
		return !field.isStatic && !field.field.isPublic;
	}

	/**
		The Ruby lines of the methods of a dispatch class: the public methods
		in source order, then `after` (the late static initializers, which may
		call a static method), then a `private` line and the private methods.

		`render` compiles every method in source order first, so the requires
		and local names the methods add do not depend on their visibility.
	**/
	public static function methodLines(fields:Array<ClassFuncData>, render:ClassFuncData->Array<String>, after:() -> Array<String>):Array<String> {
		var visible:Array<String> = [];
		var hidden:Array<String> = [];
		for (field in fields) {
			var lines = render(field);
			if (isPrivate(field)) {
				hidden = hidden.concat(lines);
			} else {
				visible = visible.concat(lines);
			}
		}
		var out = visible.concat(after());
		return hidden.length == 0 ? out : out.concat(["private"]).concat(hidden);
	}

	/**
		Returns `call`, the lowered call of `access`, so that Ruby accepts it.
		A call of a private method of a dispatch class on a receiver other than
		`self` becomes `receiver.__send__(:name, ...)`; every other call is
		returned unchanged.
	**/
	public static function reach(access:FieldAccess, call:RubyExpr):RubyExpr {
		if (!isPrivateAccess(access)) {
			return call;
		}
		return switch (call) {
			case RubyCall(receiver, name, args) if (!isSelf(receiver)):
				RubyCall(receiver, "__send__", [RubySymbol(name)].concat(args));
			case RubyCallableCall(receiver, name, args, block) if (!isSelf(receiver)):
				RubyCallableCall(receiver, "__send__", [RubyPositionalArgument(RubySymbol(name))].concat(args), block);
			case _:
				call;
		}
	}

	static function isPrivateAccess(access:FieldAccess):Bool {
		switch (access) {
			case FInstance(classRef, _, fieldRef):
				var field = fieldRef.get();
				if (field.isPublic || !field.kind.match(FMethod(_))) {
					return false;
				}
				var owner = declaringClass(classRef.get(), field.name);
				return !owner.isExtern && dispatchesByName(owner);
			case _:
				return false;
		}
	}

	static function isSelf(receiver:Null<RubyExpr>):Bool {
		return receiver == null || receiver.match(RubyLocal("self"));
	}

	/** The class in the superclass chain of `start` that declares the instance method `name`. **/
	static function declaringClass(start:ClassType, name:String):ClassType {
		var current = start;
		while (current != null) {
			for (field in current.fields.get()) {
				if (field.name == name) {
					return current;
				}
			}
			current = current.superClass == null ? null : current.superClass.t.get();
		}
		return start;
	}
}
#end
