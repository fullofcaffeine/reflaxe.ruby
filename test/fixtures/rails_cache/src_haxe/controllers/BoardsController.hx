package controllers;

import models.Board;
import rails.macros.ControllerDsl.*;
import stats.BoardStats;
import views.boards.IndexView;

@:railsController
class BoardsController extends ApplicationController {
	public function index():Void {
		renderView(IndexView, {boards: Board.order(Board.f.title.asc()).toArray()}, {layout: false});
	}

	public function report():Void {
		render({plain: BoardStats.report()});
	}
}
