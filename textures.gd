extends RefCounted

static func load_asset(filename: String) -> Texture2D:
	var path := "res://assets/"+filename
	if ResourceLoader.exists(path,"Texture2D"):
		return load(path) as Texture2D
	var image := Image.load_from_file(ProjectSettings.globalize_path(path))
	if image == null or image.is_empty():
		return null
	if not image.has_mipmaps():
		image.generate_mipmaps()
	return ImageTexture.create_from_image(image)
