import rails.migration.Migration;
import rails.migration.MigrationOperation;

// Defaults that change a column whose type the compiler knows. A line that ends
// with a diagnostic code must give that warning; no other line may give one.

/** The type comes from a Haxe migration. **/
@:railsMigration({timestamp: "20260903000001", className: "CreateVisits"})
class CreateVisits extends Migration {
	static final operations:Array<MigrationOperation> = [
		CreateTable("visits", {
			columns: [
				Column("seenOn", DateColumn({})),
				Column("at", DateTimeColumn({defaultSql: CurrentTimestamp})),
				Column("opens", TimeColumn({})),
				Column("data", JsonColumn({})),
				Column("label", StringColumn({})),
				Column("code", StringColumn({})),
				Column("note", StringColumn({}))
			],
			timestamps: true
		})
	];
}

@:railsMigration({timestamp: "20260903000002", className: "WrongDefaults"})
class WrongDefaults extends Migration {
	static final operations:Array<MigrationOperation> = [
		ChangeDefault("visits", "seen_on", NullDefault, StringDefault("CURRENT_DATE")), // RHX2036
		ChangeDefault("visits", "opens", NullDefault, StringDefault("now()")), // RHX2036
		ChangeDefault("visits", "created_at", NullDefault, StringDefault("CURRENT_TIMESTAMP")), // RHX2036
		ChangeDefault("visits", "data", NullDefault, StringDefault("{}")), // RHX2042
		ChangeNullWithDefault("visits", "at", false, StringDefault("CURRENT_TIMESTAMP")), // RHX2036
		ChangeTable("visits", {
			columns: [Column("extra", JsonbColumn({}))],
			changeDefaults: [
				{name: "extra", from: NullDefault, to: StringDefault(" [1]")} // RHX2042
			]
		})
	];
}

/** Text that is right for its column, and columns whose type is not known. **/
@:railsMigration({timestamp: "20260903000003", className: "RightDefaults", externalTables: ["others"]})
class RightDefaults extends Migration {
	static final operations:Array<MigrationOperation> = [
		ChangeDefault("visits", "label", NullDefault, StringDefault("{}")),
		ChangeDefault("visits", "code", NullDefault, StringDefault("CURRENT_TIMESTAMP")),
		ChangeDefault("visits", "note", NullDefault, SqlDefault(CurrentTimestamp)),
		ChangeDefault("visits", "updated_at", NullDefault, SqlDefault(CurrentTimestamp)),
		ChangeDefault("others", "day", NullDefault, StringDefault("CURRENT_DATE")),
		ChangeDefault("others", "data", NullDefault, StringDefault("{}"))
	];
}

/** A later migration can repair a default, so the first one gives no warning. **/
@:railsMigration({timestamp: "20260903000004", className: "RepairedDefault"})
class RepairedDefault extends Migration {
	static final operations:Array<MigrationOperation> = [
		AddColumn("visits", "state", JsonColumn({})),
		ChangeDefault("visits", "state", NullDefault, StringDefault("{}")),
		ChangeDefault("visits", "state", StringDefault("{}"), JsonDefault("{}")),
		Reversible([RenameColumn("visits", "state", "status")], [RenameColumn("visits", "status", "state")]),
		ChangeDefault("visits", "status", JsonDefault("{}"), StringDefault("[]")), // RHX2042
		RemoveColumnWithType("visits", "code", StringColumn({})),
		AddColumn("visits", "code", DateColumn({})),
		ChangeDefault("visits", "code", NullDefault, StringDefault("today")) // RHX2036
	];
}

/** The type comes from the model of today. **/
@:railsMigration({timestamp: "20260903000005", className: "ModelDefaults", knownModels: ["Event"]})
class ModelDefaults extends Migration {
	static final operations:Array<MigrationOperation> = [
		ChangeDefault("events", "held_on", NullDefault, StringDefault("CURRENT_DATE")), // RHX2036
		ChangeDefault("events", "details", NullDefault, StringDefault("{}")) // RHX2042
	];
}

/** Rails owns the table in this migration, so the model of today does not count. **/
@:railsMigration({
	timestamp: "20260903000006",
	className: "ExternalDefaults",
	knownModels: ["Event"],
	externalTables: ["events"]
})
class ExternalDefaults extends Migration {
	static final operations:Array<MigrationOperation> = [ChangeDefault("events", "held_on", NullDefault, StringDefault("CURRENT_DATE"))];
}

class Defaults {
	static function main() {}
}
