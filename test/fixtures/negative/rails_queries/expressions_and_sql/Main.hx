import models.Todo;
import models.User;
import rails.active_record.Expr;
import rails.active_record.Sql;
import rails.active_record.SqlWhere;

/** Each statement uses a wrong expression, or a raw SQL String without the typed wrapper. **/
class Main {
	static function main() {
		Todo.order("LOWER(title) ASC");
		Todo.order(Expr.lower(User.f.name).asc());
		Todo.order(Expr.lower(Todo.f.id).asc());
		Todo.order(Todo.f.id.lower().asc());
		Todo.whereExpr(Expr.field(Todo.f.title));
		Todo.whereExpr(Expr.lower(User.f.name).eq("owner"));
		Todo.whereExpr(Expr.field(Todo.f.id).gt("one"));
		Todo.where(User.f.name.eq("owner"));
		Todo.where(Todo.f.id.gt("one"));
		Todo.where("status = 'open'");
		Todo.whereSql("status = 'open'");
		var userFragment:Sql<User, SqlWhere> = Sql.unsafeWhere("name = 'owner'");
		Todo.whereSql(userFragment);
		Todo.orderSql(Sql.unsafeWhere("status = 'open'"));
	}
}
