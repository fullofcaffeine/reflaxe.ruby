enum abstract Role(String) {
	var Member = "member";
	var Admin = "admin";
}

@:railsModel("accounts")
class Account extends rails.active_record.Base<Account> {
	@:railsColumn({primaryKey: true})
	public var id:Int;

	@:railsColumn
	@:railsEnum
	public var role:Role;
}

/** Each statement uses the enum column with a value that its type does not have. **/
class Main {
	static function main() {
		Account.where({role: "admin"});
		Account.where({role: Role.Owner});
		var account:Account = Account.find(1);
		Sys.println(account.role == "admin");
		Sys.println(switch (account.role) {
			case Member: 1;
		});
	}
}
