import rails.migration.Migration;
import rails.migration.MigrationOperation;

// One Haxe-authored migration for each row of ../scenarios.rb. That file holds
// the hand-written Rails migration that each class must equal, and the
// expected result on each database.

@:railsMigration({timestamp: "20260902000001", className: "ColumnTypes", version: "7.1"})
class ColumnTypes extends Migration {
	static final operations:Array<MigrationOperation> = [
		CreateTable("samples", {
			columns: [
				Column("label", StringColumn({nullable: false, defaultValue: "it's \"quoted\" \\ café", limit: 80})),
				Column("body", TextColumn({})),
				Column("small", IntegerColumn({limit: 2})),
				Column("plain", IntegerColumn({nullable: false, defaultValue: -7})),
				Column("big", IntegerColumn({limit: 8, defaultValue: 42})),
				Column("active", BooleanColumn({nullable: false, defaultValue: true})),
				Column("hidden", BooleanColumn({defaultValue: false})),
				Column("ratio", FloatColumn({defaultValue: 0.5})),
				Column("amount",
					DecimalColumn({
						nullable: false,
						defaultValue: 10.25,
						precision: 12,
						scale: 4
					})),
				Column("due_on", DateColumn({defaultValue: "2026-01-31"})),
				Column("seen_at", DateTimeColumn({defaultValue: "2026-01-31 10:20:30", precision: 3})),
				Column("opens_at", TimeColumn({})),
				Column("payload", BinaryColumn({})),
				Index(["label", "plain"], {})
			],
			timestamps: true
		})
	];
}

@:railsMigration({timestamp: "20260902000002", className: "JsonColumns", version: "7.1"})
class JsonColumns extends Migration {
	static final operations:Array<MigrationOperation> = [AddColumn("accounts", "settings", JsonColumn({}))];
}

@:railsMigration({timestamp: "20260902000003", className: "JsonDefaults", version: "7.1"})
class JsonDefaults extends Migration {
	static final operations:Array<MigrationOperation> = [
		AddColumn("accounts", "settings", JsonColumn({nullable: false, defaultValue: "{}"}))
	];
}

@:railsMigration({timestamp: "20260902000004", className: "JsonbColumns", version: "7.1"})
class JsonbColumns extends Migration {
	static final operations:Array<MigrationOperation> = [
		CreateTable("documents", {columns: [Column("data", JsonbColumn({nullable: false, defaultValue: "{\"tags\": []}"}))]})
	];
}

@:railsMigration({timestamp: "20260902000005", className: "UuidKeys", version: "7.1"})
class UuidKeys extends Migration {
	static final operations:Array<MigrationOperation> = [
		CreateTable("tokens", {idType: UuidPrimaryKey, columns: [Column("label", StringColumn({}))]}),
		CreateTable("token_uses", {columns: [Reference("token", {type: UuidPrimaryKey, nullable: false, foreignKey: true})]})
	];
}

@:railsMigration({timestamp: "20260902000006", className: "PrimaryKeys", version: "7.1"})
class PrimaryKeys extends Migration {
	static final operations:Array<MigrationOperation> = [
		CreateTable("integer_keys", {idType: IntegerPrimaryKey, columns: [Column("label", StringColumn({}))]}),
		CreateTable("string_keys", {idType: StringPrimaryKey, columns: [Column("label", StringColumn({}))]}),
		CreateTable("named_keys", {primaryKey: "named_id", columns: [Column("label", StringColumn({}))]}),
		CreateTable("composite_keys", {
			primaryKeys: ["shop", "number"],
			columns: [
				Column("shop", IntegerColumn({nullable: false})),
				Column("number", IntegerColumn({nullable: false}))
			]
		}),
		CreateTable("no_keys", {id: false, columns: [Column("label", StringColumn({}))]})
	];
}

