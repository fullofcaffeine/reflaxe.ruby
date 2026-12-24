package jobs;

import models.Board;

@:railsJob
class CountCardsJob extends rails.active_job.Base {
	public function perform(boardId:Int):Void {
		var board = Board.find(boardId);
		board.update({title: board.title + " (" + board.cards.count() + ")"});
	}
}
