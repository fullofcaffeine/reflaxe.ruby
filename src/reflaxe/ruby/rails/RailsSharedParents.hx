package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Type.ClassType;

/**
	Jobs, channels, and mailers that extend another one.

	An app often has a parent class with what its jobs share:

	```haxe
	class ApplicationJob extends rails.active_job.Base {
		function report(message:String):Void {}
	}

	@:railsJob
	class ExportJob extends ApplicationJob {}
	```

	The parent has no metadata, because Rails does not run it. Ruby still needs it
	as a Rails class, so `mark` gives it the metadata of its kind. The marker
	`@:railsSharedParent` says that the author did not write it: such a class
	needs no `perform`.
**/
class RailsSharedParents {
	public static inline final MARKER = ":railsSharedParent";

	static final KINDS = [
		"rails.active_job.Base" => ":railsJob",
		"rails.action_cable.Channel" => ":railsChannel",
		"rails.action_mailer.Base" => ":railsMailer"
	];

	/** Runs while Haxe builds the type. **/
	public static function mark(classType:ClassType):Void {
		if (classType.superClass == null || classType.isExtern || classType.pack[0] == "rails" || classType.meta.has(":rubyNoEmit")) {
			return;
		}
		var base = classType.superClass;
		while (base != null) {
			var kind = KINDS.get(base.t.toString());
			if (kind != null) {
				if (!classType.meta.has(kind)) {
					classType.meta.add(kind, [], classType.pos);
					classType.meta.add(MARKER, [], classType.pos);
				}
				return;
			}
			base = base.t.get().superClass;
		}
	}

	/** The Ruby superclass: the Haxe parent, or `railsBase` for a class that extends the Rails class directly. **/
	public static function superclass(classType:ClassType, railsBase:String, constantOf:ClassType->String):String {
		var parent = classType.superClass == null ? null : reflaxe.ruby.compiler.RubyTypeSnapshots.classOf(classType.superClass.t);
		return parent == null || parent.isExtern || parent.pack[0] == "rails" ? railsBase : constantOf(parent);
	}
}
#end
