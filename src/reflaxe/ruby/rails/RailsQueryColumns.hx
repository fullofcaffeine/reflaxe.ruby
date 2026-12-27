package reflaxe.ruby.rails;

import reflaxe.ruby.ast.RubyAST.RubyCallArgument;
import reflaxe.ruby.ast.RubyAST.RubyExpr;
import reflaxe.ruby.naming.RubyNaming;

/** One value that a query selects: a column path (`title`, `customer.name`), or an Arel expression. **/
enum RailsQueryValue {
	ColumnValue(path:String);
	NodeValue(expr:RubyExpr);
}

/**
	The Ruby arguments of `pluck` and `group`.

	A column of the source model is a symbol, and the columns of a joined
	association are a hash: `pluck(:number, customer: [:name, :archived])`. Rails
	takes a hash only as the last argument here, so the values can be in another
	order than in the Haxe spec. `select` returns the place of each one.

	The hash names the association, not the table. Rails then uses one name for
	the joined table in the whole query, also when `where(customer: {...})` gives
	it an alias.
**/
class RailsQueryColumns {
	public static function select(values:Array<RailsQueryValue>):{args:Array<RubyCallArgument>, places:Array<Int>} {
		var args:Array<RubyCallArgument> = [];
		var joined:Array<{association:String, columns:Array<RubyExpr>, sources:Array<Int>}> = [];
		var places = [for (_ in values) -1];
		for (index => value in values) {
			switch (value) {
				case ColumnValue(path) if (path.indexOf(".") >= 0):
					var parts = path.split(".");
					var entry = Lambda.find(joined, known -> known.association == parts[0]);
					if (entry == null) {
						entry = {association: parts[0], columns: [], sources: []};
						joined.push(entry);
					}
					entry.columns.push(symbol(parts[1]));
					entry.sources.push(index);
				case ColumnValue(path):
					places[index] = args.length;
					args.push(RubyPositionalArgument(symbol(path)));
				case NodeValue(expr):
					places[index] = args.length;
					args.push(RubyPositionalArgument(expr));
			}
		}
		var place = args.length;
		for (entry in joined) {
			for (source in entry.sources) {
				places[source] = place++;
			}
			args.push(RubyKeywordArgument(RubyNaming.toMethodName(entry.association), entry.columns.length == 1 ? entry.columns[0] : RubyArray(entry.columns)));
		}
		return {args: args, places: places};
	}

	/** The arguments of `group` for column paths. **/
	public static function groupBy(paths:Array<String>):Array<RubyCallArgument> {
		return select([for (path in paths) ColumnValue(path)]).args;
	}

	static function symbol(name:String):RubyExpr {
		return RubySymbol(RubyNaming.toMethodName(name));
	}
}
