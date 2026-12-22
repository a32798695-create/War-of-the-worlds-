class_name UiHeader
extends HBoxContainer
## The top of a page: a button that leads back, and the name of the page.


static func make(title: String, on_back: Callable) -> UiHeader:
	var header := UiHeader.new()
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_theme_constant_override(&"separation", UiStyle.space(&"l"))
	# The circle, not the area around it, stands at the edge of the page.
	header.add_child(UiSignButton.make(&"back", "Back", on_back, Vector2(UiSignButton.RADIUS * 2.0 + 6.0, 150.0)))
	header.add_child(UiStyle.text(title, &"UiHeading"))
	return header
