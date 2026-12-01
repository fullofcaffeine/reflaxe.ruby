// Area fixture: for and while loops with break and continue, nested loops, and loop values. Each case here matches the interpreter under both
// profiles, so the fixture protects them all against a regression. From the 2026-11-29 compiler review.
enum K {
	Stop;
	Skip;
	Go(n:Int);
}

class Main {
	static function main() {
		var out = [];
		for (i in 0...5) {
			for (j in 0...5) {
				if (j == 3)
					break;
				if (j == 1)
					continue;
				if (i == 3)
					break;
				out.push(i * 10 + j);
			}
			if (i == 4)
				break;
		}
		Sys.println(out);
		out = [];
		Sys.println(out);
		out = [];
		var i = 0;

		i = 0;
		do {
			i++;
			if (i == 2)
				continue;
			if (i == 4)
				break;
			out.push(i * 100);
		} while (i < 10);
		Sys.println(out);
		var a = [1, 2, 3, 4, 5];
		var seen = [];
		for (x in a) {
			seen.push(x);
			if (x == 2)
				a.push(99);
			if (seen.length > 20)
				break;
		}
		Sys.println(seen);
		a = [1, 2, 3, 4, 5];
		seen = [];
		for (x in a) {
			seen.push(x);
			if (x == 2)
				a.remove(3);
		}
		Sys.println(seen);
		var n = 3;
		var cnt = 0;
		for (q in 0...n) {
			n = 10;
			cnt++;
		}
		Sys.println(cnt);
		var s = 0;
		for (q in -2...2)
			s += q;
		Sys.println(s);
		var w = 0;
		while (w++ < 3) {}
		Sys.println(w);
		w = 0;
		while (++w < 3) {}
		Sys.println(w);
		w = 5;
		while (w-- > 0)
			if (w == 2)
				break;
		Sys.println(w);
		var lbl = "";
		for (x in 0...3) {
			var y = 0;
			while (y < 3) {
				y++;
				if (y == 2)
					continue;
				if (x == 1)
					break;
				lbl += '$x$y ';
			}
		}
		Sys.println(lbl);
		function find(arr:Array<Int>, t:Int):Int {
			for (i in 0...arr.length) {
				if (arr[i] == t)
					return i;
			}
			return -1;
		}
		Sys.println(find([4, 5, 6], 6) + " " + find([4, 5, 6], 7));
		function nested():String {
			for (i in 0...3)
				for (j in 0...3) {
					switch (i + j) {
						case 3:
							return 'r$i$j';
						default:
					}
				}
			return "none";
		}
		Sys.println(nested());
		var it = [10, 20, 30].iterator();
		var tot = 0;
		while (it.hasNext()) {
			var v = it.next();
			if (v == 20)
				continue;
			tot += v;
		}
		Sys.println(tot);
		for (idx => val in ["a", "b"])
			Sys.println('$idx=$val');
		var m = [1 => "one", 2 => "two"];
		var keys = [];
		for (k => v in m)
			keys.push(k + v);
		keys.sort(Reflect.compare);
		Sys.println(keys);
		var chars = [];
		for (ci in 0..."héy".length)
			chars.push("héy".charAt(ci));
		Sys.println(chars);
		var total = 0;
		for (x in [for (i in 0...4) i * 2]) {
			if (x == 4)
				continue;
			total += x;
		}
		Sys.println(total);
		var trycnt = 0;
		for (i in 0...5) {
			try {
				if (i == 1)
					continue;
				if (i == 3)
					break;
				trycnt += 10;
			} catch (e:Dynamic) {}
			trycnt++;
		}
		Sys.println(trycnt);
		var fin = [];
		for (i in 0...3) {
			try {
				if (i == 1)
					throw "e";
				fin.push(i);
			} catch (e:String) {
				fin.push(-i);
				continue;
			}
			fin.push(100);
		}
		Sys.println(fin);
		var whv = 0;
		var cond = () -> {
			whv++;
			return whv < 4;
		};
		while (cond()) {}
		Sys.println(whv);
		var e = 0;
		while (e < 10) {
			e++;
			if (e % 2 == 0)
				continue;
			if (e > 6)
				break;
		}
		Sys.println(e);
		var li = new List<Int>();
		li.add(1);
		li.add(2);
		var ls = 0;
		for (x in li)
			ls += x;
		Sys.println(ls);
		var str = "";
		for (c in "abc".split("")) {
			for (d in "xy".split("")) {
				if (d == "y" && c == "b")
					break;
				str += c + d;
			}
		}
		Sys.println(str);
	}
}
