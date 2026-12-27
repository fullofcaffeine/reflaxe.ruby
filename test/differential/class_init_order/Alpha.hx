class Alpha {
	public static var v = J.n("Alpha.v (Zed.k=" + Zed.k + ")", 1);

	static function __init__() {
		Sys.println("Alpha.init v=" + v + " Zed.k=" + Zed.k);
		v = 100;
	}
}
