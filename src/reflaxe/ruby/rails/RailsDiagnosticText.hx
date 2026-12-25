package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import rails.macros.RailsDiagnosticCodes;
import reflaxe.ruby.rails.RailsArtifactConstructors.RailsConstructedArtifact;

/**
	Message text for RailsHx compiler errors that need a stated fix.

	A compiler error must tell the author, or a coding agent, what to change.
	These messages are longer than one line of code, and `RubyCompiler` is at
	its line ceiling, so the wording lives here and the call sites stay short.

	Each message starts with its stable code as a tag (`RailsDiagnosticCodes`),
	then the short rule that the compiler has always reported. Documentation
	and tests match on that first sentence. The sentences after it give the
	fix and, where it helps, one example.

	The functions only build strings. The caller reports the error at its own
	position.
**/
class RailsDiagnosticText {
	/** `metadata` is the Rails artifact metadata, for example `@:railsRoutes`. **/
	public static function requiresRailsMode(metadata:String):String {
		return RailsDiagnosticCodes.tag(RailsDiagnosticCodes.REQUIRES_RAILS_MODE)
			+ metadata
			+ " requires -D reflaxe_ruby_rails. Add the line `-D reflaxe_ruby_rails` to the Haxe build file of the Rails app (build.hxml).";
	}

	public static function formFieldOutsideForm():String {
		return RailsDiagnosticCodes.tag(RailsDiagnosticCodes.FORM_FIELD_OUTSIDE_FORM)
			+ "Rails form field helpers must be used inside <form_with> or H.formWith(...). "
			+ "A form field tag needs the form builder of its form. Move the tag inside "
			+ "<form_with url=${Routes.todosPath()} scope=${Todo.railsParamKey}>...</form_with>. "
			+ "For a field without a form builder, use a *_tag helper such as <text_field_tag>.";
	}

	/** `key` is a key of the locale file, and `isText` is false for a level that holds other keys. **/
	public static function textNotCalled(key:String, isText:Bool):String {
		return RailsDiagnosticCodes.tag(RailsDiagnosticCodes.TEXT_MISUSED)
			+ "\""
			+ key
			+ "\" of the locale file has no value here. "
			+
			(isText ? "Call the text: add `()`, or `({name: value})` when the text has values." : "It holds other keys and is no text. Call one of its texts. For a key that comes from data, write this level as the first argument of I18n.lookup.");
	}

	public static function textValuesNotLiteral():String {
		return RailsDiagnosticCodes.tag(RailsDiagnosticCodes.TEXT_MISUSED)
			+ "The values of a text must be an object literal, such as `({count: todos.length})`, because each one becomes a keyword argument of `t`.";
	}

	public static function textGroupNotNamed():String {
		return RailsDiagnosticCodes.tag(RailsDiagnosticCodes.TEXT_MISUSED)
			+
			"I18n.lookup needs the group itself, such as `Texts.todos.statuses`, because its key becomes the `scope` of `t`. A variable does not have the key.";
	}

	public static function cacheKeyWithoutTimestamp(model:String):String {
		return RailsDiagnosticCodes.tag(RailsDiagnosticCodes.CACHE_KEY_UNCHANGED)
			+ "The key of a "
			+ model
			+ " is the same after each change, because the model has no updated_at column, so the page would show the old "
			+ model
			+ ". Add @:railsTimestamps and the column, or list the values that the fragment shows: `key=${[record.id, record.title]}`.";
	}

	public static function cacheKeyWithoutLocale():String {
		return RailsDiagnosticCodes.tag(RailsDiagnosticCodes.CACHE_KEY_LOCALE)
			+
			"This text depends on the locale, and the key of the <cache> around it does not, so every visitor would see the language of the first one. Add the locale: `key=${[record, I18n.locale]}`.";
	}

	public static function htmlInAttribute(name:String):String {
		return RailsDiagnosticCodes.tag(RailsDiagnosticCodes.TEXT_HTML_IN_ATTRIBUTE)
			+ "The attribute `"
			+ name
			+
			"` cannot hold SafeHtml: Rails prints it without escaping, so a quote in the text ends the attribute. Use a text whose key does not end with `_html`.";
	}

	/** `operation` is the migration operation name: `ExecuteSql` or `DataMigration`. **/
	public static function migrationSqlNotLiteral(operation:String):String {
		return RailsDiagnosticCodes.tag(RailsDiagnosticCodes.MIGRATION_SQL_NOT_LITERAL)
			+ "@:railsMigration "
			+ operation
			+ " expects non-empty literal up and rollback SQL strings. "
			+ "Write both arguments as string literals: first the SQL to run, then the SQL that undoes it, for example "
			+ operation
			+ "(\"UPDATE todos SET priority = 0\", \"UPDATE todos SET priority = NULL\"). "
			+ "A variable, a concatenation or an empty string is rejected, because the rollback must be known at compile time.";
	}

