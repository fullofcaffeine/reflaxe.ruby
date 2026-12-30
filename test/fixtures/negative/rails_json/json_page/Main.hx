import rails.macros.ControllerDsl.jsonPage;

@:railsModel("books")
class Book extends rails.active_record.Base<Book> {
	@:railsColumn
	public var title:String;
}

typedef BookJson = {title:String};
typedef WrongName = {titel:String};

class Main {
	static function main() {
		var books = Book.order(Book.f.title.asc());
		var options = {page: "2", perPage: 10};
		trace(jsonPage(books.toArray(), BookJson, options));
		trace(jsonPage(books, WrongName, options));
		trace(jsonPage(books, BookJson, {page: "2", perPage: "10"}));
		var page = jsonPage(books, BookJson, options);
		trace(page.items[0].passwordDigest);
	}
}
