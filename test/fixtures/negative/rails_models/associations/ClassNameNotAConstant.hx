import models.User;

@:railsModel("class_name_not_a_constant")
class ClassNameNotAConstant extends rails.active_record.Base<ClassNameNotAConstant> {
	@:railsColumn public var title:String;
	@:railsColumn public var userId:Int;
	@:belongsTo({className: "not a constant"})
	public var user:rails.ActiveRecord.BelongsTo<User>;
}
