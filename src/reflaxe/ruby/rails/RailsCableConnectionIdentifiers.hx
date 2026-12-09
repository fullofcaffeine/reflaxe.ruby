package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Type.ClassType;
import haxe.macro.Type.TypedExpr;
import reflaxe.data.ClassVarData;
import reflaxe.ruby.ast.RubySymbolLiteral.rubySymbolLiteral;
import reflaxe.ruby.compiler.RubyMetadataLiterals.fullTypeName;
import reflaxe.ruby.compiler.RubyMetadataLiterals.unwrapTypedExpr;
import reflaxe.ruby.naming.RubyNaming;

/**
	Identifier facts that this module reads but does not own.

	The typed `ConnectionIdentifier` refs also appear in connection method
	bodies, where the root lowers them as expressions. The root therefore keeps
	both rules and passes them in, so this module needs no dependency back on
	`RubyCompiler`.
**/
typedef RailsCableConnectionIdentifierFacts = {
	/** True when a field type is the typed `ConnectionIdentifier` ref. **/
	final isIdentifierType:haxe.macro.Type->Bool;

	/** The Ruby accessor name that an `identifiedBy(...)` argument names. **/
	final identifierName:TypedExpr->String;
}

/**
	Lowers the identifier declarations of a `@:railsCableConnection` class.

	The source is `static final identifiers = { identifiedBy(...); }`. The
	`rails.macros.CableConnectionDsl` macros rewrite that block into
	`rails.action_cable.ConnectionDecl` marker calls, and this module reads the
	markers back into ActionCable `identified_by :name` lines. The root emits
	the connection class and its methods and calls this module only for those
	lines and for the fields it must skip.
**/
class RailsCableConnectionIdentifiers {
	final facts:RailsCableConnectionIdentifierFacts;

	public function new(facts:RailsCableConnectionIdentifierFacts) {
		this.facts = facts;
	}

	/**
		The `identified_by` lines of `static final identifiers = { identifiedBy(...); }`.

		A connection class without the field, or with a field that is not static
		or has no initializer, is a compile error and returns no lines.
	**/
	public function lines(classType:ClassType, varFields:Array<ClassVarData>):Array<String> {
		var identifiers = railsCableConnectionIdentifiersField(varFields);
		if (identifiers == null) {
			Context.error('@:railsCableConnection class ${classType.name} must declare `static final identifiers = { identifiedBy(...); }`. Use `[]` when no identifiers are needed.',
				classType.pos);
			return [];
		}
		if (!identifiers.isStatic) {
			Context.error("Rails ActionCable connection identifiers must be static: `static final identifiers = { identifiedBy(...); }`.",
				identifiers.field.pos);
			return [];
		}
		var expr = identifiers.field.expr();
		if (expr == null) {
			Context.error("Rails ActionCable connection identifiers must have a block initializer: `static final identifiers = { identifiedBy(...); }`.",
				identifiers.field.pos);
			return [];
		}
		var lines:Array<String> = [];
		for (entry in railsCableConnectionIdentifierEntries(expr)) {
			var name = railsCableConnectionIdentifierDecl(entry);
			if (name.length > 0) {
				lines.push("identified_by " + rubySymbolLiteral(RubyNaming.toMethodName(name)));
			}
		}
		return lines;
	}

	static function railsCableConnectionIdentifiersField(varFields:Array<ClassVarData>):Null<ClassVarData> {
		var found:Null<ClassVarData> = null;
		for (field in varFields) {
			if (field.field.name == "identifiers") {
				found = field;
			}
		}
		return found;
	}

	/**
		True for the `identifiers` declaration field and for a field that holds a
		typed identifier ref. The root must not emit either one as a Ruby member.
	**/
	public function isInternalField(field:ClassVarData):Bool {
		return field.field.name == "identifiers" || facts.isIdentifierType(field.field.type);
	}

	static function railsCableConnectionIdentifierEntries(expr:TypedExpr):Array<TypedExpr> {
		var unwrapped = unwrapTypedExpr(expr);
		return switch (unwrapped.expr) {
			case TBlock(entries):
				entries;
			case TArrayDecl(values) if (values.length == 0):
				[];
			case TCall(_, _):
				[unwrapped];
			case _:
				Context.error("Rails ActionCable connection identifiers must be a Haxe block: `static final identifiers = { identifiedBy(...); }`.",
					unwrapped.pos);
				[];
		}
	}

	function railsCableConnectionIdentifierDecl(expr:TypedExpr):String {
		return switch (unwrapTypedExpr(expr).expr) {
			case TCall(callee, params) if (isRailsCableConnectionDeclMarker(callee, "identifiedBy") && params.length == 1):
				facts.identifierName(params[0]);
			case _:
				Context.error("Rails ActionCable connection identifier entries must be produced by rails.macros.CableConnectionDsl.identifiedBy(...).",
					expr.pos);
				"";
		}
	}

	static function isRailsCableConnectionDeclMarker(expr:TypedExpr, name:String):Bool {
		return switch (unwrapTypedExpr(expr).expr) {
			case TField(_, FStatic(classRef, fieldRef)): fullTypeName(classRef.get().pack,
					classRef.get().name) == "rails.action_cable.ConnectionDecl" && fieldRef.get().name == name;
			case _:
				false;
		}
	}
}
#end
