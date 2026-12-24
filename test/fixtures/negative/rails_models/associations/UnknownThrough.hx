import models.User;

@:railsModel("unknown_through")
class UnknownThrough extends rails.active_record.Base<UnknownThrough> {
	@:hasMany({through: "missing", source: "user"}) public var todoOwners:rails.ActiveRecord.HasMany<User>;
}
