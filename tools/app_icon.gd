extends SceneTree
## Package the game's own transparent PNG for custom Windows shortcuts.
## godot --headless --path prototype -s ../tools/app_icon.gd -- ../build/Priliv.ico
const SIZES := [16, 20, 24, 32, 40, 48, 64, 96, 128, 256]


func _initialize():
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or args[0].get_extension().to_lower() != "ico":
		printerr("Expected an output path ending in .ico")
		quit(1)
		return
	var path := args[0]
	var source := Image.new()
	var error := source.load_png_from_buffer(FileAccess.get_file_as_bytes("res://art/priliv.png"))
	if error != OK or source.get_width() != source.get_height() or source.get_width() < 256:
		printerr("Expected a square app icon, at least 256 by 256 pixels")
		quit(1)
		return
	var file := FileAccess.open(path, FileAccess.WRITE)
	if not file:
		printerr("Could not open ", path)
		quit(1)
		return
	var entries: Array[PackedByteArray] = []
	var offset := 6 + 16 * SIZES.size()
	file.store_16(0)
	file.store_16(1)
	file.store_16(SIZES.size())
	for side in SIZES:
		var icon := source.duplicate() as Image
		icon.convert(Image.FORMAT_RGBA8)
		icon.resize(side, side, Image.INTERPOLATE_LANCZOS)
		var content := icon.save_png_to_buffer()
		entries.append(content)
		file.store_8(side % 256)
		file.store_8(side % 256)
		file.store_16(0)
		file.store_16(1)
		file.store_16(32)
		file.store_32(content.size())
		file.store_32(offset)
		offset += content.size()
	for entry in entries:
		file.store_buffer(entry)
	var ok := file.get_position() == offset and file.get_error() == OK
	file.close()
	quit(0 if ok else 1)
