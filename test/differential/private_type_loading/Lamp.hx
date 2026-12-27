private class Order {
	public static function after(lamp:Lamp):Lamp {
		return switch (lamp) {
			case Red: Green;
			case Green: Red;
		}
	}
}

enum Lamp {
	Red;
	Green;
}

class LampUse {
	public static function next(lamp:Lamp):Lamp {
		return Order.after(lamp);
	}
}
