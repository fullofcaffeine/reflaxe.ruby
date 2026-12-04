import views.ComponentCardView;
import views.ComponentShellView;

class Main {
	public static function main():Void {
		// The imports compile both views into ERB. A template class has no
		// Ruby constant, so runtime code does not name it.
		Sys.println("components");
	}
}
