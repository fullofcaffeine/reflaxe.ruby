@:railsModel("precision_zero")
class PrecisionZero extends rails.active_record.Base<PrecisionZero> {
	@:railsColumn({dbType: "decimal", precision: 0, scale: 2})
	public var amount:Float;
}
