/** Each model has one association mistake in its own declaration. **/
class Main {
	static function main() {
		var foreignKeyMissing:ForeignKeyMissing = null;
		var foreignKeyOfOtherType:ForeignKeyOfOtherType = null;
		var targetNotAModel:TargetNotAModel = null;
		var unknownAssociationOption:UnknownAssociationOption = null;
		var misspelledAssociationOption:MisspelledAssociationOption = null;
		var unknownDependent:UnknownDependent = null;
		var misspelledDependent:MisspelledDependent = null;
		var namedForeignKeyMissing:NamedForeignKeyMissing = null;
		var misspelledForeignKey:MisspelledForeignKey = null;
		var derivedForeignKeyMissing:DerivedForeignKeyMissing = null;
		var unknownThrough:UnknownThrough = null;
		var misspelledThrough:MisspelledThrough = null;
		var throughOnBelongsTo:ThroughOnBelongsTo = null;
		var sourceNotAString:SourceNotAString = null;
		var classNameNotAConstant:ClassNameNotAConstant = null;
	}
}
