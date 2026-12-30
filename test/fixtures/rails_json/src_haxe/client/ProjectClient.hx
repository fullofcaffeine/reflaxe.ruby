package client;

import haxe.Json;
import rails.action_controller.JsonPage;
import shared.ProjectJson;

@:jsRequire("fs")
private extern class Files {
	static function readFileSync(path:String, encoding:String):String;
}

@:native("process")
private extern class Process {
	static final argv:Array<String>;
}

// A client in JavaScript that has the typedefs of the server. The arguments are
// files with the bodies that Rails sent.
class ProjectClient {
	static function main() {
		var page:ProjectPageJson = Json.parse(Files.readFileSync(Process.argv[2], "utf8"));
		var lines = page.projects.map(line);
		lines.push(page.total + " in all, " + page.counts["open"] + " open");
		var result:JsonPage<ProjectJson> = Json.parse(Files.readFileSync(Process.argv[4], "utf8"));
		lines.push('Page ${result.page}, ${result.perPage} per page, next ${result.hasNext}, ${result.items[1].title}');
		var failed:ErrorsJson = Json.parse(Files.readFileSync(Process.argv[3], "utf8"));
		js.Browser.console.log(lines.concat(failed.errors).join("\n"));
	}

	static function line(project:ProjectJson):String {
		return [
			project.title,
			switch (project.stage) {
				case Draft:
					"a draft";
				case Open:
					"is open";
			},
			// A text "10.1" would give "10.11".
			"" + (project.budget + 1),
			project.dueOn ?? "no date",
			project.openedAt == null ? "never" : "" + js.lib.Date.parse(project.openedAt),
			project.isLate ? "late" : "on time",
			[for (step in project.steps) step.stepName + "=" + step.isDone].join("+"),
			[
				for (task in project.tasks)
					task.owner.name + ":" + task.name + ":" + ((task.estimate ?? 0) + 1)
			].join("+"),
			project.lead?.profile?.city ?? "nobody"
		].join(", ");
	}
}
