class_name MsAdpcm
## Decodes a RIFF WAVE file to an AudioStreamWAV.
## Format tag 1 (16-bit PCM) is returned unchanged; format tag 2 (Microsoft ADPCM) is expanded to
## 16-bit PCM with the same output as ffmpeg's adpcm_ms decoder, including the partial last block.

const _RIFF := 0x46464952  # "RIFF"
const _WAVE := 0x45564157  # "WAVE"
const _FMT := 0x20746D66   # "fmt "
const _DATA := 0x61746164  # "data"

## Adaptation table from the Microsoft ADPCM specification.
const _ADAPTATION: Array[int] = [
	230, 230, 230, 230, 307, 409, 512, 614, 768, 614, 512, 409, 307, 230, 230, 230,
]
## ffmpeg clamps idelta to INT_MAX / 768; keep the same ceiling for bit-identical output.
const _MAX_DELTA := 2796202


## Returns the decoded stream, or null (with an error printed) if the WAVE is unsupported or broken.
static func decode(wav: PackedByteArray) -> AudioStreamWAV:
	if wav.size() < 12 or wav.decode_u32(0) != _RIFF or wav.decode_u32(8) != _WAVE:
		push_error("MsAdpcm: not a RIFF WAVE file")
		return null

	var format_tag := 0
	var channels := 0
	var mix_rate := 0
	var block_align := 0
	var bits := 0
	var coefs := PackedInt32Array()
	var data_start := -1
	var data_size := 0

	var pos := 12
	while pos + 8 <= wav.size():
		var id := wav.decode_u32(pos)
		var size := wav.decode_u32(pos + 4)
		var body := pos + 8
		var body_end := body + size
		if body_end > wav.size():
			push_error("MsAdpcm: chunk at %d runs past the file" % pos)
			return null
		if id == _FMT:
			if size < 16:
				push_error("MsAdpcm: fmt chunk is too short")
				return null
			format_tag = wav.decode_u16(body)
			channels = wav.decode_u16(body + 2)
			mix_rate = wav.decode_u32(body + 4)
			block_align = wav.decode_u16(body + 12)
			bits = wav.decode_u16(body + 14)
			if format_tag == 2:
				if size < 22:
					push_error("MsAdpcm: ADPCM fmt chunk has no extension")
					return null
				var num_coef := wav.decode_u16(body + 20)
				if size < 22 + num_coef * 4:
					push_error("MsAdpcm: coefficient table runs past fmt")
					return null
				coefs.resize(num_coef * 2)
				for i in num_coef * 2:
					coefs[i] = wav.decode_s16(body + 22 + i * 2)
		elif id == _DATA:
			data_start = body
			data_size = size
		pos = body_end + (size & 1)

	if data_start < 0 or channels < 1 or channels > 2 or mix_rate <= 0:
		push_error("MsAdpcm: missing or unsupported WAVE header")
		return null

	if format_tag == 1:
		if bits != 16:
			push_error("MsAdpcm: only 16-bit PCM is supported")
			return null
		return _make_stream(wav.slice(data_start, data_start + data_size), channels, mix_rate)

	if format_tag != 2:
		push_error("MsAdpcm: unsupported format tag %d" % format_tag)
		return null
	if block_align <= 7 * channels or coefs.is_empty():
		push_error("MsAdpcm: invalid ADPCM block layout")
		return null
	return _decode_adpcm(wav, data_start, data_size, channels, mix_rate, block_align, coefs)


## decode(), then compressed to QOA (Godot's own lossy format): loads in a millisecond where decode() takes over a
## second per minute of music, and is smaller than the ADPCM. Null (with an error) as for decode().
static func to_qoa(wav: PackedByteArray) -> AudioStreamWAV:
	var pcm := decode(wav)
	if pcm == null:
		return null
	var channels := 2 if pcm.stereo else 1
	var header := PackedByteArray()
	header.resize(44)
	header.encode_u32(0, _RIFF)
	header.encode_u32(4, 36 + pcm.data.size())
	header.encode_u32(8, _WAVE)
	header.encode_u32(12, _FMT)
	header.encode_u32(16, 16)
	header.encode_u16(20, 1)
	header.encode_u16(22, channels)
	header.encode_u32(24, pcm.mix_rate)
	header.encode_u32(28, pcm.mix_rate * channels * 2)
	header.encode_u16(32, channels * 2)
	header.encode_u16(34, 16)
	header.encode_u32(36, _DATA)
	header.encode_u32(40, pcm.data.size())
	return AudioStreamWAV.load_from_buffer(header + pcm.data, {"compress/mode": 2})


static func _make_stream(data: PackedByteArray, channels: int, mix_rate: int) -> AudioStreamWAV:
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = mix_rate
	stream.stereo = channels == 2
	stream.data = data
	return stream


