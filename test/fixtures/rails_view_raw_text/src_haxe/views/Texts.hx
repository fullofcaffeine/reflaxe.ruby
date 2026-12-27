package views;

/** Texts with each sequence that ERB or HTML reads as more than text. The oracle prints them. **/
class Texts {
	public static inline final TAG = "var a = \"<%= boom %>\";";
	public static inline final TWO_TAGS = "<% boom %>\n<%# note -%>\n  <%- boom -%>\nend";
	public static inline final OPEN = "x <% boom";
	public static inline final OPEN_TWICE = "<% <% <%= <%%";
	public static inline final CLOSE = "boom %> -%> =%>";
	public static inline final LITERAL = "<%% boom %> <%%= boom %%>";
	public static inline final SHORT = "<%> <%%> <%=%> <%-%> <%%>";
	public static inline final MIXED = "<% a <% b %> c %> <%= d";
	public static inline final ENTITY = "a &lt;% b && c <!-- d -->";
	public static inline final LESS = "if (a <";
	public static inline final PERCENT = "%= boom %>";
	public static inline final QUOTES = "'\\' \\\\ #{boom} \"";
}
