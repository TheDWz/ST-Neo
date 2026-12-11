# SPDX-License-Identifier: GPL-3.0-or-later
class_name IntroMovie
extends TextureRect
## Plays the original's intro cartoon (ui/shell/splash/tmovie.bin in the import). Its 1890 800x600 frames
## (571 distinct images) would take about 1 GB decoded, so a worker thread decodes each image just ahead
## of the playhead. Frames that come too late are dropped; the clock never waits after the first one.

signal finished

const AHEAD := 6  # decoded images waiting at most

var _dec := _Decoder.new()
var _starts := PackedFloat32Array()  # when each change of picture is due (ms)
var _total_ms := 0.0
var _thread: Thread
var _shown := -1
var _elapsed_ms := 0.0


## The worker's state, apart from the node so the node can be freed while it decodes.
class _Decoder:
	var bytes: PackedByteArray
	var images := PackedInt32Array()  # image index of each change of picture
	var decoded := {}  # change index -> Image, under mutex
	var wanted := 0  # change index at the playhead
	var stop := false
	var mutex := Mutex.new()

	func decode(k: int) -> Image:
		if images[k] < 0:
			return null
		var blob := UiBin.image_blob(bytes, images[k])
		return UiBin.decode(blob) if not blob.is_empty() else null

	func run() -> void:
		var k := 0
		while k < images.size():
			mutex.lock()
			var stopping := stop
			var waiting := decoded.size()
			k = maxi(k, wanted)  # the playhead has passed these: skip them
			mutex.unlock()
			if stopping:
				return
			if waiting >= AHEAD:
				OS.delay_msec(4)
				continue
			var image := decode(k)
			mutex.lock()
			decoded[k] = image
			mutex.unlock()
			k += 1


## The movie in `path`, or null after push_error() when it's missing or not a UI container.
static func open(path: String) -> IntroMovie:
	var movie := IntroMovie.new()
	var dec := movie._dec
	dec.bytes = FileAccess.get_file_as_bytes(path)
	var records := UiBin.widgets(dec.bytes) if dec.bytes.size() > 0 else []
	if records.is_empty():
		push_error("IntroMovie: cannot read %s" % path)
		movie.free()
		return null
	var at := 0.0
	for frame: Dictionary in records[0]["frames"]:
		var layers: Array = frame["layers"]
		var image := int(layers[0]["image"]) if not layers.is_empty() else -1
		if dec.images.is_empty() or dec.images[-1] != image:
			dec.images.append(image)
			movie._starts.append(at)
		at += OriginalIntro.frame_ms(float(frame["ms"]))
	movie._total_ms = at
	movie.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	movie.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	return movie


## Running time in ms.
func length_ms() -> float:
	return _total_ms


## How many times the picture changes.
func change_count() -> int:
	return _dec.images.size()


## Decodes the picture of change `k` (null for a frame without a picture).
func decode_change(k: int) -> Image:
	return _dec.decode(k)


func _ready() -> void:
	_thread = Thread.new()
	_thread.start(_dec.run)


func _exit_tree() -> void:
	_join()


func _join() -> void:
	if _thread != null:
		_dec.mutex.lock()
		_dec.stop = true
		_dec.mutex.unlock()
		_thread.wait_to_finish()
		_thread = null


func _process(delta: float) -> void:
	if _shown >= 0:  # the clock starts with the first picture
		_elapsed_ms += delta * 1000.0
	if _elapsed_ms >= _total_ms:
		_join()
		set_process(false)
		finished.emit()
		return
	var k := _starts.bsearch(_elapsed_ms, false) - 1
	var latest := -1
	_dec.mutex.lock()
	_dec.wanted = k
	for key: int in _dec.decoded.keys():
		if key <= k:
			latest = maxi(latest, key)
	var image: Image = _dec.decoded.get(latest)
	for key: int in _dec.decoded.keys():
		if key <= latest:
			_dec.decoded.erase(key)
	_dec.mutex.unlock()
	if latest <= _shown:
		return
	_shown = latest
	if image == null:
		return
	if texture != null and Vector2i(texture.get_size()) == image.get_size():
		(texture as ImageTexture).update(image)
	else:
		texture = ImageTexture.create_from_image(image)
