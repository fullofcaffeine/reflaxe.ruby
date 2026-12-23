package migrations;

import rails.migration.Migration;
import rails.migration.MigrationOperation;
import rails.migration.MigrationOperation.CreateTableItem;

@:railsMigration({timestamp: "20260101000061", className: "DuplicateKeyCreateTables", models: []})
class DuplicateKeyCreateTables extends Migration {
	public static final operations:Array<MigrationOperation> = [
		CreateTable("users", {columns: [Column("name", StringColumn({nullable: false}))], timestamps: true}),
		CreateTable("todos", {columns: [Reference("user", {nullable: false, foreignKey: true})], timestamps: true})
	];
}
