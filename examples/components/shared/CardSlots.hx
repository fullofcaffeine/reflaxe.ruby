package shared;

// One named place for the card component's slot name, so the caller and the
// partial do not each repeat the string "body".
class CardSlots {
	public static inline var body:CardSlot = "body";
}

// Limit: `from String` lets any String literal pass as a `CardSlot`. The type
// names the value; it does not restrict it.
abstract CardSlot(String) from String to String {}
