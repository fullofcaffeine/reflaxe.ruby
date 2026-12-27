import models.Note;
import models.Todo;
import rails.active_record.Group;
import rails.active_record.Projection;

/** What ordinary Haxe code sees of a model: a column and an association. **/
typedef OwnedTitle = {
	var title:String;
	var user:{name:String};
}

/** A model method, under its Ruby name because only Ruby passes this structure. **/
typedef Weighted = {
	var priority_weight:Int;
}

typedef AnyTitle = {
	var title:Dynamic;
}

typedef AnyAction = {
	var destroy:Dynamic;
}

/** Columns, an enum column, and a model method under their Haxe names. **/
typedef Owned = {
	var userId:Int;
	var externalId:String;
}

typedef AnyOwner = {
	var userId:Dynamic;
}

typedef NamedMembers = {
	var clearChangesInformation:Void->Void;
	function priorityWeight():Int;
}

/**
	Reads the fields of a model that arrives as a structure (haxe_ruby-jlqg.95).

	ActiveRecord has a method for each column and association, so a lookup by
	name alone gives a `Method`. `runtime.rb` calls these with real records.
**/
class StructureReads {
	public static function title(record:{title:String}):String {
		return record.title;
	}

	public static function titles(records:Array<{title:String}>):Array<String> {
		return records.map(record -> record.title);
	}

	public static function ownerName(record:OwnedTitle):String {
		return record.user.name;
	}

	public static function rename(record:{title:String}):String {
		record.title += "!";
		return record.title;
	}

	public static function weight(record:Weighted):Int {
		return record.priority_weight;
	}

	public static function anyTitle(record:AnyTitle):Dynamic {
		return record.title;
	}

	/** A camel-case field is the snake-case column of the record (haxe_ruby-jlqg.96). **/
	public static function owner(record:Owned):Array<Dynamic> {
		return [record.userId, record.externalId];
	}

	public static function moveOwner(record:Owned, userId:Int):Void {
		record.userId = userId;
		record.externalId += "-moved";
	}

	/** Two steps up and one down through three kinds of write. **/
	public static function stepOwner(record:Owned):Int {
		var before = record.userId++;
		record.userId += 1;
		(record : Dynamic).userId = record.userId - 1;
		return before;
	}

	/** Compound writes on an untyped model read the column, not its method. **/
	public static function stepUntyped(record:Dynamic):Void {
		record.userId += 1;
		record.userId--;
		record.externalId += "-untyped";
		record.externalId ??= "not used";
	}

	/** Writes and reads through an association of an untyped model (haxe_ruby-jlqg.101). **/
	public static function renameOwner(record:Dynamic):Array<Dynamic> {
		record.user.name = "renamed";
		record.user.name += "!";
		return [record.user.name(), record.user.name.length];
	}

	/** An untyped model is computed with and compared by the values of its columns (haxe_ruby-jlqg.103). **/
	public static function untypedValues(record:Dynamic):String {
		var title:String = record.title;
		var owner = switch (record.userId : Int) {
			case 1: "first owner";
			case _: "other owner";
		}
		var ownerName = 'owned by ${record.user.name}';
		var checks = [
			record.title == title,
			record.userId > 0,
			record.notes == null,
			record.externalId != null
		];
		return [title, owner, ownerName, Std.string(record.userId + 1), checks.join(",")].join("|");
	}

	/** The comparison finds the action and does not run it. **/
	public static function comparesAction(record:Dynamic):Bool {
		return record.destroy == true || !(record.destroy != null) || record.save == "saved";
	}

	/** Neither method is data, so each write is an error and `destroy` does not run. **/
	public static function writeThroughAction(record:Dynamic):Void {
		record.destroy.title = "lost";
	}

	public static function writeThroughComputed(record:Dynamic):Void {
		record.priorityWeight.title = "lost";
	}

	public static function anyOwner(record:AnyOwner):Dynamic {
		return record.userId;
	}

	public static function callWeight(record:NamedMembers):Int {
		return record.priorityWeight();
	}

