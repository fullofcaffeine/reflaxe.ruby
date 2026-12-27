@:railsModel("scale_negative")
class ScaleNegative extends rails.active_record.Base<ScaleNegative> {
	@:railsColumn({dbType: "decimal", precision: 10, scale: -1})
	public var amount:Float;
}