@:railsMigration({timestamp: "20260902000007", className: "AddColumnDefaults", version: "7.1"})
class AddColumnDefaults extends Migration {
	static final operations:Array<MigrationOperation> = [
		AddColumn("accounts", "status", StringColumn({nullable: false, defaultValue: "it's \"new\" \\ café"})),
		AddColumn("accounts", "empty", StringColumn({defaultValue: ""})),
		AddColumn("accounts", "score", IntegerColumn({nullable: false, defaultValue: 0})),
		AddColumn("accounts", "enabled", BooleanColumn({nullable: false, defaultValue: true})),
		AddColumn("accounts", "balance", DecimalColumn({defaultValue: 1.5, precision: 8, scale: 2})),
		AddColumnIfNotExists("accounts", "extra", TextColumn({}))
	];
}

@:railsMigration({timestamp: "20260902000008", className: "ChangeColumns", version: "7.1"})
class ChangeColumns extends Migration {
	static final operations:Array<MigrationOperation> = [
		Reversible([
			ChangeColumn("accounts", "code", StringColumn({limit: 60})),
			ChangeColumn("accounts", "rank", IntegerColumn({limit: 8})),
			ChangeColumn("widgets", "price", DecimalColumn({precision: 14, scale: 3})),
			ChangeColumn("widgets", "title", StringColumn({nullable: false, defaultValue: "none", limit: 200}))
		], [
			ChangeColumn("widgets", "title", StringColumn({nullable: false, defaultValue: "untitled"})),
			ChangeColumn("widgets", "price", DecimalColumn({precision: 10, scale: 2})),
			ChangeColumn("accounts", "rank", IntegerColumn({})),
			ChangeColumn("accounts", "code", StringColumn({limit: 20}))
		])
	];
}

@:railsMigration({timestamp: "20260902000009", className: "ChangeColumnToOptional", version: "7.1"})
class ChangeColumnToOptional extends Migration {
	static final operations:Array<MigrationOperation> = [
		Reversible([ChangeColumn("widgets", "title", StringColumn({nullable: true}))], [
			ChangeColumn("widgets", "title", StringColumn({nullable: false, defaultValue: "untitled"}))
		]),
		Reversible([
			ChangeTable("accounts", {changeColumns: [{name: "name", column: StringColumn({nullable: true, limit: 90})}]})
		], [
			ChangeTable("accounts", {changeColumns: [{name: "name", column: StringColumn({nullable: false})}]})
		])
	];
}

@:railsMigration({timestamp: "20260902000010", className: "NullsAndDefaults", version: "7.1"})
class NullsAndDefaults extends Migration {
	static final operations:Array<MigrationOperation> = [
		ChangeNullWithDefault("accounts", "rank", false, IntDefault(5)),
		ChangeDefault("accounts", "rank", NullDefault, IntDefault(3)),
		ChangeDefault("widgets", "title", StringDefault("untitled"), StringDefault("it's new")),
		ChangeNull("widgets", "title", true)
	];
}

@:railsMigration({timestamp: "20260902000011", className: "Renames", version: "7.1"})
class Renames extends Migration {
	static final operations:Array<MigrationOperation> = [
		Reversible([
			RenameColumn("widgets", "sku", "stock_code"),
			RenameIndex("widgets", "index_widgets_on_stock_code", "widgets_stock"),
			RenameTable("widgets", "parts")
		], [
			RenameTable("parts", "widgets"),
			RenameIndex("widgets", "widgets_stock", "index_widgets_on_stock_code"),
			RenameColumn("widgets", "stock_code", "sku")
		])
	];
}

@:railsMigration({timestamp: "20260902000012", className: "Indexes", version: "7.1"})
class Indexes extends Migration {
	static final operations:Array<MigrationOperation> = [
		AddIndex("accounts", "code", {unique: true}),
		AddCompositeIndex("widgets", ["account_id", "priority"], {
			name: "widgets_by_priority",
			orders: [{column: "priority", direction: Desc}]
		}),
		AddIndex("widgets", "title", {ifNotExists: true}),
		RemoveIndex("widgets", "sku")
	];
}

