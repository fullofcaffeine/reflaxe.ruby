package reflaxe.ruby.compiler;

#if (macro || reflaxe_runtime)
import haxe.macro.Type;
import haxe.macro.TypedExprTools;
import reflaxe.ruby.naming.RubyMemberNames;
import reflaxe.ruby.naming.RubyNativePath;
import reflaxe.ruby.rails.RailsStdSupport;

/**
	Indexes names that survive Haxe inlining before deciding whether to emit a
	support type. Both Rails support classes and filesystem callbacks need this
	answer independently of the order in which Reflaxe compiles the classes.
**/
class RubyRuntimeReferences {
	static var moduleTypes:Array<ModuleType> = [];
	static var named:Null<Map<String, Bool>> = null;

	public static function reset(types:Array<ModuleType>):Void {
		moduleTypes = types;
		named = null;
	}

	/**
		True when a declaration or a typed expression outside `type` needs
		its Ruby constant after inlining. Only the filesystem facades need
		per-field reachability, so the index records their static fields too.
	**/
	public static function isNamedByCode(type:ClassType, ?field:String):Bool {
		if (named == null) {
			named = collectNamed();
		}
		return named.exists(typeKey(type) + (field == null ? "" : "#" + field));
	}

	static function collectNamed():Map<String, Bool> {
		var found:Map<String, Bool> = [];
		for (moduleType in moduleTypes) {
			switch (moduleType) {
				case TClassDecl(ref):
					var owner = RubyTypeSnapshots.classOf(ref);
					// Extern classes have no code. Compiler source (`reflaxe.*`)
					// is typed in a `reflaxe_runtime` build but never emitted.
					if (!RubyNativePath.namesDefinition(owner) || RailsStdSupport.isCompilerInternalType(owner.pack)) {
						continue;
					}
					var ownerKey = typeKey(owner);
					// Cast targets, typed catches and the hierarchy are not TTypeExpr
					// children, but Ruby needs the same constants for them.
					function remember(target:ClassType):Void {
						var key = typeKey(target);
						if (key != ownerKey)
							found.set(key, true);
					}
					if (owner.superClass != null)
						remember(RubyTypeSnapshots.classOf(owner.superClass.t));
					for (implemented in owner.interfaces)
						remember(RubyTypeSnapshots.classOf(implemented.t));
					// Even an empty module must exist when Ruby evaluates include.
					RubyMemberNames.eachMixin(owner, remember);
					function visit(expr:TypedExpr):Void {
						switch (expr.expr) {
							case TTypeExpr(TClassDecl(target)) | TCast(_, TClassDecl(target)):
								remember(RubyTypeSnapshots.classOf(target));
							case TField(_, FStatic(target, field)):
								var type = RubyTypeSnapshots.classOf(target);
								if (RubyErasedTypes.isSysFacade(type))
									found.set(typeKey(type) + "#" + field.get().name, true);
							case TTry(_, catches):
								for (arm in catches) {
									switch (haxe.macro.TypeTools.follow(arm.v.t)) {
										case TInst(target, _): remember(RubyTypeSnapshots.classOf(target));
										case _:
									}
								}
							case _:
						}
						TypedExprTools.iter(expr, visit);
					}
					RubyFieldBodies.each(owner, visit);
					if (owner.init != null) {
						visit(owner.init);
					}
				case _:
			}
		}
		return found;
	}

	static function typeKey(type:BaseType):String {
		return type.pack.concat([type.name]).join(".");
	}
}
#end
