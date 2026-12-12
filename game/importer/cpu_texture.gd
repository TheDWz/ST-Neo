class_name CpuTexture
extends Texture2D
## A texture that stays an Image in memory. Unlike ImageTexture it never goes to the GPU, so the
## import can build materials and write .glb files on worker threads, and GLTFDocument reads the
## pixels straight from the Image instead of back from the renderer.

var _image: Image


static func from_image(image: Image) -> CpuTexture:
	var tex := CpuTexture.new()
	tex._image = image
	return tex


func _get_image() -> Image:
	return _image


func _get_width() -> int:
	return _image.get_width()


func _get_height() -> int:
	return _image.get_height()


func _has_alpha() -> bool:
	return _image.detect_alpha() != Image.ALPHA_NONE
