package shared;

// The slot names of the card component. There is no `from String`, so a plain
// String is not a `CardSlots`, and a misspelled `CardSlots.bdy` does not compile.
enum abstract CardSlots(String) to String {
	final body = "body";
}
