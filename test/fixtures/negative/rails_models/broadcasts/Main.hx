import rails.turbo.StreamName;

/** Each model has one mistake with `@:broadcastsRefreshes`. **/
class Main {
	static function main() {
		var onClass:OnClass = null;
		var onHasMany:OnHasMany = null;
		var onColumn:OnColumn = null;
		var withArgument:WithArgument = null;
		var onStatic:OnStatic = null;
		var methodArgument:MethodArgument = null;
		var ownedOnClass:OwnedOnClass = null;
		StreamName.record("text");
		var wrongModel:StreamName<Card> = StreamName.record((null : Board));
	}
}
