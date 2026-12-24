import {Register} from "railshx/genes/Register"

export const UnicodeString = Register.global("$hxClasses")["_UnicodeString.UnicodeString"] = 
class UnicodeString {
	static get length() {
		return this.get_length()
	}
	static get_length(this1) {
		let l = 0;
		let _g_offset = 0;
		let _g_s = this1;
		while (_g_offset < _g_s.length) {
			let s = _g_s;
			let index = _g_offset++;
			let c = s.charCodeAt(index);
			if (c >= 55296 && c <= 56319) {
				c = c - 55232 << 10 | s.charCodeAt(index + 1) & 1023;
			};
			let c1 = c;
			if (c1 >= 65536) {
				++_g_offset;
			};
			let c2 = c1;
			++l;
		};
		return l;
	}
	static get __name__() {
		return "_UnicodeString.UnicodeString_Impl_"
	}
	get __class__() {
		return UnicodeString
	}
}


//# sourceMappingURL=UnicodeString.js.map