@:railsMigration({timestamp: "20260902000013", className: "LongIndexNames", version: "7.1"})
class LongIndexNames extends Migration {
	static final operations:Array<MigrationOperation> = [
		CreateTable("subscription_renewal_notices", {
			columns: [
				Column("customer_reference_code", StringColumn({limit: 40})),
				Column("renewal_reference_code", StringColumn({limit: 40})),
				Index(["customer_reference_code", "renewal_reference_code"], {})
			]
		})
	];
}

@:railsMigration({timestamp: "20260902000014", className: "TooLongIndexName", version: "7.1"})
class TooLongIndexName extends Migration {
	static final operations:Array<MigrationOperation> = [
		AddIndex("accounts", "code", {name: "index_accounts_on_code_with_a_name_that_is_longer_than_each_database_allows"})
	];
}

@:railsMigration({timestamp: "20260902000015", className: "PostgresqlIndexes", version: "7.1"})
class PostgresqlIndexes extends Migration {
	static final operations:Array<MigrationOperation> = [
		AddColumn("accounts", "data", JsonbColumn({})),
		AddIndex("accounts", "data", {name: "accounts_data", usingMethod: "gin", opclass: "jsonb_path_ops"}),
		AddIndex("accounts", "code", {
			unique: true,
			name: "accounts_code",
			includeColumns: ["name"],
			nullsNotDistinct: true
		})
	];
}

@:railsMigration({
	timestamp: "20260902000016",
	className: "ConcurrentIndexes",
	version: "7.1",
	disableDdlTransaction: true
})
class ConcurrentIndexes extends Migration {
	static final operations:Array<MigrationOperation> = [AddIndex("accounts", "code", {indexAlgorithm: Concurrently})];
}

@:railsMigration({timestamp: "20260902000017", className: "MysqlIndexes", version: "7.1"})
class MysqlIndexes extends Migration {
	static final operations:Array<MigrationOperation> = [
		AddIndex("accounts", "notes", {name: "accounts_notes_text", indexType: "fulltext"}),
		AddIndex("accounts", "notes", {name: "accounts_notes_prefix", length: 12}),
		AddCompositeIndex("accounts", ["name", "code"], {
			name: "accounts_name_code",
			lengths: [{column: "name", length: 8}, {column: "code", length: 4}],
			indexAlgorithm: Inplace
		})
	];
}

@:railsMigration({timestamp: "20260902000018", className: "IndexLocks", version: "7.1"})
class IndexLocks extends Migration {
	static final operations:Array<MigrationOperation> = [AddIndex("accounts", "code", {indexLock: None})];
}

@:railsMigration({timestamp: "20260902000019", className: "ForeignKeys", version: "7.1"})
class ForeignKeys extends Migration {
	static final operations:Array<MigrationOperation> = [
		AddForeignKey("widgets", "accounts", {name: "widgets_account", onDelete: Cascade, onUpdate: Cascade})
	];
}

@:railsMigration({timestamp: "20260902000020", className: "DeferredForeignKeys", version: "7.1"})
class DeferredForeignKeys extends Migration {
	static final operations:Array<MigrationOperation> = [
		AddForeignKey("widgets", "accounts", {
			column: "account_id",
			name: "widgets_account",
			onDelete: Nullify,
			validate: false,
			deferrable: Deferred
		})
	];
}

@:railsMigration({timestamp: "20260902000021", className: "ValidatedForeignKeys", version: "7.1"})
class ValidatedForeignKeys extends Migration {
	static final operations:Array<MigrationOperation> = [
		AddForeignKey("widgets", "accounts", {name: "widgets_account", validate: false}),
		ValidateForeignKeyByName("widgets", "widgets_account"),
		ValidateForeignKey("widgets", "accounts")
	];
}

