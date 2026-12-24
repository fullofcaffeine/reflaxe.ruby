package controllers;

import app.auth.UserAuth;
import models.ChatMessage;
import rails.action_controller.Status;
import rails.action_view.Template;
import rails.macros.ControllerDsl.*;
import rails.turbo.TurboStreams;
import routes.Routes;
import shared.ChatRoomContract;
import views.ChatPanelView;

@:railsController
class ChatMessagesController extends ApplicationController {
	static final lifecycle = {
		beforeAction(UserAuth.authenticate);
	};

	public function index() {
		respondTo(format -> {
			format.turboStream(() -> render({
				turboStream: TurboStreams.replace(ChatRoomContract.panelTarget(), Template.of(ChatPanelView), {
					messages: ChatMessage.latest().toArray()
				})
			}));
			format.html(() -> redirectToLocation(Routes.todosPath(), {status: Status.seeOther}));
		});
	}

	// The broadcast adds the message to each open board, also to the board of
	// the author. So the Turbo response has no content.
	public function create() {
		var message = UserAuth.currentRequired(this).chatMessages.create(permit(ChatMessage, [body]));
		if (message.persisted()) {
			TurboStreams.broadcastPrependTo(ChatRoomContract.streamName(), ChatRoomContract.streamTarget(), ChatRoomContract.rowTemplate(),
				ChatRoomContract.messageLocals(message));
		}
		respondTo(format -> {
			format.turboStream(() -> head(message.persisted() ? Status.noContent : Status.unprocessableEntity));
			format.html(() -> redirectToLocation(Routes.todosPath(), {status: Status.seeOther}));
		});
	}
}
