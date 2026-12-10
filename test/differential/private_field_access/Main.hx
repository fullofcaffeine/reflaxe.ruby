// Private instance variables, read and written from every place that Haxe
// allows: the object itself, another instance of the same class, a subclass,
// a static method of the class, an unrelated class with @:access or
// @:privateAccess, an inline method expanded in another class, a closure, and
// reflection. Default output gives such a variable a public Ruby accessor;
// `-D reflaxe_ruby_private_field_accessors` makes it protected and lowers the
// accesses that Ruby visibility would refuse to `__send__`. Run the lane with
// and without the define: both must match the interpreter.
class Account {
	var balance:Int;
	var history:Array<String> = [];
	var next:Int = 1;
	var audit:Int->String;
	@:isVar var limit(get, set):Int = 100;

	public static var opened:Int = 0;
	static var serial:Int = 0;

	public function new(balance:Int) {
		this.balance = balance;
		audit = amount -> "audit " + amount + " of " + this.balance;
		serial++;
		opened = serial;
	}

	function get_limit():Int
		return limit;

	function set_limit(value:Int):Int
		return limit = value;

	public function deposit(amount:Int):Int {
		balance += amount;
		history.push("deposit " + amount);
		next++;
		return balance;
	}

	// The same class may read and write another instance's private state.
	public function transferTo(other:Account, amount:Int):Void {
		balance -= amount;
		other.balance += amount;
		other.history.push("from peer " + amount);
		other.next = other.next + 1;
	}

	public function compare(other:Account):Int
		return balance - other.balance;

	public function closure():Void->Int {
		return () -> balance + next;
	}

	public function auditLast():String
		return audit(balance);

	public inline function peekBalance():Int
		return balance;

	public function describe():String
		return "balance=" + balance + " next=" + next + " limit=" + limit + " history=" + history.join("|");

	// A static method is not inside an instance, but Haxe still allows it.
	public static function seeded(amount:Int):Account {
		var account = new Account(0);
		account.balance = amount;
		account.next += 10;
		account.limit = amount * 2;
		return account;
	}

	public static function readBalance(account:Account):Int
		return account.balance;

	public static function serialNumber():Int
		return serial;
}

class Savings extends Account {
	var rate:Int;

	public function new(balance:Int, rate:Int) {
		super(balance);
		this.rate = rate;
	}

	// A subclass may read and write its own inherited private state.
	public function accrue():Int {
		balance += balance * rate;
		next++;
		limit += 1;
		return balance;
	}

	// A subclass may also reach the private state of a base-typed instance.
	public function poach(from:Account):Int {
		from.balance -= 1;
		balance += 1;
		return from.balance;
	}
}

@:access(Account)
class Auditor {
	public function new() {}

	public function inspect(account:Account):String
		return "auditor sees " + account.balance + " next " + account.next;

	public function adjust(account:Account):Void {
		account.balance *= 2;
		account.next++;
		account.history.push("adjusted");
	}

	public function callAudit(account:Account):String
		return account.audit(7);

	// `++` and `--` in value position, and a receiver that must run once.
	public function steps(account:Account):String {
		var before = account.next++;
		var after = ++account.next;
		var fresh = Account.seeded(3).next--;
		return before + " " + after + " " + fresh + " " + account.next;
	}
}

class Main {
	static function main() {
		var a = new Account(10);
		var b = new Account(5);
		Sys.println(a.deposit(5));
		a.transferTo(b, 3);
		Sys.println(a.describe());
		Sys.println(b.describe());
		Sys.println(a.compare(b));
		Sys.println(a.closure()());
		Sys.println(a.auditLast());

		var s = Account.seeded(40);
		Sys.println(s.describe());
		Sys.println(Account.readBalance(s));
		Sys.println("serial " + Account.serialNumber() + " opened " + Account.opened);

		var savings = new Savings(10, 2);
		Sys.println(savings.accrue());
		Sys.println(savings.poach(a));
		Sys.println(savings.describe());

		var auditor = new Auditor();
		Sys.println(auditor.inspect(a));
		auditor.adjust(a);
		Sys.println(a.describe());
		Sys.println(auditor.callAudit(a));
		Sys.println(auditor.steps(a));
		Sys.println("serial " + Account.serialNumber());

		// An inline method expands to `b.balance` here, outside the class.
		Sys.println(b.peekBalance());
		@:privateAccess {
			b.balance = 99;
			b.next -= 1;
			Sys.println(b.balance + b.next);
		}

		// Reflection sees private variables as fields.
		Sys.println(Reflect.field(a, "balance"));
		Reflect.setField(a, "balance", 1234);
		Sys.println(a.describe());
		Sys.println(Reflect.hasField(a, "balance"));
		var names = Reflect.fields(a);
		names.sort(Reflect.compare);
		Sys.println(names.join(","));
		var dynamicAccount:Dynamic = a;
		dynamicAccount.balance = dynamicAccount.balance + 1;
		Sys.println(a.describe());
	}
}