@:railsMigration({timestamp: "20260902000022", className: "RemoveForeignKeyExact", version: "7.1"})
class RemoveForeignKeyExact extends Migration {
	static final operations:Array<MigrationOperation> = [
		Reversible([
			AddForeignKey("widgets", "accounts", {name: "widgets_account", onDelete: Cascade})
		],
			[RemoveForeignKeyByName("widgets", "widgets_account")]),
		RemoveForeignKeyExactly("widgets", "accounts", {column: "account_id", name: "widgets_account", onDelete: Cascade}, {})
	];
}

@:railsMigration({timestamp: "20260902000023", className: "RemoveRestrictForeignKey", version: "7.1"})
class RemoveRestrictForeignKey extends Migration {
	static final operations:Array<MigrationOperation> = [
		Reversible([
			AddForeignKey("widgets", "accounts", {name: "widgets_account", onDelete: Restrict, onUpdate: Restrict})
		],
			[RemoveForeignKeyByName("widgets", "widgets_account")]),
		RemoveForeignKeyExactly("widgets", "accounts", {
			column: "account_id",
			name: "widgets_account",
			onDelete: Restrict,
			onUpdate: Restrict
		}, {})
	];
}

@:railsMigration({timestamp: "20260902000024", className: "RemoveRestrictForeignKeyIfExists", version: "7.1"})
class RemoveRestrictForeignKeyIfExists extends Migration {
	static final operations:Array<MigrationOperation> = [
		Reversible([
			AddForeignKey("widgets", "accounts", {name: "widgets_account", onDelete: Restrict})
		],
			[RemoveForeignKeyByName("widgets", "widgets_account")]),
		RemoveForeignKeyExactly("widgets", "accounts", {column: "account_id", name: "widgets_account", onDelete: Restrict}, {ifExists: true})
	];
}

@:railsMigration({timestamp: "20260902000025", className: "RemoveIndexExact", version: "7.1"})
class RemoveIndexExact extends Migration {
	static final operations:Array<MigrationOperation> = [RemoveIndexExactly("widgets", ["sku"], {name: "index_widgets_on_sku"}, {})];
}

@:railsMigration({timestamp: "20260902000026", className: "References", version: "7.1"})
class References extends Migration {
	static final operations:Array<MigrationOperation> = [
		AddReference("widgets", "owner", {
			foreignKey: true,
			foreignKeyToTable: "accounts",
			foreignKeyOnDelete: Nullify,
			indexName: "widgets_owner"
		}),
		AddReference("widgets", "subject", {polymorphic: true}),
		AddReferenceIfNotExists("widgets", "seller", {index: false}),
		CreateTable("orders", {
			columns: [
				Reference("account", {nullable: false, foreignKey: true, indexUnique: true}),
				Reference("part", {foreignKeyToTable: "widgets", foreignKeyName: "orders_part"})
			]
		})
	];
}

@:railsMigration({timestamp: "20260902000027", className: "JoinTables", version: "7.1"})
class JoinTables extends Migration {
	static final operations:Array<MigrationOperation> = [
		CreateJoinTable("accounts", "widgets", {}),
		CreateJoinTable("accounts", "tags", {tableName: "account_tags", nullable: true, index: true}),
		Reversible([DropJoinTable("accounts", "widgets", {ifExists: true})], [CreateJoinTable("accounts", "widgets", {})])
	];
}

@:railsMigration({timestamp: "20260902000028", className: "CheckConstraints", version: "7.1"})
class CheckConstraints extends Migration {
	static final operations:Array<MigrationOperation> = [
		AddCheckConstraint("widgets", "priority >= 0", {name: "widgets_priority_positive"}),
		AddCheckConstraint("widgets", "title <> 'it''s bad'", {name: "widgets_title_allowed"}),
		Reversible([RemoveCheckConstraint("widgets", "widgets_title_allowed")], [
			AddCheckConstraint("widgets", "title <> 'it''s bad'", {name: "widgets_title_allowed"})
		])
	];
}

