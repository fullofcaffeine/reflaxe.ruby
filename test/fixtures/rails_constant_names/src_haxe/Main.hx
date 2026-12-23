import jobs.Interrupt;
import models.Process;
import models.process.Step;
import services.*;

class Main {
	static function main() {
		Sys.println(new Signal(3).show());
		Sys.println(Std.string(Queue.Low));
		Sys.println(new data.Report().name());
		Sys.println(new HTTPClient().get());
		Sys.println(Holder.make());
		Sys.println(new Set().n);
		Sys.println(new Comparable().v);
		Sys.println(jobs.Interrupt.label);
	}
}
