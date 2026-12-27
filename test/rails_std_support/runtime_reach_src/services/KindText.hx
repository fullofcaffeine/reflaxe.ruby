package services;

import models.NoteKind;

// Each class is named at runtime only by its cast or its catch.
// Rails must keep both even though neither has any members.
class NoteLabel {}
class Refusal {}

/** Throws a value that is no exception, so its file needs `HxException`. **/
class KindText {
	public static function of(kind:NoteKind):String {
		return switch (kind) {
			case Plain: "plain";
			case Named(label, _): label;
		}
	}

	public static function checkedLabel(reason:String):String {
		try {
			var label = cast(reason, NoteLabel);
			return "unexpected label";
		} catch (_:Refusal) {
			return "unexpected refusal";
		} catch (message:String) {
			return message;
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
