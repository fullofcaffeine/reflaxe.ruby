import rails.action_view.H;

/** Each statement gives one form helper an argument of the wrong type. **/
class Main {
	static function main() {
		H.buttonTag(42, []);
		H.submitTag(42, []);
		H.textFieldTag(42, null, []);
		H.searchFieldTag(42, null, []);
		H.emailFieldTag(42, null, []);
		H.telephoneFieldTag(42, null, []);
		H.urlFieldTag(42, null, []);
		H.numberFieldTag("quantity", "many", []);
		H.rangeFieldTag("completion", "half", []);
		H.colorFieldTag("accent", 336699, []);
		H.dateFieldTag("due_on", 20260623, []);
		H.timeFieldTag("starts_at", 930, []);
		H.datetimeFieldTag("scheduled_at", 202606230930, []);
		H.monthFieldTag("billing_month", 202606, []);
		H.weekFieldTag("billing_week", 202626, []);
		H.passwordFieldTag(42, null, []);
		H.hiddenFieldTag(42, null, []);
		H.fileFieldTag(42, []);
		H.textAreaTag(42, null, []);
		H.checkBoxTag(42, null, null, []);
		H.radioButtonTag("visibility", 42, null, []);
		H.formWith("/todos", "todo", [], [H.searchField(42, [])]);
		H.formWith("/users", "user", [], [H.emailField(42, [])]);
	}
}
