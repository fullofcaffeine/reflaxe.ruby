package rails.action_controller;

import rails.active_record.Relation;

/** The controller chooses the page size. Only the page number comes from the query string. **/
typedef PageOptions = {
	var page:Null<String>;
	var perPage:Int;
}

/**
	The Ruby class behind `jsonPage`. Its top-level name lets Zeitwerk load it
	without opening the Rails namespace. The macro supplies the projection and
	the associations it needs, just as for `asJson`.
**/
@:native("RailsHxJsonPagination")
@:noCompletion
class JsonPagination {
	/** Read one extra record to detect a next page without counting the whole relation. **/
	public static function read<Model, Criteria, Row>(source:Relation<Model, Criteria>, options:PageOptions, project:Model->Row):JsonPage<Row> {
		var size = options.perPage;
		if (size < 1 || size >= 0x7fffffff) {
			throw new haxe.Exception("jsonPage needs a positive perPage with room for one extra row.");
		}
		var page = pageNumber(options.page);
		if (page - 1 > 0x7fffffff / size) {
			throw new BadRequest("The page offset is too large.");
		}
		var rows = source.limit(size + 1).offset((page - 1) * size).toArray();
		var more = rows.length > size;
		if (more) {
			rows.pop();
		}
		return {
			items: [for (row in rows) project(row)],
			page: page,
			perPage: size,
			hasNext: more
		};
	}

	/**
		Rails can hand a scalar lookup an array or a nested parameter. Check the
		actual value before parsing and reject prefixes that parseInt would accept.
	**/
	static function pageNumber(text:Null<String>):Int {
		if (text == null) {
			return 1;
		}
		if (Std.isOfType(text, String) && text.length <= 10) {
			var number = Std.parseInt(text);
			if (number != null && number > 0 && number <= 0x7fffffff && Std.string(number) == text) {
				return number;
			}
		}
		throw new BadRequest("Expected a positive page number.");
	}
}
