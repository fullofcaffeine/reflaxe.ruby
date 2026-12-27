package reflaxe.ruby.macros;

#if macro
/**
	The HTML attributes that an editor offers for a tag of HHX markup.

	The list is only for completion. Any other attribute name also compiles,
	because HTML gets new ones and a page can have its own `data-` names. The
	attributes that a Rails tag reads itself, such as `url` of `<link_to>`, are
	not here: `RailsInlineMarkup` records them while it lowers the tag, so they
	cannot differ from what the tag accepts.

	Event handlers such as `onclick` are left out on purpose. The Haxe client
	code listens with `addEventListener`.
**/
class RailsMarkupAttributes {
	/** The attributes of every element. The `data-turbo` ones are read by Hotwire Turbo. **/
	static final GLOBAL = words("id class title hidden style lang dir tabindex role draggable contenteditable autofocus inert translate
		aria-label aria-labelledby aria-describedby aria-hidden aria-live aria-current aria-expanded aria-controls aria-invalid
		data-controller data-action data-turbo data-turbo-frame data-turbo-action data-turbo-permanent data-turbo-track");

	static final LINK = words("href target rel download hreflang referrerpolicy data-turbo-method data-turbo-confirm data-turbo-stream data-turbo-prefetch");
	static final BUTTON = words("type name value disabled form formaction formmethod popovertarget data-turbo-confirm data-turbo-submits-with");
	static final INPUT = words("type name value placeholder required disabled readonly autocomplete checked min max step minlength maxlength
		pattern size multiple accept inputmode list form");
	static final MEDIA = words("src controls autoplay loop muted preload crossorigin");

	static final BY_ELEMENT:Map<String, Array<String>> = [
		"a" => LINK,
		"button" => BUTTON,
		"input" => INPUT,
		"audio" => MEDIA,
		"video" => MEDIA.concat(words("poster width height playsinline")),
		"img" => words("src alt width height loading decoding srcset sizes fetchpriority crossorigin"),
		"source" => words("src type srcset sizes media width height"),
		"form" => words("action method enctype target novalidate autocomplete accept-charset data-turbo-confirm data-turbo-stream"),
		"label" => ["for"],
		"output" => words("for name form"),
		"textarea" => words("name rows cols placeholder required disabled readonly minlength maxlength wrap autocomplete form"),
		"select" => words("name required disabled multiple size autocomplete form"),
		"option" => words("value selected disabled label"),
		"optgroup" => words("label disabled"),
		"fieldset" => words("name disabled form"),
		"link" => words("href rel type media sizes as crossorigin integrity"),
		"script" => words("src type async defer nomodule nonce crossorigin integrity"),
		"style" => words("media nonce"),
		"meta" => words("name content charset property http-equiv"),
		"html" => ["xmlns"],
		"iframe" => words("src srcdoc name width height loading allow allowfullscreen sandbox referrerpolicy"),
		"td" => words("colspan rowspan headers"),
		"th" => words("colspan rowspan headers scope abbr"),
		"col" => ["span"],
		"colgroup" => ["span"],
		"ol" => words("start reversed type"),
		"li" => ["value"],
		"time" => ["datetime"],
		"data" => ["value"],
		"details" => words("open name"),
		"dialog" => ["open"],
		"progress" => words("value max"),
		"meter" => words("value min max low high optimum"),
		"blockquote" => ["cite"],
		"q" => ["cite"],
		"svg" => words("viewBox xmlns width height fill stroke stroke-width preserveAspectRatio"),
		"path" => words("d fill stroke stroke-width stroke-linecap stroke-linejoin fill-rule"),
		"turbo-frame" => words("src loading target disabled"),
	];

	/** The element that a Rails tag prints, when its name does not say it. **/
	static final PRINTED:Map<String, String> = [
		"link_to" => "a",
		"mail_to" => "a",
		"phone_to" => "a",
		"sms_to" => "a",
		"button_to" => "button",
		"button_tag" => "button",
		"submit" => "input",
		"submit_tag" => "input",
		"form_with" => "form",
		"field_label" => "label",
		"image_tag" => "img",
		"picture_tag" => "img",
		"audio_tag" => "audio",
		"video_tag" => "video",
		"text_area" => "textarea",
		"text_area_tag" => "textarea",
		"time_tag" => "time",
		"turbo_frame" => "turbo-frame",
		"javascript_include_tag" => "script",
		"javascript_tag" => "script",
		"stylesheet_link_tag" => "link",
		"preload_link_tag" => "link",
		"favicon_link_tag" => "link",
		"auto_discovery_link_tag" => "link",
	];

	/** What Rails prints itself for its tags, such as `href` from the `url` of `<link_to>`. **/
	static final WRITTEN_BY_RAILS = words("href action datetime");

	/** The attribute names for `tag`, the most specific ones first. **/
	public static function of(tag:String):Array<String> {
		var element = PRINTED.get(tag) ?? (~/_field(_tag)?$|^(check_box|radio_button)(_tag)?$/.match(tag) ? "input" : tag);
		var own = BY_ELEMENT.get(element) ?? [];
		if (element != tag) {
			own = own.filter(name -> !WRITTEN_BY_RAILS.contains(name) && !(name == "type" && element == "input"));
		}
		return own.concat(GLOBAL);
	}

	static function words(text:String):Array<String> {
		return ~/\s+/g.split(text);
	}
}
#end
