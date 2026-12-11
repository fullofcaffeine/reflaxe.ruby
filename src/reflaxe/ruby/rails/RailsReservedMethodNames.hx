package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Expr.Position;
import haxe.macro.Type.ClassType;
import reflaxe.data.ClassFuncData;
import reflaxe.ruby.compiler.RubyMethodFields;
import reflaxe.ruby.naming.RubyMemberNames;
import reflaxe.ruby.naming.RubyNaming;

using reflaxe.helpers.ClassFieldHelper;

/**
	Method names that Rails cannot use for a mailer action or a model scope.

	Both are names of class methods that every Ruby class, or every Active
	Record model, already has. Rails reaches a mail action and defines a scope
	through the class, so such a name compiles to valid Ruby that fails when
	Rails runs it. The compiler stops the build with a coded diagnostic
	(`RailsDiagnosticText`) instead.
**/
class RailsReservedMethodNames {
	/**
		The class method names that Active Record's `scope` always refuses:
		`ActiveRecord::AttributeMethods::RESTRICTED_CLASS_METHODS`, which
		`dangerous_class_method?` reads (activerecord `attribute_methods.rb`;
		the check is in `scoping/named.rb`). Rails also refuses a scope named
		after another Active Record class method (`all`, `where`) or a Relation
		method; those are not checked here, because the rule compares the
		method owners at run time.
	**/
	static final RESTRICTED_SCOPE_NAMES = ["private", "public", "protected", "allocate", "new", "name", "superclass"];

	/**
		The methods that a Rails mailer class defines (`RubyMethodFields.railsArtifactMethods`),
		after a check that no mail action has the Ruby name `new`.

		Why: Rails sends mail through a call on the mailer class.
		`UserMailer.welcome(...)` is not defined, so ActionMailer's class-level
		`method_missing` returns a `MessageDelivery` that runs the instance
		method `welcome` later (actionmailer `base.rb`). `new` is defined on
		every class: `UserMailer.new(...)` creates a mailer object, so the call,
		`deliver_later`, and `ActionMailer::MailDeliveryJob` never reach the
		action. With arguments it raises ArgumentError (the mailer constructor
		takes none); without them it returns a mailer, and `deliver_now` then
		raises NoMethodError. Only `UserMailer.with(...).new(...)` happens to
		reach the action, because the parameterized wrapper has no `new` of
		its own.

		Before the `@:native("new")` fix of haxe_ruby-jlqg.80 the compiler did
		not emit such a method at all, so every call failed. Every public
		instance method of a mailer is an action in Rails. A private Haxe
		method is a private Ruby method and no action
		(`RailsActionVisibility`); the check still covers it, so a method does
		not start to fail when it becomes public.
	**/
	public static function mailerMethods(classType:ClassType, funcFields:Array<ClassFuncData>):Array<ClassFuncData> {
		var methods = RubyMethodFields.railsArtifactMethods(funcFields);
		for (field in methods) {
			if (!field.isStatic && RubyMemberNames.lookup(classType, field.field.name) == "new") {
				Context.error(RailsDiagnosticText.mailerActionNamedNew(classType.name, field.field.getHaxeName()), field.field.pos);
			}
		}
		return methods;
	}

	/**
		Stops the build for a `@:railsScope` name that Active Record refuses.
		`scope` is the name as written: the `@:railsScope("...")` argument, or
		the method name. The emitted Ruby name is checked too, because
		`RubyNaming.toMethodName` converts the spelling.
	**/
	public static function validateScopeName(scope:String, pos:Position):Void {
		if (RESTRICTED_SCOPE_NAMES.contains(scope) || RESTRICTED_SCOPE_NAMES.contains(RubyNaming.toMethodName(scope))) {
			Context.error(RailsDiagnosticText.modelScopeNameReserved(scope, RESTRICTED_SCOPE_NAMES), pos);
		}
	}
}
#end
