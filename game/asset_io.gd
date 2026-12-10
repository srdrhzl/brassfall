extends RefCounted

static func texture(path: String) -> Texture2D:
	if ResourceLoader.exists(path, "Texture2D"):
		return load(path) as Texture2D
	if not FileAccess.file_exists(path): return null
	var image := Image.new()
	if image.load(path) != OK: return null
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)

static func sound(path: String) -> AudioStream:
	if ResourceLoader.exists(path, "AudioStream"):
		return load(path) as AudioStream
	if not FileAccess.file_exists(path): return null
	if path.ends_with(".mp3"): return AudioStreamMP3.load_from_file(path)
	if path.ends_with(".ogg"): return AudioStreamOggVorbis.load_from_file(path)
	return AudioStreamWAV.load_from_buffer(FileAccess.get_file_as_bytes(path))
