/** A model whose columns become the table of a scenario. **/
@:railsModel("documents")
class Document extends rails.active_record.Base<Document> {
	@:railsColumn({nullable: false, dbType: "json", defaultValue: "{}"}) public var settings:String;
}