## Expands MS-ADPCM blocks to little-endian 16-bit samples. Each block is independent and its
## sample count follows ffmpeg: (block_bytes - 6 * channels) * 2 / channels.
static func _decode_adpcm(wav: PackedByteArray, data_start: int, data_size: int, channels: int,
		mix_rate: int, block_align: int, coefs: PackedInt32Array) -> AudioStreamWAV:
	var end := data_start + data_size
	var total_frames := 0
	var remaining := data_size
	while remaining > 0:
		var block := mini(block_align, remaining)
		if block < 7 * channels:
			push_error("MsAdpcm: ADPCM block is too short")
			return null
		total_frames += (block - 6 * channels) * 2 / channels
		remaining -= block

	var out := PackedByteArray()
	out.resize(total_frames * channels * 2)
	var dst := 0
	var pos := data_start
	if channels == 2:
		while pos < end:
			var block_end := mini(pos + block_align, end)
			var predictor0 := wav[pos]
			var predictor1 := wav[pos + 1]
			var delta0 := wav.decode_s16(pos + 2)
			var delta1 := wav.decode_s16(pos + 4)
			var sample1_0 := wav.decode_s16(pos + 6)
			var sample1_1 := wav.decode_s16(pos + 8)
			var sample2_0 := wav.decode_s16(pos + 10)
			var sample2_1 := wav.decode_s16(pos + 12)
			if predictor0 * 2 + 1 >= coefs.size() or predictor1 * 2 + 1 >= coefs.size():
				push_error("MsAdpcm: predictor index outside the coefficient table")
				return null
			var coef0_1 := coefs[predictor0 * 2]
			var coef0_2 := coefs[predictor0 * 2 + 1]
			var coef1_1 := coefs[predictor1 * 2]
			var coef1_2 := coefs[predictor1 * 2 + 1]
			out.encode_s16(dst, sample2_0)
			dst += 2
			out.encode_s16(dst, sample2_1)
			dst += 2
			out.encode_s16(dst, sample1_0)
			dst += 2
			out.encode_s16(dst, sample1_1)
			dst += 2
			var i := pos + 14
			while i < block_end:
				var byte := wav[i]
				i += 1
				var nibble := byte >> 4
				var predicted := (sample1_0 * coef0_1 + sample2_0 * coef0_2) / 256
				predicted += (nibble - 16 if (nibble & 8) != 0 else nibble) * delta0
				sample2_0 = sample1_0
				sample1_0 = clampi(predicted, -32768, 32767)
				delta0 = (_ADAPTATION[nibble] * delta0) >> 8
				if delta0 < 16:
					delta0 = 16
				elif delta0 > _MAX_DELTA:
					delta0 = _MAX_DELTA
				out.encode_s16(dst, sample1_0)
				dst += 2
				nibble = byte & 0x0F
				predicted = (sample1_1 * coef1_1 + sample2_1 * coef1_2) / 256
				predicted += (nibble - 16 if (nibble & 8) != 0 else nibble) * delta1
				sample2_1 = sample1_1
				sample1_1 = clampi(predicted, -32768, 32767)
				delta1 = (_ADAPTATION[nibble] * delta1) >> 8
				if delta1 < 16:
					delta1 = 16
				elif delta1 > _MAX_DELTA:
					delta1 = _MAX_DELTA
				out.encode_s16(dst, sample1_1)
				dst += 2
			pos = block_end
	else:
		while pos < end:
			var block_end := mini(pos + block_align, end)
			var predictor := wav[pos]
			var delta := wav.decode_s16(pos + 1)
			var sample1 := wav.decode_s16(pos + 3)
			var sample2 := wav.decode_s16(pos + 5)
			if predictor * 2 + 1 >= coefs.size():
				push_error("MsAdpcm: predictor index outside the coefficient table")
				return null
			var coef1 := coefs[predictor * 2]
			var coef2 := coefs[predictor * 2 + 1]
			out.encode_s16(dst, sample2)
			dst += 2
			out.encode_s16(dst, sample1)
			dst += 2
			var i := pos + 7
			while i < block_end:
				var byte := wav[i]
				i += 1
				var nibble := byte >> 4
				var predicted := (sample1 * coef1 + sample2 * coef2) / 256
				predicted += (nibble - 16 if (nibble & 8) != 0 else nibble) * delta
				sample2 = sample1
				sample1 = clampi(predicted, -32768, 32767)
				delta = (_ADAPTATION[nibble] * delta) >> 8
				if delta < 16:
					delta = 16
				elif delta > _MAX_DELTA:
					delta = _MAX_DELTA
				out.encode_s16(dst, sample1)
				dst += 2
				nibble = byte & 0x0F
				predicted = (sample1 * coef1 + sample2 * coef2) / 256
				predicted += (nibble - 16 if (nibble & 8) != 0 else nibble) * delta
				sample2 = sample1
				sample1 = clampi(predicted, -32768, 32767)
				delta = (_ADAPTATION[nibble] * delta) >> 8
				if delta < 16:
					delta = 16
				elif delta > _MAX_DELTA:
					delta = _MAX_DELTA
				out.encode_s16(dst, sample1)
				dst += 2
			pos = block_end
	return _make_stream(out, channels, mix_rate)