@:railsMigration({timestamp: "20260902000029", className: "ValidatedCheckConstraints", version: "7.1"})
class ValidatedCheckConstraints extends Migration {
	static final operations:Array<MigrationOperation> = [
		AddCheckConstraint("widgets", "priority >= 0", {name: "widgets_priority_positive", validate: false}),
		ValidateCheckConstraint("widgets", "widgets_priority_positive"),
		AddCheckConstraint("widgets", "price >= 0", {name: "widgets_price_positive", validate: false}),
		ChangeTable("widgets", {validateConstraints: ["widgets_price_positive"]})
	];
}

@:railsMigration({timestamp: "20260902000030", className: "UniqueConstraints", version: "7.1"})
class UniqueConstraints extends Migration {
	static final operations:Array<MigrationOperation> = [
		AddUniqueConstraint("accounts", ["name"], {name: "accounts_name_once", deferrable: Deferred}),
		ChangeTable("accounts", {
			uniqueConstraints: [
				{columns: ["code"], options: {name: "accounts_code_once", nullsNotDistinct: true}}
			]
		})
	];
}

@:railsMigration({timestamp: "20260902000031", className: "GuardedUniqueConstraints", version: "7.1"})
class GuardedUniqueConstraints extends Migration {
	static final operations:Array<MigrationOperation> = [
		Reversible([
			AddUniqueConstraintIfNotExists("accounts", ["name"], {name: "accounts_name_once"}),
			AddUniqueConstraintIfNotExists("accounts", ["name"], {name: "accounts_name_once"}),
			ChangeTable("accounts", {uniqueConstraintsIfNotExists: [{columns: ["code"], options: {name: "accounts_code_once"}}]}),
			ChangeTable("accounts", {uniqueConstraintsIfNotExists: [{columns: ["code"], options: {name: "accounts_code_once"}}]})
		], [
			ChangeTable("accounts", {removeUniqueConstraintsIfExists: [{columns: ["code"], options: {name: "accounts_code_once"}}]}),
			ChangeTable("accounts", {removeUniqueConstraintsIfExists: [{columns: ["code"], options: {name: "accounts_code_once"}}]}),
			RemoveUniqueConstraintIfExists("accounts", ["name"], {name: "accounts_name_once"}),
			RemoveUniqueConstraintIfExists("accounts", ["name"], {name: "accounts_name_once"})
		])
	];
}

@:railsMigration({timestamp: "20260902000032", className: "UniqueConstraintFromIndex", version: "7.1"})
class UniqueConstraintFromIndex extends Migration {
	static final operations:Array<MigrationOperation> = [
		Reversible([
			AddIndex("accounts", "code", {unique: true, name: "accounts_code_index"}),
			AddUniqueConstraintUsingIndex("accounts", "accounts_code_index", {name: "accounts_code_once"})
		], [RemoveUniqueConstraint("accounts", ["code"], {name: "accounts_code_once"})])
	];
}

@:railsMigration({timestamp: "20260902000033", className: "ExclusionConstraints", version: "7.1"})
class ExclusionConstraints extends Migration {
	static final operations:Array<MigrationOperation> = [
		EnableExtension("btree_gist"),
		AddExclusionConstraint("widgets", "priority WITH =", {name: "widgets_priority_once", usingMethod: "gist", where: "priority > 0"}),
		ChangeTable("widgets", {
			exclusionConstraints: [
				{expression: "sku WITH =", options: {name: "widgets_sku_once", usingMethod: "gist", deferrable: Immediate}}
			]
		})
	];
}

