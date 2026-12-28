package rails.turbo;

#if macro
import haxe.macro.Context;
import haxe.macro.Type;
#end
import haxe.macro.Expr;
import reflaxe.macros.UserCode;

/**
	Typed stream name token for Rails Turbo broadcast helpers.

	`TPayload` carries the locals/payload shape associated with this stream. The
	value erases to Rails' ordinary stream name string, but no implicit
	`from String` conversion is provided so broadcast names stay centralized in
	typed constants or explicit `StreamName.named(...)` calls.
**/
abstract StreamName<TPayload>(String) to String {
	public inline function new(value:String) {
		this = value;
	}

	public static function named<TPayload>(name:String):StreamName<TPayload> {
		return new StreamName<TPayload>(name);
	}

	/**
		The stream of one saved record, the same one that `turbo_stream_from @board`
		and `broadcasts_refreshes_to :board` use in Ruby.

		A macro, so that a view has `board.to_gid_param` at the place of the call and
		no temporary variable. The type of the record becomes the type of the stream.
	**/
	public static macro function record(record:Expr):Expr {
		return ofRecord(record, gid -> gid);
	}

	/** A second stream of a record, such as `turbo_stream_from @board, :comments` in Ruby. **/
	public static macro function recordPart(record:Expr, part:ExprOf<String>):Expr {
		return ofRecord(record, gid -> macro @:pos(part.pos) [$gid, ($part : String)].join(":"));
	}

	#if macro
	static function ofRecord(record:Expr, name:Expr->Expr):Expr {
		return UserCode.expand(() -> {
			var model = Context.toComplexType(withoutNull(UserCode.typeof(record)));
			var gid = macro @:pos(record.pos) ($record : rails.active_record.Base<$model>).toGidParam();
			return macro @:pos(record.pos) (rails.turbo.StreamName.named(${name(gid)}) : rails.turbo.StreamName<$model>);
		});
	}

	static function withoutNull(type:Type):Type {
		return switch (Context.follow(type)) {
			case TAbstract(_.get() => {pack: [], name: "Null"}, [inner]): withoutNull(inner);
			case plain: plain;
		}
	}
	#end
}
