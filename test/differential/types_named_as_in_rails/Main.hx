// RailsHx and RubyHx have the types `Sql`, `Symbol`, `Attachments` and others. A type
// of the program with the same name is another type: its functions run as written.
import shop.Types;

class Main {
	static function main() {
		Sys.println(Sql.unsafe("a") + Sql.raw("b") + new Sql("c").text());
		var s:Symbol = "x";
		var t:String = s;
		Sys.println(Symbol.of("a") + Symbol.make("b") + t + s.toString());
		var a = new Attachments();
		a.add("n", "v");
		a.inlineFile("z");
		Sys.println(a.size());
		Sys.println(new SignedId("7").value() + SignedId.find("q"));
		var o:String = new Attachable("k");
		Sys.println(Attachable.attach("m") + Attachable.file("f") + o);
		Sys.println(AttachmentValue.content("w") + new Slot("y").content());
		Sys.println(ProjectionRuntime.pluck("a") + Assert.equals(1, 1) + Notifications.instrument("i"));
	}
}