@:railsMigration({timestamp: "20260902000034", className: "GuardedExclusionConstraints", version: "7.1"})
class GuardedExclusionConstraints extends Migration {
	static final operations:Array<MigrationOperation> = [
		Reversible([
			AddExclusionConstraintIfNotExists("widgets", "title WITH =", {name: "widgets_title_once"}),
			AddExclusionConstraintIfNotExists("widgets", "title WITH =", {name: "widgets_title_once"}),
			ChangeTable("widgets", {exclusionConstraintsIfNotExists: [{expression: "sku WITH =", options: {name: "widgets_sku_once"}}]}),
			ChangeTable("widgets", {exclusionConstraintsIfNotExists: [{expression: "sku WITH =", options: {name: "widgets_sku_once"}}]})
		], [
			ChangeTable("widgets", {removeExclusionConstraintsIfExists: [{expression: "sku WITH =", options: {name: "widgets_sku_once"}}]}),
			ChangeTable("widgets", {removeExclusionConstraintsIfExists: [{expression: "sku WITH =", options: {name: "widgets_sku_once"}}]}),
			RemoveExclusionConstraintIfExists("widgets", "title WITH =", {name: "widgets_title_once"}),
			RemoveExclusionConstraintIfExists("widgets", "title WITH =", {name: "widgets_title_once"})
		])
	];
}

@:railsMigration({timestamp: "20260902000035", className: "EnumTypes", version: "7.1"})
class EnumTypes extends Migration {
	static final operations:Array<MigrationOperation> = [
		CreateEnum("widget_state", ["draft", "live"]),
		Reversible([
			AddEnumValue("widget_state", "paused", {before: "live", ifNotExists: true}),
			RenameEnumValue("widget_state", "live", "public"),
			RenameEnum("widget_state", "part_state")
		], [RenameEnum("part_state", "widget_state")])
	];
}

@:railsMigration({timestamp: "20260902000036", className: "DatabaseSchemas", version: "7.1"})
class DatabaseSchemas extends Migration {
	static final operations:Array<MigrationOperation> = [
		CreateSchema("reporting", {ifNotExists: true}),
		Reversible([RenameSchema("reporting", "reports")], [RenameSchema("reports", "reporting")])
	];
}

@:railsMigration({timestamp: "20260902000037", className: "Comments", version: "7.1"})
class Comments extends Migration {
	static final operations:Array<MigrationOperation> = [
		CreateTable("remarks",
			{
				comment: "All remarks",
				columns: [
					Column("body", StringColumn({comment: "What it's about"})),
					Index(["body"], {comment: "For search"})
				]
			}),
		ChangeTableComment("widgets", NullComment, StringComment("Parts we sell")),
		ChangeColumnComment("widgets", "title", NullComment, StringComment("Shown to buyers"))
	];
}

@:railsMigration({timestamp: "20260902000038", className: "BulkChangeTable", version: "7.1"})
class BulkChangeTable extends Migration {
	static final operations:Array<MigrationOperation> = [
		ChangeTable("widgets", {
			bulk: true,
			columns: [
				Column("color", StringColumn({nullable: false, defaultValue: "red"})),
				Column("weight", IntegerColumn({})),
				Index(["color"], {name: "widgets_color"})
			],
			changeDefaults: [{name: "priority", from: NullDefault, to: IntDefault(1)}],
			removeColumns: [{columns: ["price"], column: DecimalColumn({precision: 10, scale: 2})}]
		})
	];
}

@:railsMigration({timestamp: "20260902000039", className: "GuardedTableIndexes", version: "7.1"})
class GuardedTableIndexes extends Migration {
	static final operations:Array<MigrationOperation> = [
		Reversible([
			ChangeTable("widgets", {columns: [Index(["title"], {name: "widgets_title", ifNotExists: true})]}),
			ChangeTable("widgets", {columns: [Index(["title"], {name: "widgets_title", ifNotExists: true})]}),
			ChangeTable("widgets", {removeIndexes: [{columns: ["sku"], name: "index_widgets_on_sku", ifExists: true}]}),
			ChangeTable("widgets", {removeIndexes: [{columns: ["sku"], name: "index_widgets_on_sku", ifExists: true}]})
		], [
			AddIndex("widgets", "sku", {name: "index_widgets_on_sku"}),
			RemoveIndexByName("widgets", "widgets_title")
		])
	];
}

