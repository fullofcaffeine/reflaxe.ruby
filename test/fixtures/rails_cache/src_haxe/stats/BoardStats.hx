package stats;

import models.Board;
import rails.Rails;
import rails.cache.CacheKey;

using rails.active_support.Durations;

enum Trend {
	Steady;
	Growing(cards:Int, since:String);
}

typedef BoardRow = {
	var title:String;
	var cards:Int;
	var ?note:String;
	var trend:Trend;
	var labels:Map<String, Array<Int>>;
}

/** Values that are slow to compute. **/
class BoardStats {
	public static inline final cardCount:CacheKey<Int> = CacheKey.named("boards/card_count");
	public static inline final rows:CacheKey<Array<BoardRow>> = CacheKey.named("boards/rows");

	static inline final sizeOf:CacheKey<String> = CacheKey.named("boards/size");
	static inline final trendOfToday:CacheKey<Trend> = CacheKey.named("boards/trend");

	public static function countFor(board:Board, compute:() -> Int):Int {
		return Rails.cache.fetch(cardCount.at(board), {expiresIn: 10.minutes(), raceConditionTtl: 5.seconds()}, compute);
	}

	// A `return` before the end needs a Ruby lambda, which is strict about its arguments.
	public static function size(count:Int):String {
		return Rails.cache.fetch(sizeOf.at(count), () -> {
			if (count > 10) {
				return "big";
			}
			return "small";
		});
	}

	public static function cachedRows():Array<BoardRow> {
		return Rails.cache.fetch(rows, () -> [
			for (board in Board.order(Board.f.title.asc()).toArray())
				{
					title: board.title,
					cards: board.cards.count(),
					trend: Growing(2, "May"),
					labels: ["ids" => [1, 2]]
				}
		]);
	}

	/** `==` and `switch` must know a constructor that came out of the cache. **/
	@:native("steady_after_the_cache?")
	public static function steadyAfterTheCache():Bool {
		Rails.cache.write(trendOfToday, Steady);
		return Rails.cache.read(trendOfToday) == Steady && trend(Rails.cache.read(trendOfToday)) == "steady";
	}

	public static function report():String {
		return [
			for (row in cachedRows()) [
				row.title,
				"" + row.cards,
				row.note ?? "none",
				trend(row.trend),
				"" + row.labels["ids"].length
			].join(":")
		].join("|");
	}

	static function trend(value:Trend):String {
		return switch (value) {
			case Steady: "steady";
			case Growing(cards, since): "+" + cards + " since " + since;
		}
	}

	public static function remember(count:Int):Bool {
		Rails.cache.write(cardCount, count);
		Rails.cache.write(cardCount, count, {expiresIn: 1.hours()});
		return Rails.cache.exists(cardCount) && Rails.cache.read(cardCount) == count;
	}

	public static function forget():Bool {
		return Rails.cache.delete(cardCount);
	}
}
