package migrations;

import rails.migration.Migration;
import rails.migration.MigrationOperation;
import rails.migration.MigrationOperation.CreateTableItem;

// Demonstrates production snapshot migration operations. The migration owns
// explicit historical operations instead of deriving from mutable model
// metadata, which keeps old migrations stable as models evolve.
@:railsMigration({
	timestamp: "20260101000014",
	className: "SnapshotOperationsMigration",
	version: "8.1",
	disableDdlTransaction: true,
	models: []
})
class SnapshotOperationsMigration extends Migration {
	public static final operations:Array<MigrationOperation> = [
		Reversible([EnableExtension("pg_catalog.plpgsql")], [DisableExtension("pg_catalog.plpgsql")]),
		Reversible([
			CreateSchema("reporting", {
				ifNotExists: true
			}),
			RenameSchema("reporting", "analytics")
		], [
			RenameSchema("analytics", "reporting"),
			DropSchema("reporting", {ifExists: true})
		]),
		Reversible([
			CreateEnum("audit_status", ["pending", "reviewed"]),
			AddEnumValue("audit_status", "archived", {ifNotExists: true, after: "reviewed"}),
			RenameEnumValue("audit_status", "reviewed", "approved"),
			RenameEnum("audit_status", "audit_state")
		], [
			RenameEnum("audit_state", "audit_status"),
			RenameEnumValue("audit_status", "approved", "reviewed"),
			DropEnum("audit_status", ["pending", "reviewed"], {
				ifExists: true
			})
		]),
		CreateTable("audit_events", {
			ifNotExists: true,
			columns: [
				Column("title", StringColumn({nullable: false, limit: 120})),
				Column("amount", DecimalColumn({precision: 10, scale: 2, comment: "Audited amount"})),
				Column("reported_on", DateColumn({comment: "Report date"})),
				Column("reviewed_at", DateTimeColumn({precision: 6})),
				Column("review_time", TimeColumn({precision: 3})),
				Column("payload", JsonColumn({})),
				Column("metadata", JsonbColumn({nullable: false, defaultValue: "{}"})),
				Column("attachment", BinaryColumn({limit: 2048})),
				Reference("user", {
					nullable: false,
					type: UuidPrimaryKey,
					comment: "Actor reference",
					indexName: "index_audit_events_on_actor",
					foreignKeyToTable: "users",
					foreignKeyPrimaryKey: "id",
					foreignKeyOnDelete: Nullify,
					foreignKeyOnUpdate: Cascade,
					foreignKeyDeferrable: Immediate,
					foreignKeyValidate: false
				}),
				Index(["user_id", "title"], {
					unique: true,
					usingMethod: "btree",
					includeColumns: ["amount"],
					nullsNotDistinct: true,
					comment: "User title lookup"
				})
			],
			timestamps: true
		}),
		ChangeTable("audit_events", {
			bulk: true,
			columns: [
				Column("bulk_status", StringColumn({nullable: false, defaultValue: "pending"})),
				Reference("reviewer", {indexName: "index_audit_events_on_reviewer_id"}),
				Index(["bulk_status"], {name: "index_audit_events_on_bulk_status", ifNotExists: true, includeColumns: ["metadata"]})
			],
			foreignKeys: [
				{
					toTable: "users",
					options: {
						column: "reviewer_id",
						name: "fk_audit_events_reviewers",
						ifNotExists: true,
						validate: false
					}
				}
			],
			removeIndexes: [
				{
					columns: ["bulk_status"],
					name: "index_audit_events_on_bulk_status",
					ifExists: true,
					algorithm: DdlInplace,
					lock: None
				},
				{columns: ["user_id", "title"], algorithm: DdlCopy, lock: Shared}
			]
		}),
		Reversible([
			ChangeTable("audit_events", {
				removeForeignKeys: [{toTable: "users", column: "reviewer_id"}],
				removeReferences: [{name: "reviewer", options: {indexName: "index_audit_events_on_reviewer_id"}}]
			})
		], [
			ChangeTable("audit_events", {
				columns: [Reference("reviewer", {indexName: "index_audit_events_on_reviewer_id"})],
				foreignKeys: [
					{toTable: "users", options: {column: "reviewer_id", name: "fk_audit_events_reviewers", validate: false}}
				]
			})
		]),
		CreateTable("audit_rollups", {
			id: false,
			primaryKeys: ["account_id", "reported_on"],
			temporary: true,
			columns: [
				Column("account_id", IntegerColumn({nullable: false})),
				Column("reported_on", DateColumn({nullable: false}))
			]
		}),
		ChangeTable("audit_rollups",
			{
				columns: [Column("stale_count", IntegerColumn({nullable: false, defaultValue: 0}))],
				removeColumns: [
					{columns: ["stale_count"], column: IntegerColumn({nullable: false, defaultValue: 0})}
				]
			}),
		ChangeTable("audit_rollups", {timestamps: {nullable: false, precision: 6}}),
		ChangeTable("audit_rollups", {removeTimestamps: {nullable: false, precision: 6}}),
		CreateTable("legacy_batches", {
			primaryKey: "batch_code",
			comment: "Legacy batch imports",
			columns: [
				Column("batch_code", StringColumn({nullable: false, limit: 36})),
				Column("payload", JsonColumn({}))
			]
		}),
		CreateTable("uuid_events",
			{
				idType: UuidPrimaryKey,
				primaryKey: "uuid",
				columns: [Column("payload", JsonColumn({}))]
			}),
		Reversible([AddTimestampsIfNotExists("audit_events", {nullable: false, precision: 6})],
			[RemoveTimestamps("audit_events", {nullable: false, precision: 6})]),
		Reversible([
			CreateJoinTable("audit_events", "users", {
				tableName: "audit_events_users",
				nullable: false,
				type: UuidPrimaryKey,
				index: false,
				ifNotExists: true
			})
		],
			[
				DropJoinTable("audit_events", "users", {tableName: "audit_events_users", ifExists: true})
			]),
		AddReferenceIfNotExists("audit_events", "account", {type: StringPrimaryKey, comment: "Account reference", indexUnique: true}),
		ValidateForeignKey("audit_events", "users"),
		AddColumnIfNotExists("audit_events", "archived", BooleanColumn({nullable: false, defaultValue: false})),
		AddColumnWithDdl("audit_events", "online_code", StringColumn({limit: 12}), {algorithm: DdlInstant, lock: None}),
		RemoveColumnWithDdl("audit_events", "online_code", StringColumn({limit: 12}), {algorithm: DdlInplace, lock: Shared}),
		AddColumnIfNotExistsWithDdl("audit_events", "online_flag", BooleanColumn({nullable: false, defaultValue: false}),
			{algorithm: DdlDefault, lock: Default}),
		RemoveColumnIfExistsWithDdl("audit_events", "online_flag", BooleanColumn({nullable: false, defaultValue: false}),
			{algorithm: DdlCopy, lock: Exclusive}),
		AddColumnIfNotExists("audit_events", "retired_flag", BooleanColumn({nullable: false, defaultValue: false})),
		RemoveColumnWithType("audit_events", "retired_flag", BooleanColumn({nullable: false, defaultValue: false})),
		AddColumnIfNotExists("audit_events", "obsolete_code", StringColumn({limit: 24})),
		RemoveColumnIfExistsWithType("audit_events", "obsolete_code", StringColumn({limit: 24})),
		AddColumnIfNotExists("audit_events", "old_score", IntegerColumn({nullable: false, defaultValue: 0})),
		AddColumnIfNotExists("audit_events", "old_rank", IntegerColumn({nullable: false, defaultValue: 0})),
		RemoveColumnsWithType("audit_events", ["old_score", "old_rank"], IntegerColumn({nullable: false, defaultValue: 0})),
		AddColumnIfNotExists("audit_events", "legacy_code", StringColumn({})),
		AddColumnIfNotExists("audit_events", "legacy_notes", TextColumn({})),
		Reversible([RemoveColumns("audit_events", ["legacy_code", "legacy_notes"])], [
			AddColumnIfNotExists("audit_events", "legacy_code", StringColumn({})),
			AddColumnIfNotExists("audit_events", "legacy_notes", TextColumn({}))
		]),
		AddCompositeIndex("audit_events", ["account_id", "title"], {
			lengths: [{column: "title", length: 80}],
			opclasses: [{column: "title", opclass: "text_pattern_ops"}],
			orders: [{column: "title", direction: Desc}, {column: "account_id", direction: Asc}],
			includeColumns: ["amount"],
			comment: "Account title lookup"
		}),
		AddIndex("audit_events", "title",
			{
				name: "index_audit_events_on_title_fulltext",
				indexType: "fulltext",
				indexAlgorithm: Inplace,
				indexLock: Shared
			}),
		AddIndex("audit_events", "reported_on", {name: "index_audit_events_on_reported_on_concurrently", indexAlgorithm: Concurrently}),
		RemoveIndexWithDdl("audit_events", "reported_on", {algorithm: DdlInplace, lock: None}),
		RemoveIndexIfExistsWithDdl("audit_events", "reported_on", {algorithm: DdlCopy, lock: Shared}),
		Reversible([
			RemoveIndexByNameWithDdl("audit_events", "index_audit_events_on_title_fulltext", {algorithm: DdlDefault, lock: Default}),
			RemoveIndexByNameIfExistsWithDdl("audit_events", "index_audit_events_on_title_fulltext", {algorithm: DdlInstant, lock: Exclusive})
		],
			[
				AddIndex("audit_events", "title",
					{
						name: "index_audit_events_on_title_fulltext",
						indexType: "fulltext",
						indexAlgorithm: Inplace,
						indexLock: Shared
					})
			]),
		RemoveCompositeIndexWithDdl("audit_events", ["account_id", "title"], {algorithm: DdlInplace, lock: None}),
		RemoveCompositeIndexIfExistsWithDdl("audit_events", ["account_id", "title"], {algorithm: DdlCopy, lock: Shared}),
		Reversible([DisableIndex("audit_events", "index_audit_events_on_account_id_and_title")],
			[EnableIndex("audit_events", "index_audit_events_on_account_id_and_title")]),
		Reversible([
			AddUniqueConstraintIfNotExists("audit_events", ["account_id", "title"], {
				name: "unique_audit_events_account_title_guarded"
			})
		], [
			RemoveUniqueConstraintIfExists("audit_events", ["account_id", "title"], {name: "unique_audit_events_account_title_guarded"})
		]),
		Reversible([
			AddUniqueConstraint("audit_events", ["account_id", "title"],
				{name: "unique_audit_events_account_title", deferrable: Deferred, nullsNotDistinct: true})
		], [
			RemoveUniqueConstraint("audit_events", ["account_id", "title"], {name: "unique_audit_events_account_title"})
		]),
		Reversible([
			AddUniqueConstraintUsingIndex("audit_events", "index_audit_events_on_account_id_and_title",
				{name: "unique_audit_events_account_title_from_index", deferrable: Immediate})
		], [
			RemoveUniqueConstraint("audit_events", ["account_id", "title"], {name: "unique_audit_events_account_title_from_index"})
		]),
		Reversible([
			RenameColumnWithDdl("audit_events", "amount", "reviewed_amount", {algorithm: DdlInplace, lock: None})
		], [
			RenameColumnWithDdl("audit_events", "reviewed_amount", "amount", {algorithm: DdlCopy, lock: Shared})
		]),
		Reversible([
			ChangeTable("audit_events", {
				uniqueConstraints: [
					{columns: ["bulk_status"], options: {name: "unique_audit_events_bulk_status", nullsNotDistinct: true}}
				]
			})
		], [
			ChangeTable("audit_events", {
				removeUniqueConstraints: [{columns: ["bulk_status"], options: {name: "unique_audit_events_bulk_status"}}]
			})
		]),
		Reversible([
			ChangeTable("audit_events", {
				uniqueConstraintsIfNotExists: [
					{columns: ["bulk_status"], options: {name: "unique_audit_events_guarded_bulk_status"}}
				]
			})
		], [
			ChangeTable("audit_events", {
				removeUniqueConstraintsIfExists: [
					{columns: ["bulk_status"], options: {name: "unique_audit_events_guarded_bulk_status"}}
				]
			})
		]),
		Reversible([
			AddExclusionConstraintIfNotExists("audit_events", "account_id WITH =", {name: "audit_events_account_guarded_exclusion", usingMethod: "gist"})
		], [
			RemoveExclusionConstraintIfExists("audit_events", "account_id WITH =", {name: "audit_events_account_guarded_exclusion", usingMethod: "gist"})
		]),
		Reversible([
			AddExclusionConstraint("audit_events", "daterange(reported_on, reviewed_at::date) WITH &&",
				{name: "audit_events_reported_review_overlap", usingMethod: "gist", where: "reported_on IS NOT NULL"})
		], [
			RemoveExclusionConstraint("audit_events", "daterange(reported_on, reviewed_at::date) WITH &&",
				{name: "audit_events_reported_review_overlap", usingMethod: "gist", where: "reported_on IS NOT NULL"})
		]),
		Reversible([
			ChangeTable("audit_events", {
				exclusionConstraints: [
					{
						expression: "account_id WITH =, daterange(reported_on, reviewed_at::date) WITH &&",
						options: {name: "audit_events_account_reported_review_overlap", usingMethod: "gist", deferrable: Immediate}
					}
				]
			})
		], [
			ChangeTable("audit_events", {
				removeExclusionConstraints: [
					{
						expression: "account_id WITH =, daterange(reported_on, reviewed_at::date) WITH &&",
						options: {name: "audit_events_account_reported_review_overlap", usingMethod: "gist", deferrable: Immediate}
					}
				]
			})
		]),
		Reversible([
			ChangeTable("audit_events", {
				exclusionConstraintsIfNotExists: [
					{expression: "account_id WITH =", options: {name: "audit_events_guarded_account_exclusion", usingMethod: "gist"}}
				]
			})
		],
			[
				ChangeTable("audit_events",
					{
						removeExclusionConstraintsIfExists: [
							{expression: "account_id WITH =", options: {name: "audit_events_guarded_account_exclusion", usingMethod: "gist"}}
						]
					})
			]),
		ChangeNull("audit_events", "title", false),
		ChangeNullWithDefault("audit_events", "reported_on", false, StringDefault("2026-01-01")),
		ChangeDefault("audit_events", "archived", BoolDefault(false), BoolDefault(true)),
		Reversible([
			ChangeColumnWithDdl("audit_events", "title", StringColumn({
				nullable: false,
				limit: 128
			}), {algorithm: DdlInplace, lock: Shared})
		], [
			ChangeColumnWithDdl("audit_events", "title", StringColumn({nullable: false, limit: 120}), {algorithm: DdlCopy, lock: Exclusive})
		]),
		Reversible([
			ChangeTable("audit_events", {
				changeColumns: [{name: "metadata", column: JsonbColumn({nullable: false, defaultValue: "{}"})}],
				changeDefaults: [{name: "title", from: StringDefault("untitled"), to: StringDefault("pending")}],
				changeNulls: [{name: "title", nullable: false, defaultValue: StringDefault("pending")}]
			})
		], [
			ChangeTable("audit_events", {
				changeColumns: [{name: "metadata", column: JsonColumn({})}],
				changeDefaults: [{name: "title", from: StringDefault("pending"), to: StringDefault("untitled")}],
				changeNulls: [{name: "title", nullable: true}]
			})
		]),
		Reversible([
			ChangeTable("audit_events", {
				renameColumns: [{from: "title", to: "amount"}],
				renameIndexes: [
					{from: "index_audit_events_on_account_id_and_title", to: "index_audit_events_title_by_account"}
				]
			})
		],
			[
				ChangeTable("audit_events",
					{
						renameColumns: [{from: "amount", to: "title"}],
						renameIndexes: [
							{from: "index_audit_events_title_by_account", to: "index_audit_events_on_account_id_and_title"}
						]
					})
			]),
		ChangeColumnComment("audit_events", "amount", StringComment("Audited amount"), StringComment("Reviewed amount")),
		ChangeTableComment("audit_events", NullComment, StringComment("Audit event records")),
		AddCheckConstraint("audit_events", "amount >= 0", {
			name: "amount_non_negative"
		}),
		ValidateConstraint("audit_events", "amount_non_negative"),
		ChangeTable("audit_events", {
			validateCheckConstraints: ["amount_non_negative"],
			validateConstraints: ["amount_non_negative"]
		}),
		Reversible([
			ChangeTable("audit_events", {
				checkConstraints: [
					{expression: "amount <= 1000000", options: {name: "amount_reasonable", validate: false}}
				]
			})
		],
			[
				ChangeTable("audit_events",
					{
						removeCheckConstraints: [{name: "amount_reasonable", ifExists: true}]
					})
			]),
		AddCheckConstraint("audit_events", "amount < 2000000", {name: "amount_generic_limit"}),
		Reversible([RemoveConstraint("audit_events", "amount_generic_limit")],
			[
				AddCheckConstraint("audit_events", "amount < 2000000", {name: "amount_generic_limit"})
			]),
		ExecuteSql("UPDATE audit_events SET title = 'untitled' WHERE title IS NULL", "UPDATE audit_events SET title = NULL WHERE title = 'untitled'"),
		DataMigration("UPDATE audit_events SET amount = 0 WHERE amount IS NULL", "UPDATE audit_events SET amount = NULL WHERE amount = 0"),
		Reversible([
			RenameColumn("audit_events", "title", "headline"),
			RenameTable("audit_events", "audit_entries"),
			RemoveColumnIfExists("audit_entries", "archived"),
			RemoveCheckConstraint("audit_entries", "amount_non_negative"),
			RemoveReferenceIfExists("audit_entries", "account", {})
		], [
			AddReferenceIfNotExists("audit_entries", "account", {}),
			AddColumnIfNotExists("audit_entries", "archived",
				BooleanColumn({
					nullable: false,
					defaultValue: false
				})),
			AddCheckConstraint("audit_entries", "amount >= 0", {name: "amount_non_negative"}),
			RenameTable("audit_entries", "audit_events"),
			RenameColumn("audit_events", "headline", "title")
		])
	];
}