	/** `text` is the refused default, `type` the Rails column type (`date`, `datetime`, or `time`), and `ofModel` is true for a column of `models`, which has no `defaultSql`. **/
	public static function migrationDateDefault(text:String, type:String, ofModel:Bool):String {
		return RailsDiagnosticCodes.tag(RailsDiagnosticCodes.MIGRATION_DATE_DEFAULT_INVALID)
			+ "@:railsMigration defaultValue \""
			+ text
			+ "\" is not a "
			+ type
			+ " value. Rails does not run it as SQL: it would create the column without this default and report nothing. "
			+ (ofModel ? migrationSqlDefault(type, modelSqlDefault("CurrentTimestamp"),
				modelSqlDefault("CurrentDate")) : migrationSqlDefault(type, "defaultSql: CurrentTimestamp", "defaultSql: CurrentDate"));
	}

	static function modelSqlDefault(expression:String):String {
		return "remove defaultValue from @:railsColumn and add ChangeDefault(table, column, NullDefault, SqlDefault("
			+ expression
			+ ")) to the operations of the migration";
	}

	/** What to write instead of SQL text as the default of a `type` column. `timestamp` and `date` are the two typed forms. **/
	public static function migrationSqlDefault(type:String, timestamp:String, date:String):String {
		return switch (type) {
			case "time": "Write a value such as \"10:20:30\". For a database expression, set the default in an ExecuteSql operation, with the SQL of your database and its rollback.";
			case "date": "Write a value such as \"2026-01-31\", or " + date + " for the date of the insert.";
			case _: "Write a value such as \"2026-01-31 10:20:30\", or " + timestamp + " for the time of the insert.";
		}
	}

	/** `path` is the Rails render path, `read` the field read of the view (`user.name`), `local` its local (`user`). **/
	public static function objectLiteralLocal(path:String, local:String, read:String):String {
		return RailsDiagnosticCodes.tag(RailsDiagnosticCodes.OBJECT_LITERAL_LOCAL_FIELD)
			+ "The local \""
			+ local
			+ "\" is an object literal, and the template \""
			+ path
			+ "\" reads "
			+ read
			+ " each time it renders. In Rails the literal is a Ruby Hash and the view calls the method "
			+ read
			+ ", which does not read a Hash key. Pass each field as its own local, or pass an object of a class that declares the fields.";
	}

	public static function templatePathMissing():String {
		return RailsDiagnosticCodes.tag(RailsDiagnosticCodes.TEMPLATE_PATH_MISSING)
			+ "@:railsTemplate expects a Rails template path string. Write the path relative to app/views, without the extension, "
			+ "for example @:railsTemplate(\"todos/index\").";
	}

	public static function routesBlockEmpty():String {
		return RailsDiagnosticCodes.tag(RailsDiagnosticCodes.ROUTES_BLOCK_EMPTY)
			+ "@:railsRoutes routes block must declare at least one route. Add a route declaration to the block, for example "
			+ "root(to(TodosController, index)); or resources(Todo, TodosController, {only: [index]});.";
	}

	/**
		`metadata` is the test metadata, `owner` the metadata that the referenced
		class must carry, and `example` a legal use.
	**/
	public static function testOwnerNotAnnotated(metadata:String, owner:String, example:String):String {
		return RailsDiagnosticCodes.tag(RailsDiagnosticCodes.TEST_OWNER_NOT_ANNOTATED)
			+ metadata
			+ " expects a class annotated with "
			+ owner
			+ ". Pass the Haxe class that carries "
			+ owner
			+ ", for example "
			+ example
			+ ".";
	}

	/** `mailer` is the Haxe class name of the mailer and `action` the Haxe name of the method. **/
	public static function mailerActionNamedNew(mailer:String, action:String):String {
		return RailsDiagnosticCodes.tag(RailsDiagnosticCodes.MAILER_ACTION_NAMED_NEW)
			+ "Mailer action "
			+ mailer
			+ "."
			+ action
			+ " cannot have the Ruby name `new`. Rails sends mail through a call on the mailer class, for example "
			+ mailer
			+ ".welcome(...).deliver_later, and ActionMailer turns that call into a call of the action. For `new` the call is "
			+ mailer
			+ ".new(...), which creates a mailer object and never reaches the action: it raises ArgumentError, or returns a mailer instead of a message. "
			+ "Rename the method and remove @:native(\"new\"). If the template must keep the name `new`, pass templateName: \"new\" to mail(...).";
	}

