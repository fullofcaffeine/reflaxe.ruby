package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Type;
import haxe.macro.TypeTools;
#end
import reflaxe.ruby.naming.RubyNaming;

/**
	Derives the Rails namespace of a Rails-native artifact from its Haxe package.

	Rails apps namespace classes by directory: `app/controllers/admin/posts_controller.rb`
	must define `Admin::PostsController`, and Zeitwerk fails the boot when the
	file and the constant disagree. RailsHx mirrors that from the Haxe package:
	the packages below the artifact root (`controllers`, `models`, `mailers`,
	`jobs`, `channels`) become the Rails namespace, so
	`controllers.admin.PostsController` is `Admin::PostsController`.

	The root is the first package part with the conventional name. Parts before
	it only organize Haxe source (`test_haxe.controllers.Foo` is still `Foo`),
	and a package without the root part has no Rails namespace. Two classes that
	then map to one file stop the build through `RubyOutputLayout.claim`.

	Every consumer must use this module: the output path, the Ruby constant,
	and the `controller#action` route target all describe one class, and the
	app only boots when they agree. The routes macro reads it at macro time, so
	it must stay free of compiler state.
**/
class RailsArtifactNamespace {
	/** Package parts below the first `root` part; empty when `root` is absent. **/
	public static function segments(pack:Array<String>, root:String):Array<String> {
		var index = pack == null ? -1 : pack.indexOf(root);
		return index < 0 ? [] : pack.slice(index + 1);
	}

	/** Advice for two classes that claim one Rails file or constant. **/
	public static function collisionWayOut(root:String):String {
		return "Rename one of them, or move one to a sub-package of `" + root + "`: the packages below `" + root + "` become the Rails namespace (`" + root
			+ ".admin.Report` is `Admin::Report`).";
	}

	/** `Admin::PostsController` for `controllers.admin.PostsController`. **/
	public static function constantPath(pack:Array<String>, root:String, typeName:String):String {
		var parts = RubyNaming.modulePath(segments(pack, root));
		parts.push(RubyNaming.toConstantName(typeName));
		return parts.join("::");
	}

	/** `app/controllers/admin/posts_controller.rb` for the same class. **/
	public static function outputPath(pack:Array<String>, root:String, typeName:String):String {
		return "app/" + root + "/" + relativePath(pack, root, typeName) + ".rb";
	}

	/**
		The Zeitwerk-relative name without extension (`admin/posts_controller`).
		A Rails route names a controller with this value minus `_controller`.
	**/
	public static function relativePath(pack:Array<String>, root:String, typeName:String):String {
		var parts = [for (part in segments(pack, root)) RubyNaming.fileName(part)];
		parts.push(RubyNaming.fileName(typeName));
		return parts.join("/");
	}

	/**
		`constant` without the underscore that `RubyNaming` adds to a name that
		Ruby has already: `Process::Step` for `Process_::Step`.
	**/
	public static function plainName(constant:String):String {
		return [
			for (part in constant.split("::"))
				StringTools.endsWith(part, "_") ? part.substr(0, part.length - 1) : part
		].join("::");
	}

	/**
		The Ruby lines that name a model for Rails, when its constant has such an
		underscore; otherwise none.

		Rails derives `param_key`, `route_key`, the partial path, and the foreign
		key of `has_many` from `model_name`. For the class `Process_` it would use
		`process_` and `process__id`, and the typed Haxe references say `process`
		and `process_id`.
	**/
	public static function modelNameLines(constant:String):Array<String> {
		var name = plainName(constant);
		return name == constant ? [] : ["# Ruby has a constant with this name, so the class is `"
			+ constant
			+ "`. Rails derives its keys from the plain name.",
			"def self.model_name",
			"  equal?("
			+ constant
			+ ") ? (@_model_name ||= ActiveModel::Name.new(self, nil, \""
			+ name
			+ "\")) : super",
			"end"
		];
	}

	/**
		The params key of a model: `billing_invoice` for `models.billing.Invoice`.

		This is ActiveModel::Name#param_key, which Rails derives from the class
		name as `underscore("Billing::Invoice").tr("/", "_")`
		(activemodel/lib/active_model/naming.rb). `form_with model:` names its
		fields `billing_invoice[...]` and a Rails scaffold reads
		`params.require(:billing_invoice)`, so `Model.railsParamKey` takes this
		value, and `form_with`, `ParamsMacro.requirePermit` and
		`RequestParams.model` use that field. The underscored constant is the
		Zeitwerk path, so the key is `relativePath` with `_` for `/`.

		Rails drops the namespace only when a parent module answers
		`use_relative_model_naming?` (an engine's `isolate_namespace`). A package
		cannot say that, so such a model declares its own `railsParamKey`.
	**/
	public static function paramKey(pack:Array<String>, typeName:String):String {
		return relativePath(pack, "models", typeName).split("/").join("_");
	}

	/**
		The namespace part of a model's ActiveModel keys: `billing` for
		`models.billing.Invoice`, whose `param_key` is `billing_invoice` and whose
		`route_key` is `billing_invoices`. Empty for a model without a namespace.

		The routes compiler uses it to write a model resource relative to an
		enclosing `namespace`, which adds the same prefix to every route name.
	**/
	public static function modelKeyPrefix(pack:Array<String>):String {
		return [for (part in segments(pack, "models")) RubyNaming.fileName(part)].join("_");
	}

	#if (macro || reflaxe_runtime)
	/**
		The `app/<root>` directory that owns a Rails-native class, or null. The
		compiler and the build macro read the superclasses in different ways, so
		each one gives its own `isMailer`.
	**/
	public static function rootOf(classType:ClassType, isMailer:ClassType->Bool):Null<String> {
		var meta = classType.meta;
		return meta.has(":railsModel") ? "models" : meta.has(":railsController")
			|| meta.has(":railsApplicationController") ? "controllers" : isMailer(classType) ? "mailers" : meta.has(":railsJob") ? "jobs" : meta.has(":railsChannel") ? "channels" : null;
	}

	/**
		The `class_name:` an ActiveRecord association needs, or null.

		Rails infers the target class from the association name (`has_many :invoices`
		is `Invoice`), which misses a namespaced model such as `Billing::Invoice`.
		The typed field (`HasMany<models.billing.Invoice>`) names the real target,
		so the compiler states it. `options` are the Ruby options already written:
		an explicit `class_name:` wins, and a `through:` association takes its
		class from the source association.
	**/
	public static function associationClassName(associationType:Type, options:Array<String>):Null<String> {
		for (option in options) {
			if (StringTools.startsWith(option, "class_name: ") || StringTools.startsWith(option, "through: ")) {
				return null;
			}
		}
		var target = RailsAssociationValidator.targetModel(associationType);
		if (target == null || !target.meta.has(":railsModel")) {
			return null;
		}
		var constant = constantPath(target.pack, "models", target.name);
		return segments(target.pack, "models").length > 0 || plainName(constant) != constant ? constant : null;
	}
	#end
}
