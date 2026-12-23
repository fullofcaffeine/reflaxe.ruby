package services;

import models.NoteKind;

/** Throws a value that is no exception, so its file needs `HxException`. **/
class KindText {
	public static function of(kind:NoteKind):String {
		return switch (kind) {
			case Plain: "plain";
			case Named(label, _): label;
		}
	}

	public static function refused(reason:String):String {
		try {
			throw reason;
		} catch (error:haxe.Exception) {
			return error.message;
		}
	}
}
