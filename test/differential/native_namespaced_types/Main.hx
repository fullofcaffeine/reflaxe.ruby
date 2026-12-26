// `@:native("Billing::Plan")` on compiled types: Ruby defines each type in the
// module that the name says, and each use finds it there. It once defined the
// class `BillingPlan` and used `Billing::Plan`.

@:native("Billing::Plan")
class Plan {
	public static var made = 0;

	public final seats:Int;

	public function new(seats:Int) {
		this.seats = seats;
		made++;
	}

	public function price():Int {
		return seats * 10;
	}

	public static function free():Plan {
		return new Plan(0);
	}
}

@:native("Billing::Yearly::Plan")
class YearlyPlan extends Plan implements Priced {
	override public function price():Int {
		return super.price() * 12;
	}
}

@:native("Billing::Priced")
interface Priced {
	function price():Int;
}

@:native("Billing::State")
enum State {
	Open;
	Paid(amount:Int);
}

class Main {
	static function describe(state:State):String {
		return switch (state) {
			case Open: "open";
			case Paid(amount): "paid " + amount;
		}
	}

	static function main() {
		var plan = new Plan(3);
		var yearly = new YearlyPlan(2);
		var priced:Priced = yearly;
		Sys.println(plan.price() + " " + yearly.price() + " " + priced.price());
		Sys.println(Plan.free().seats + " " + Plan.made);
		Sys.println(describe(Open) + ", " + describe(Paid(yearly.price())));
		Sys.println(Std.isOfType(yearly, Plan) + " " + Std.isOfType(plan, YearlyPlan));
		Sys.println(Type.getClass(yearly) == YearlyPlan);
		Sys.println(Type.enumConstructor(Paid(1)));
	}
}