	/** `scope` is the scope name as written; `reserved` lists the names Active Record refuses. **/
	public static function modelScopeNameReserved(scope:String, reserved:Array<String>):String {
		return RailsDiagnosticCodes.tag(RailsDiagnosticCodes.MODEL_SCOPE_NAME_RESERVED)
			+ "@:railsScope cannot define a scope named `"
			+ scope
			+ "`: Active Record's `scope` raises ArgumentError when the model class loads, because Active Record reserves these class method names: "
			+ reserved.join(", ")
			+ ". Rename the method, or give the scope another name with @:railsScope(\"...\").";
	}

	/**
		`context` is the declaration that names the action (`to`,
		`resources only`, `before_action only`), `controller` the Haxe class
		name, and `method` the Haxe name of the private method.
	**/
	public static function controllerActionNotPublic(context:String, controller:String, method:String):String {
		return RailsDiagnosticCodes.tag(RailsDiagnosticCodes.CONTROLLER_ACTION_NOT_PUBLIC)
			+ context
			+ " names "
			+ controller
			+ "."
			+ method
			+ " as a controller action, but the method is private. "
			+ "Rails runs only public instance methods as actions, and RailsHx emits a private Haxe method as a private Ruby method, "
			+ "so a route to it finds no action (404), and an only/except option that names it never matches "
			+ "(Rails raises when raise_on_missing_callback_actions is on). "
			+ "Declare the method public if it is an action, or name the public action that calls it.";
	}

	/**
		`kind` is `Static variable`, `Instance variable`, or `Dynamic function`,
		and `member` the Haxe name `TestClass.field` (`RailsTestHelpers`).
	**/
	public static function testClassVariable(kind:String, member:String):String {
		return RailsDiagnosticCodes.tag(RailsDiagnosticCodes.TEST_CLASS_VARIABLE)
			+ kind
			+ " "
			+ member
			+ " has no storage in the generated Rails test. "
			+ "Rails makes a new test object for each test, so an initial value would never run. "
			+
			"Declare the variable without a value and set it in a setup block, use a `static inline final` constant, or use a function that returns the value.";
	}

	/** `name` is the Ruby name of the variable, without `@`. **/
	public static function testVariableReserved(kind:String, member:String, name:String):String {
		return RailsDiagnosticCodes.tag(RailsDiagnosticCodes.TEST_CLASS_VARIABLE)
			+ kind
			+ " "
			+ member
			+ " would be @"
			+ name
			+ ", which Rails uses for its own state in a test. Rename the variable.";
	}

	/** `helper` is the Haxe name `OtherTest.helper`, and `test` the Haxe name of the test class that uses it. **/
	public static function testHelperOfOtherClass(helper:String, test:String):String {
		return RailsDiagnosticCodes.tag(RailsDiagnosticCodes.TEST_HELPER_OF_OTHER_CLASS)
			+ helper
			+ " belongs to another @:railsTest class, so "
			+ test
			+ " cannot use it. RailsHx emits each helper as a private method of its own Rails test class, and a test class has no Ruby constant. "
			+ "Declare the helper in "
			+ test
			+ ", in a Haxe base class that both test classes extend, or move shared code that makes no assertion into an ordinary class.";
	}

	/** `model` is the Haxe class name of the `@:railsModel`. **/
	public static function modelConstructorBody(model:String):String {
		return RailsDiagnosticCodes.tag(RailsDiagnosticCodes.MODEL_CONSTRUCTOR_BODY)
			+ "The constructor of @:railsModel "
			+ model
			+ " has code of its own, which RailsHx cannot emit. "
			+ "Active Record creates model objects itself and builds a loaded row without `initialize`, so the code would not run for every record. "
			+ "Move it into an instance method marked @:railsCallback(\"after_initialize\"), which Rails runs for new and loaded records, "
			+ "or give the column a default with @:railsColumn({defaultValue: ...}). A constructor may only call super with its own arguments.";
	}

	/** `owner` is the Haxe class name of the artifact (`RailsArtifactConstructors`). **/
	public static function artifactConstructorBody(kind:RailsConstructedArtifact, owner:String):String {
		return RailsDiagnosticCodes.tag(RailsDiagnosticCodes.ARTIFACT_CONSTRUCTOR_BODY)
			+ "The constructor of "
			+ artifactLabel(kind)
			+ " "
			+ owner
			+ " has code of its own, which never runs. "
			+ artifactCreation(kind)
			+ ", and RailsHx emits no constructor for it. Move the code into "
			+ artifactHook(kind)
			+ ". A constructor may only call super with its own arguments.";
	}

