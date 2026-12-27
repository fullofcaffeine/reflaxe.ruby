import models.Entry;
import rails.active_record.Aggregate;
import rails.active_record.Group;
import rails.active_record.Projection;

/** The macros of Projection and Group have a message of their own for an argument that they do
	not accept. It must not replace the error that an argument of the user has. **/
class Main {
	static function main():Void {
		var reply:Class<models.Reply> = null;
		Projection.pluck(Entry.where({inPluck: "x"}), {title: Entry.f.title});
		Projection.pluck(Entry, {title: Entry.f.pluckField});
		Projection.group(Entry, Entry.f.groupField, {count: Aggregate.count(Entry.f.id)});
		Projection.group(Entry, Entry.f.title, {count: Aggregate.count(Entry.f.aggregateField)});
		Group.count(Entry, Entry.f.countField);
		Group.countHaving(Entry, Entry.f.title, Aggregate.count(Entry.f.havingField).gt(1));
		Projection.pluck(Entry, {title: "title"});
	}
}