@:railsMigration({timestamp: "20260902000040", className: "Timestamps", version: "7.1"})
class Timestamps extends Migration {
	static final operations:Array<MigrationOperation> = [
		AddTimestamps("accounts", {nullable: true}),
		AddTimestampsIfNotExists("widgets", {nullable: true, precision: 3}),
		// Both columns exist now, so this does nothing on each database.
		AddTimestampsIfNotExists("widgets", {}),
		RemoveTimestamps("accounts", {nullable: true})
	];
}

@:railsMigration({timestamp: "20260902000041", className: "RemoveColumnsTyped", version: "7.1"})
class RemoveColumnsTyped extends Migration {
	static final operations:Array<MigrationOperation> = [
		RemoveColumnWithType("accounts", "code", StringColumn({limit: 20})),
		RemoveColumnsWithType("widgets", ["brand"], StringColumn({limit: 40})),
		RemoveColumnIfExistsWithType("accounts", "notes", TextColumn({}))
	];
}

@:railsMigration({timestamp: "20260902000042", className: "AddColumnDdl", version: "7.1"})
class AddColumnDdl extends Migration {
	static final operations:Array<MigrationOperation> = [AddColumnWithDdl("accounts", "flag", BooleanColumn({}), {algorithm: DdlInstant})];
}

@:railsMigration({timestamp: "20260902000043", className: "ChangeColumnDdl", version: "7.1"})
class ChangeColumnDdl extends Migration {
	static final operations:Array<MigrationOperation> = [
		Reversible([
			ChangeColumnWithDdl("accounts", "code", StringColumn({limit: 30}), {algorithm: DdlInplace, lock: None})
		], [
			ChangeColumnWithDdl("accounts", "code", StringColumn({limit: 20}), {algorithm: DdlCopy})
		])
	];
}

@:railsMigration({timestamp: "20260902000044", className: "RenameColumnDdl", version: "7.1"})
class RenameColumnDdl extends Migration {
	static final operations:Array<MigrationOperation> = [
		Reversible([RenameColumnWithDdl("accounts", "code", "short_code", {algorithm: DdlInplace})],
			[RenameColumnWithDdl("accounts", "short_code", "code", {algorithm: DdlInplace})])
	];
}

@:railsMigration({timestamp: "20260902000045", className: "RemoveColumnDdl", version: "7.1"})
class RemoveColumnDdl extends Migration {
	static final operations:Array<MigrationOperation> = [
		RemoveColumnWithDdl("accounts", "code", StringColumn({limit: 20}), {algorithm: DdlInplace, lock: None})
	];
}

@:railsMigration({timestamp: "20260902000046", className: "RemoveIndexDdl", version: "7.1"})
class RemoveIndexDdl extends Migration {
	static final operations:Array<MigrationOperation> = [RemoveIndexWithDdl("widgets", "sku", {algorithm: DdlInplace, lock: None})];
}

@:railsMigration({timestamp: "20260902000047", className: "IndexVisibility", version: "7.1"})
class IndexVisibility extends Migration {
	static final operations:Array<MigrationOperation> = [
		Reversible([DisableIndex("widgets", "index_widgets_on_sku")], [EnableIndex("widgets", "index_widgets_on_sku")])
	];
}

@:railsMigration({timestamp: "20260902000048", className: "DataChanges", version: "7.1"})
class DataChanges extends Migration {
	static final operations:Array<MigrationOperation> = [
		DataMigration("UPDATE widgets SET sku = 'none' WHERE sku IS NULL", "UPDATE widgets SET sku = NULL WHERE sku = 'none'")
	];
}

@:railsMigration({timestamp: "20260902000049", className: "FailsPartWay", version: "7.1"})
class FailsPartWay extends Migration {
	static final operations:Array<MigrationOperation> = [
		AddColumn("accounts", "kept", StringColumn({})),
		AddColumn("no_such_table", "never", StringColumn({}))
	];
}

@:railsMigration({timestamp: "20260902000050", className: "IrreversibleChange", version: "7.1"})
class IrreversibleChange extends Migration {
	static final operations:Array<MigrationOperation> = [
		Reversible([RemoveColumn("accounts", "code")], [Irreversible("the codes are gone")])
	];
}

