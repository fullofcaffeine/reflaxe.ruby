package shared;

import rails.action_controller.CookieKey;
import rails.action_controller.FlashKey;
import rails.action_controller.SessionKey;

/** The names that the controller writes and the tests read. **/
class BoardKeys {
	public static inline final warning = FlashKey.of("warning");
	public static inline final lastTitle = CookieKey.of("last_title");
	public static final lastBoardId = SessionKey.int("last_board_id");
	public static inline final recentTitles = SessionKey.stringArray("recent_titles");
}
