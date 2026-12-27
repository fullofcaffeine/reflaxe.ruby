package controllers;

import models.Todo;
import models.User;
import rails.action_controller.Mime;
import rails.action_controller.RequestVariantToken;
import rails.action_controller.SendDisposition;
import rails.action_controller.Status;
import rails.action_view.Template;
import rails.macros.ViewMacro;
import rails.turbo.StreamTarget;
import rails.turbo.TurboStreams;
import shared.TodoSession;
import views.BadgeView;
import views.CardView;

// A snippet with statements takes the place of `snippet();`. The variables
// before it are the ones that the snippets in the docs use.
@:railsController
class SnippetController extends rails.action_controller.Base {
	static final lifecycle = [];

	public function show():Void {
		var target = StreamTarget.named("card");
		var todo = Todo.find(1);
		var user = User.find(1);
		var attrs = {title: "Ship"};
		var csvBody = "title\nShip\n";
		snippet();
	}

	function snippet():Void {}
}
