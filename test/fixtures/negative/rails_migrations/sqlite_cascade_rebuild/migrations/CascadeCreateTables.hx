package migrations;

import rails.migration.Migration;
import rails.migration.MigrationOperation;
import rails.migration.MigrationOperation.CreateTableItem;

@:railsMigration({timestamp: "20260101000091", className: "CascadeCreateTables", models: []})
class CascadeCreateTables extends Migration {
	public static final operations:Array<MigrationOperation> = [
		CreateTable("users", {columns: [Column("name", StringColumn({}))]}),
		CreateTable("todos", {columns: [Reference("user", {foreignKey: true, foreignKeyOnDelete: Cascade})]}),
		CreateTable("comments", {columns: [Reference("user", {foreignKey: true, foreignKeyOnDelete: Nullify})]}),
		CreateTable("projects", {columns: [Column("name", StringColumn({}))]}),
		CreateTable("tasks", {columns: [Reference("project", {foreignKey: true, foreignKeyOnDelete: Restrict})]})
	];
}
