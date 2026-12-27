package models;

// A model without @:railsColumn: its query criteria accept any field (RHX2017).
@:railsModel("columnless_notes")
class ColumnlessNote extends rails.active_record.Base<ColumnlessNote> {}