@:railsMigration({timestamp: "20260902000051", className: "ConstraintRemoval", version: "7.1"})
class ConstraintRemoval extends Migration {
	static final operations:Array<MigrationOperation> = [
		Reversible([
			AddCheckConstraint("widgets", "priority >= 0", {name: "widgets_priority_positive"}),
			RemoveConstraint("widgets", "widgets_priority_positive")
		], [])
	];
}

@:railsMigration({timestamp: "20260902000052", className: "ChangeColumnToText", version: "7.1"})
class ChangeColumnToText extends Migration {
	static final operations:Array<MigrationOperation> = [
		Reversible([ChangeColumn("widgets", "title", TextColumn({nullable: false}))], [
			ChangeColumn("widgets", "title", StringColumn({nullable: false, defaultValue: "untitled"}))
		])
	];
}

@:railsMigration({timestamp: "20260902000053", className: "SqlDefaults", version: "7.1"})
class SqlDefaults extends Migration {
	static final operations:Array<MigrationOperation> = [
		AddColumn("accounts", "joined_on", DateColumn({})),
		ExecuteSql("ALTER TABLE accounts ALTER COLUMN joined_on SET DEFAULT (CURRENT_DATE)", "ALTER TABLE accounts ALTER COLUMN joined_on DROP DEFAULT")
	];
}

@:railsMigration({
	timestamp: "20260902000054",
	className: "ModelTable",
	version: "7.1",
	models: ["Invoice"]
})
class ModelTable extends Migration {}

@:railsMigration({
	timestamp: "20260902000055",
	className: "ModelTableJson",
	version: "7.1",
	models: ["Document"]
})
class ModelTableJson extends Migration {}

@:railsMigration({timestamp: "20260902000056", className: "JsonDefaultChanges", version: "7.1"})
class JsonDefaultChanges extends Migration {
	static final operations:Array<MigrationOperation> = [
		AddColumn("accounts", "settings", JsonColumn({})),
		ChangeDefault("accounts", "settings", NullDefault, JsonDefault("{}")),
		ChangeDefault("accounts", "settings", JsonDefault("{}"), JsonDefault("{\"tags\": [\"it's\"]}")),
		AddColumn("accounts", "state", JsonColumn({})),
		ChangeTable("accounts", {
			changeDefaults: [{name: "state", from: NullDefault, to: JsonDefault("\"draft\"")}]
		})
	];
}

@:railsMigration({timestamp: "20260902000057", className: "SqlColumnDefaults", version: "7.1"})
class SqlColumnDefaults extends Migration {
	static final operations:Array<MigrationOperation> = [
		CreateTable("visits", {
			columns: [
				Column("seen_at", DateTimeColumn({nullable: false, defaultSql: CurrentTimestamp})),
				Column("seen_on", DateColumn({defaultSql: CurrentDate}))
			]
		})
	];
}

@:railsMigration({timestamp: "20260902000058", className: "SqlDefaultChanges", version: "7.1"})
class SqlDefaultChanges extends Migration {
	static final operations:Array<MigrationOperation> = [
		AddColumn("accounts", "joined_on", DateColumn({})),
		AddColumn("accounts", "seen_at", DateTimeColumn({})),
		ChangeDefault("accounts", "joined_on", NullDefault, SqlDefault(CurrentDate)),
		ChangeTable("accounts", {
			changeDefaults: [{name: "seen_at", from: NullDefault, to: SqlDefault(CurrentTimestamp)}]
		})
	];
}

// SQLite cannot add a column with this default to a table that exists.

@:railsMigration({timestamp: "20260902000059", className: "SqlDefaultAddColumn", version: "7.1"})
class SqlDefaultAddColumn extends Migration {
	static final operations:Array<MigrationOperation> = [
		AddColumn("accounts", "joined_on", DateColumn({nullable: false, defaultSql: CurrentDate}))
	];
}
