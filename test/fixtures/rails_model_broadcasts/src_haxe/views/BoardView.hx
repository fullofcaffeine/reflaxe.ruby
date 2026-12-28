package views;

import models.Board;
import models.Notice;
import rails.action_view.HtmlNode;
import rails.turbo.StreamName;

typedef BoardLocals = {
	var board:Board;
	var notice:Notice;
}

@:railsTemplate("boards/show")
@:railsTemplateAst("render")
class BoardView {
	public static function render(locals:BoardLocals):HtmlNode {
		return <main>
			<turbo_stream_from stream=${StreamName.record(locals.board)} />
			<turbo_stream_from stream=${StreamName.recordPart(locals.board, "comments")} />
			<turbo_stream_from stream=${StreamName.record(locals.notice)} />
			<h1>${locals.board.title}</h1>
		</main>;
	}
}
