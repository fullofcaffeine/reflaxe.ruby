package models;

import legacy.AuditCode;
import rails.active_support.TimeWithZone;

/** Only the migration `CreateAudits` names this model, so the app has no file for it. **/
@:railsModel("audits")
class Audit extends rails.active_record.Base<Audit> {
	@:railsColumn
	public var code:String;

	/** A Rails type with a `@:native` name, which the app uses too. **/
	@:railsColumn({dbType: "datetime"})
	public var seenAt:Null<TimeWithZone>;

	public function shownCode():String {
		AuditJob.performLater(1);
		return new AuditCode(code).shown();
	}
}
