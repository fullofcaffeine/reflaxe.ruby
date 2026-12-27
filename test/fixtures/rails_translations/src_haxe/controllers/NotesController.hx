package controllers;

import i18n.Texts;
import rails.macros.ControllerDsl.*;
import reports.NoteReport;
import ruby.Date as RubyDate;
import views.notes.IndexView;

@:railsController
class NotesController extends ApplicationController {
	public function index():Void {
		var count = params().get("count") == "1" ? 1 : 3;
		flash.noticeNow(Texts.notes.index.title());
		renderView(IndexView, {
			name: "<script>alert(1)</script>",
			count: count,
			status: params().get("status") ?? "open",
			due: new RubyDate(2026, 3, 1)
		});
	}

	/** Texts from a class that is no controller. **/
	public function report():Void {
		render({plain: NoteReport.lines("<script>").join("\n")});
	}

	public static function heading():String {
		return Texts.notes.new_.title();
	}
}
