package typomodels;

@:railsModel
class Account extends rails.active_record.Base<Account> {
	@:railsColumn({primaryKey: true})
	public var id:Int;
}
