package shared;

import rails.action_controller.SessionKey;

class TodoSession {
	public static inline final visitCount = SessionKey.int("visit_count");
	public static inline final lastPath = SessionKey.string("last_path");
}
