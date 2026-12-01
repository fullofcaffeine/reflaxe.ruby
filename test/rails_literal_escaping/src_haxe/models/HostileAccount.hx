package models;

// Hostile literals in a model validation regex.
//
// A `@:validates` format regex is emitted as a Ruby `/.../` literal in the
// model class body. Ruby interpolates `#{...}` and `#@ivar` inside regex
// literals too, so an unescaped pattern here would run a shell command when
// Rails loads the model. The smoke test loads the generated model against a
// recording stub and checks that the recorded regex has the Haxe meaning: it
// must match the literal text below and no shell command may start.
@:railsModel("hostile_accounts")
class HostileAccount extends rails.active_record.Base<HostileAccount> {
	@:railsColumn({primaryKey: true, dbType: "bigint"})
	public var id:Int;

	@:railsColumn
	public var handle:String;

	@:validates({format: {with: ~/^[a-z]+#{`echo PWNED_MODEL`}#@secret$/}})
	public var handleValidation:rails.ActiveRecord.Validation<String>;
}
