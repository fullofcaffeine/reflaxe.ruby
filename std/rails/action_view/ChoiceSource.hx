package rails.action_view;

import rails.active_record.Association;
import rails.active_record.Field;

/** The Rails helper that shows the choices of a form field. **/
enum ChoiceControl {
	Select;
	RadioButtons;
	CheckBoxes;
}

/**
	The choices of `<select>`, `<collection_radio_buttons>`, or
	`<collection_check_boxes>`. `TValue` is the type of the value that the form
	posts. `rails.macros.FormChoicesMacro` compares it with the type of the column.

	The compiler reads these constructors and prints a Rails form helper. There is
	no Ruby value for them.
**/
enum ChoiceSource<TValue> {
	/** Choices that the source of the view names, such as the values of an enum. **/
	Listed(choices:Array<{label:String, value:TValue}>);

	/** One choice for each row of a relation or an array. **/
	Rows<TRow, TText>(rows:Iterable<TRow>, value:RowRead<TRow, TValue>, label:RowRead<TRow, TText>);

	/** One `<optgroup>` for each group, with one choice for each row in it. **/
	Groups<TGroup, TRow, TGroupText, TText>(groups:Iterable<TGroup>, rows:RowRead<TGroup, Iterable<TRow>>, groupLabel:RowRead<TGroup, TGroupText>,
		value:RowRead<TRow, TValue>, label:RowRead<TRow, TText>);
}

/** How a choice reads its value or its label from one row. **/
enum RowRead<TRow, TValue> {
	/** `User.f.name`: Rails calls the attribute `:name`. **/
	Column(field:Field<TRow, TValue>);

	/** `Region.a.cities`: Rails calls the association `:cities`. **/
	Associated<TTarget>(association:Association<TRow, TTarget>):RowRead<TRow, Iterable<TTarget>>;

	/** `user -> user.name`: Rails calls the function with the row. **/
	Read(read:TRow->TValue);
}
