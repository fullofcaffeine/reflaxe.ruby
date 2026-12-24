package controllers;

import models.Document;
import models.Folder;
import rails.action_controller.Status;
import rails.macros.ControllerDsl.*;
import views.DocumentView;
import views.EmptyView;
import views.PlainLayoutView;

// The short forms of a controller. No class refers to this one: the build
// compiles it with `AppSources.include`. It has no filters and no `lifecycle`.
@:railsController
class DocumentsController extends rails.action_controller.Base {
	public function index() {
		renderView(EmptyView);
	}

	// `/folders/:folder_id/documents/:id`
	public function show() {
		var folder = Folder.find(params().route("folder_id"));
		renderView(DocumentView, {document: folder.documents.find(params().route("id"))}, {layout: PlainLayoutView});
	}

	public function create() {
		var folder = Folder.find(params().route("folder_id"));
		var document = folder.documents.build(permit(Document, [title, pageCount]));
		var status = document.save() ? Status.created : Status.unprocessableEntity;
		renderView(DocumentView, {document: document, note: "Saved"}, {status: status, layout: false});
	}

	// The segment is optional, so the value can be null.
	public function archive() {
		var year = params().get("year");
		render({plain: year == null ? "all" : year});
	}
}
