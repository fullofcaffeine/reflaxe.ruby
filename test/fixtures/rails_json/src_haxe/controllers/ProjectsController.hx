package controllers;

import models.Person;
import models.Project;
import rails.action_controller.RenderJson;
import rails.action_controller.Status;
import rails.active_record.ModelErrors.errors;
import rails.macros.ControllerDsl.*;
import reports.ProjectReport;
import shared.ProjectJson;

// An API with the names of the columns. `due_on` is the column `dueOn`.
private typedef ProjectRow = {
	var title:String;
	var due_on:Null<String>;
}

@:railsController
class ProjectsController extends ApplicationController {
	public function index():Void {
		render({json: ProjectReport.page()});
	}

	public function browse():Void {
		var projects = Project.order(Project.f.title.asc()).order(Project.f.id.asc());
		render({json: jsonPage(projects, ProjectJson, {page: params().get("page"), perPage: 2})});
	}

	public function show():Void {
		var project = Project.findBy({id: Std.parseInt(params().route("id"))});
		if (project == null) {
			head(Status.notFound);
			return;
		}
		render({json: asJson(project, ProjectJson)});
	}

	public function create():Void {
		var project = Project.build(permit(Project, [title, stage, budget]));
		if (!project.save()) {
			var body:ErrorsJson = {errors: errors(project).fullMessages()};
			render({json: body, status: Status.unprocessableEntity});
			return;
		}
		respond({id: project.id}, Status.created);
	}

	public function destroy():Void {
		Project.find(params().route("id")).destroy();
		head(Status.noContent);
	}

	public function rows():Void {
		render({json: asJson(Project.order(Project.f.title.asc()).toArray(), ProjectRow)});
	}

	// The record is one call, so it is read once.
	public function latest():Void {
		render({json: asJson(Project.last(), ProjectRow)});
	}

	// The parameter type checks the value of each call, as `render` does.
	function respond(body:RenderJson, status:Status):Void {
		render({json: body, status: status});
	}
}
