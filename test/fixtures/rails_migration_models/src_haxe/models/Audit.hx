package models;

import legacy.AuditCode;

/** Only the migration `CreateAudits` names this model, so the app has no file for it. **/
@:railsModel("audits")
class Audit extends rails.active_record.Base<Audit> {
	@:railsColumn
	public var code:String;

	public function shownCode():String {
		AuditJob.performLater(1);
		return new AuditCode(code).shown();
	}
}
