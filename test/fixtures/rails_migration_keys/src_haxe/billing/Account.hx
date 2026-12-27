package billing;

/** A table name that is not the plural of the association `account`. **/
@:railsModel("billing_accounts")
class Account extends rails.active_record.Base<Account> {
	@:railsColumn({primaryKey: true, dbType: "bigint"})
	public var id:Int;

	@:railsColumn
	public var name:String;
}