	/** `member` is the Haxe name `Artifact.field` of an instance variable with an initial value. **/
	public static function artifactInitialValue(kind:RailsConstructedArtifact, member:String):String {
		return RailsDiagnosticCodes.tag(RailsDiagnosticCodes.ARTIFACT_CONSTRUCTOR_BODY)
			+ "Instance variable "
			+ member
			+ " of a "
			+ artifactLabel(kind)
			+ " has an initial value that is never set. "
			+ artifactCreation(kind)
			+ ", and RailsHx emits no constructor for it, which is where Haxe sets initial values. Assign the value in "
			+ artifactHook(kind)
			+ ", or use a `static inline final` constant.";
	}

	/**
		`member` is the Haxe name `Artifact.field` of a public instance variable
		of a controller, mailer, or channel whose Ruby writer `writer` is public
		(RHX2033, `RailsActionVisibility`).
	**/
	public static function artifactPublicWriter(kind:RailsConstructedArtifact, member:String, writer:String):String {
		var dispatch = switch (kind) {
			case Mailer: "ActionMailer runs each public method of a mailer as a mail action, so a call of `" + writer + "` on the mailer class runs it";
			case Channel: "ActionCable runs each public method of a channel as an action, so a client can perform `"
				+ writer
				+ "` and replace the value with its own data";
			case _: "Rails runs each public method of a controller as an action, so a route that names `" + writer + "` runs it";
		}
		return RailsDiagnosticCodes.tag(RailsDiagnosticCodes.ARTIFACT_VARIABLE_PUBLIC_WRITER)
			+ "Instance variable "
			+ member
			+ " of a "
			+ artifactLabel(kind)
			+ " is public and has the public writer `"
			+ writer
			+ "`. "
			+ dispatch
			+ ". Declare the variable without `public`, or with `(default, null)`, and its accessor is a private Ruby method.";
	}

	static function artifactLabel(kind:RailsConstructedArtifact):String {
		return switch (kind) {
			case Controller: "controller";
			case Mailer: "mailer";
			case Job: "job";
			case Channel: "channel";
			case CableConnection: "ActionCable connection";
		}
	}

	static function artifactCreation(kind:RailsConstructedArtifact):String {
		return switch (kind) {
			case Controller: "Rails creates a controller object for each request";
			case Mailer: "ActionMailer creates a mailer object for each message";
			case Job: "ActiveJob creates a job object when the job is enqueued and again when it runs";
			case Channel: "ActionCable creates a channel object for each subscription";
			case CableConnection: "ActionCable creates a connection object for each client";
		}
	}

	/** The Rails-native place for per-object setup of each artifact kind. **/
	static function artifactHook(kind:RailsConstructedArtifact):String {
		return switch (kind) {
			case Controller: "a `before_action` callback (a method that `static final lifecycle = { beforeAction(method); }` names)";
			case Mailer: "a `before_action` callback: a private method that `static final lifecycle = { beforeAction(method); }` names (`import rails.macros.MailerDsl.*`), which ActionMailer runs before each mail action";
			case Job: "`perform`, which ActiveJob runs for each job, and pass the values that the job needs as `perform` arguments";
			case Channel: "`subscribed()`, which ActionCable runs when a client subscribes";
			case CableConnection: "`connect()`, which ActionCable runs when a client connects";
		}
	}

	/**
		`first` and `second` are the Haxe names `Class.function` of two reached
		helpers with the Ruby name `method`, and `test` the test class (`RailsTestHelpers`).
	**/
	public static function testHelperNameConflict(first:String, second:String, method:String, test:String):String {
		return RailsDiagnosticCodes.tag(RailsDiagnosticCodes.TEST_HELPER_NAME_CONFLICT)
			+ first
			+ " and "
			+ second
			+ " would both be the private method `"
			+ method
			+ "` of the generated Rails test "
			+ test
			+ ". RailsHx emits each function that the tests reach, from the @:railsTest class and its Haxe base classes, "
			+ "as one private method of the Rails test class, which has one method for each name. Rename one of the functions.";
	}

	/** `helper` is the Haxe name `Base.function` that a `super` call reaches, and `test` the test class. **/
	public static function testHelperSuperCall(helper:String, test:String):String {
		return RailsDiagnosticCodes.tag(RailsDiagnosticCodes.TEST_HELPER_NAME_CONFLICT)
			+ "A test of "
			+ test
			+ " calls "
			+ helper
			+ " through super. The generated Rails test class does not extend the Haxe base classes: "
			+ "RailsHx emits the nearest function of each name as one private method, so super reaches no such method. "
			+ "Give the base function a name of its own and call it without super.";
	}
}
#end
