package shared;

/** The ids that the view, the browser code, and the browser test share. A change here changes all three. **/
class RoomHooks {
	public static inline final BUTTON = "typing-button";
	public static inline final STATUS = "typing-status";

	public static inline function selector(id:String):String {
		return "#" + id;
	}
}