	/** Actions under their Haxe names: found, and not run. **/
	public static function namedActions(record:NamedMembers):Array<Dynamic> {
		return [
			record.clearChangesInformation,
			(record : Dynamic)
			.clearChangesInformation,
			Reflect.field(record, "clearChangesInformation"),
			Reflect.getProperty(record, "clearChangesInformation")
		];
	}

	/** Each of these finds an action by name, and none of them runs it. **/
	public static function actions(record:AnyAction):Array<Dynamic> {
		return [
			record.destroy,
			(record : Dynamic)
			.destroy,
			Reflect.field(record, "destroy"),
			Reflect.field(record, "save"),
			Reflect.getProperty(record, "destroy")
		];
	}
}

/** Calls the scopes of `Note` with missing, null, and given arguments (haxe_ruby-jlqg.36). **/
class ScopeReads {
	public static function sizes():Array<Int> {
		return [
			Note.recent().toArray().length,
			Note.recent(null).toArray().length,
			Note.recent(1).toArray().length,
			Note.titled().toArray().length,
			Note.titled("a").toArray().length,
			Note.marked("a").toArray().length,
			Note.marked("a", null, 5).toArray().length,
			Note.marked("a", "").toArray().length,
			Note.starred(5).toArray().length
		];
	}
}

/**
	Executes the structural ActiveRecord result adapters against populated data.

	The local source closure makes relation evaluation observable. Each projection
	or grouped-count operation must invoke it exactly once while preserving scalar
	and multi-column pluck rows plus string-keyed and integer-keyed counts.
**/
class ActiveRecordResultRuntimeMain {
	static function main() {
		// A typed model is accepted where only its title is named.
		var first = Todo.where({status: "open"}).toArray()[0];
		Sys.println(StructureReads.title(first) == "alpha");
		// The structure and the typed model agree on a camel-case column.
		StructureReads.moveOwner(first, 2);
		Sys.println(first.userId == 2 && StructureReads.anyOwner(first) == 2 && first.externalId == "alpha-1-moved");

		var sourceEvaluations = 0;
		var openTodos = function() {
			sourceEvaluations++;
			return Todo.where({status: "open"});
		};

		var scalarRows:Array<{id:Int}> = Projection.pluck(openTodos(), {id: Todo.f.id});
		var namedRows:Array<{id:Int, title:String}> = Projection.pluck(openTodos(), {id: Todo.f.id, title: Todo.f.title});
		var statusCounts:haxe.ds.StringMap<Int> = Group.count(openTodos(), Todo.f.status);
		var userCounts:haxe.ds.IntMap<Int> = Group.count(openTodos(), Todo.f.userId);
		var statusCopy = statusCounts.copy();
		statusCopy.set("done", 1);
		var copiedKeys = [for (key in statusCopy.keys()) key];
		var copiedValues = 0;
		for (value in statusCopy.iterator())
			copiedValues += value;
		var copiedEntries = 0;
		for (entry in statusCopy.keyValueIterator())
			copiedEntries += entry.value;
		var removedDone = statusCopy.remove("done");
		var copiedString = statusCopy.toString();
		statusCopy.clear();

		Sys.println(scalarRows.length == 2 && scalarRows[0].id == 1 && scalarRows[1].id == 2);
		Sys.println(namedRows.length == 2 && namedRows[0].id == 1 && namedRows[0].title == "alpha" && namedRows[1].id == 2 && namedRows[1].title == "beta");
		Sys.println(statusCounts.get("open") == 2);
		Sys.println(userCounts.get(1) == 1 && userCounts.get(2) == 1);
		Sys.println(statusCounts.exists("open") && copiedKeys.indexOf("open") != -1 && copiedKeys.indexOf("done") != -1 && copiedValues == 3
			&& copiedEntries == 3 && removedDone && copiedString.indexOf("open") != -1 && !statusCopy.exists("open"));
		Sys.println(sourceEvaluations == 4);
		// A static variable of a model: the initializer ran when Rails loaded
		// the class, and an assignment from Haxe is visible to the next read.
		var initialPageSize = Todo.pageSize;
		Todo.pageSize = 10;
		Sys.println(initialPageSize == 25
			&& Todo.archiveAfterDays == 30
			&& Todo.pageSize == 10
			&& Todo.all().limit(Todo.pageSize).toArray().length == 3);
	}
}
