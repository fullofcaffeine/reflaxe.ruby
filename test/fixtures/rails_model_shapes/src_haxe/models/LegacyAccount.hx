package models;

// A model that Rails owns. RailsHx writes no file for it.
@:native("LegacyAccount")
@:railsModel("legacy_accounts")
extern class LegacyAccount extends rails.active_record.Base<LegacyAccount> {}
