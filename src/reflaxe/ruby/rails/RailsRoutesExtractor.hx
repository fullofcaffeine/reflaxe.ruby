package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Expr.Position;
import reflaxe.ruby.naming.RubyNameSuggestions;

private typedef ConcernUse = {
	final decl:RailsRouteDecl;
	var used:Bool;
}

/**
	Route IR validation that sits between typed Haxe marker extraction and Rails
	emission. `RailsRoutesCompiler` owns the typed-expression walk; cross-route
	checks belong here so route semantics can grow outside the compiler core.
**/
class RailsRoutesExtractor {
	public static function validateTopLevel(decls:Array<RailsRouteDecl>):Void {
		for (decl in decls) {
			if (decl.kind == "collection" || decl.kind == "member") {
				Context.error('@:railsRoutes ${decl.kind} blocks must be nested inside resources/resource declarations.', decl.pos);
			}
			for (child in (decl.kind == "concerns" ? decl.children : [])) {
				if (child.kind == "collection" || child.kind == "member") {
					Context.error('@:railsRoutes concern "${decl.name}" has a ${child.kind} block, so use it inside resources/resource declarations.',
						decl.pos);
				}
			}
		}
		validateExtensionLocations(decls, true);
		validateExtensionGroups(decls);
	}

	/**
		Gives each `concerns` the routes of its concern, so that the manifest and the
		checks see the routes that Rails makes. The emitter prints only the name.

		A concern also gets the Rails module of its uses in `moduleName`. Rails reads
		the controllers of a concern relative to the block that uses it, so one
		concern cannot name the same controller inside and outside a namespace:
		Rails would look for `Admin::CommentsController` there and say nothing.
	**/
	public static function resolveConcerns(decls:Array<RailsRouteDecl>):Void {
		resolveConcernsIn(decls, "", new Map(), true);
	}

	static function resolveConcernsIn(decls:Array<RailsRouteDecl>, module:String, known:Map<String, ConcernUse>, topLevel:Bool):Void {
		for (decl in decls) {
			switch (decl.kind) {
				case "concern":
					if (!topLevel) {
						Context.error('@:railsRoutes concern "${decl.name}" must be declared at the top level.', decl.pos);
					}
					if (known.exists(decl.name)) {
						Context.error('@:railsRoutes duplicate concern "${decl.name}".', decl.pos);
					}
					known.set(decl.name, {decl: decl, used: false});
				case "concerns":
					var concern = known.get(decl.name);
					if (concern == null) {
						Context.error('@:railsRoutes has no concern "${decl.name}" before this line.'
							+ RubyNameSuggestions.hint(decl.name, [for (name in known.keys()) name]),
							decl.pos);
					}
					if (concern.used && concern.decl.moduleName != module && namesController(concern.decl.children)) {
						Context.error('@:railsRoutes concern "${decl.name}" is used ${placeOf(module)} and ${placeOf(concern.decl.moduleName)}. Rails reads its controllers relative to that place, so declare one concern for each.',
							decl.pos);
					}
					concern.used = true;
					concern.decl.moduleName = module;
					// The uses inside the concern need the module too.
					resolveConcernsIn(concern.decl.children, module, known, false);
					decl.children = concern.decl.children;
				case _:
					resolveConcernsIn(decl.children, RailsRoutesEmitter.childModule(decl, module), known, false);
			}
		}
	}

	static function placeOf(module:String):String {
		return module == "" ? "at the top level" : 'in the module "$module"';
	}

	static function namesController(decls:Array<RailsRouteDecl>):Bool {
		for (decl in decls) {
			if (decl.controller != "" || (decl.target != null && decl.target.external != true) || namesController(decl.children)) {
				return true;
			}
		}
		return false;
	}

	public static function validateAliases(decls:Array<RailsRouteDecl>):Void {
		var seen = new Map<String, Position>();
		validateAliasesIn(decls, seen);
	}

	static function validateAliasesIn(decls:Array<RailsRouteDecl>, seen:Map<String, Position>):Void {
		for (decl in decls) {
			if (decl.name != "" && ["verb", "match", "mount", "redirect"].indexOf(decl.kind) != -1) {
				if (seen.exists(decl.name)) {
					Context.error('@:railsRoutes duplicate explicit route alias "${decl.name}". Each asName must be unique within a Haxe-owned routes file.',
						decl.pos);
				}
				seen.set(decl.name, decl.pos);
			}
			// The names of a concern count once: Rails puts the name of the resource before each.
			if (decl.kind != "concerns" && decl.children.length > 0) {
				validateAliasesIn(decl.children, seen);
			}
		}
	}

	static function validateExtensionLocations(decls:Array<RailsRouteDecl>, topLevel:Bool):Void {
		for (decl in decls) {
			if (decl.extension != null && decl.extension.topLevelOnly && !topLevel) {
				Context.error('@:railsRoutes ${decl.extension.label} must be declared at the top level.', decl.pos);
			}
			if (decl.children.length > 0) {
				validateExtensionLocations(decl.children, false);
			}
		}
	}

	static function validateExtensionGroups(decls:Array<RailsRouteDecl>):Void {
		var splitByGroup = new Map<String, Bool>();
		var signatures = new Map<String, Position>();
		validateExtensionGroupsIn(decls, splitByGroup, signatures);
	}

	static function validateExtensionGroupsIn(decls:Array<RailsRouteDecl>, splitByGroup:Map<String, Bool>, signatures:Map<String, Position>):Void {
		for (decl in decls) {
			if (decl.extension != null && decl.extension.group != "") {
				var extension = decl.extension;
				if (splitByGroup.exists(extension.group) && (!splitByGroup.get(extension.group) || !extension.split)) {
					Context.error('@:railsRoutes duplicate ${extension.label} group "${extension.group}" requires every declaration to opt into splitting.',
						decl.pos);
				}
				var signature = extension.group + "|" + extension.signature;
				if (signatures.exists(signature)) {
					Context.error('@:railsRoutes duplicate ${extension.label} group "${extension.group}" repeats the same declaration.', decl.pos);
				}
				splitByGroup.set(extension.group, extension.split);
				signatures.set(signature, decl.pos);
			}
			if (decl.children.length > 0) {
				validateExtensionGroupsIn(decl.children, splitByGroup, signatures);
			}
		}
	}
}
#end
