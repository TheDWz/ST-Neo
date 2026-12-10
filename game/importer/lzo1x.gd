class_name Lzo1x
## Decompresses an LZO1X stream (LZO 1.04, as used for School Tycoon .tex mip data).
## Port of lzo1x() in tools/tex2png.py. The output buffer is preallocated and written by index.


static func _fail(reason: String) -> PackedByteArray:
	push_error("Lzo1x: " + reason)
	return PackedByteArray()


## Returns exactly out_len decompressed bytes, or an empty array after push_error() on broken input.
static func decompress(src: PackedByteArray, out_len: int) -> PackedByteArray:
	if src.is_empty():
		return _fail("empty input")
	if out_len < 0:
		return _fail("negative output length")
	var out := PackedByteArray()
	out.resize(out_len)
	var ip := 0
	var op := 0
	var state := 0
	if src[0] > 17:
		var t0: int = src[0] - 17
		ip = 1
		if ip + t0 > src.size() or op + t0 > out_len:
			return _fail("initial literal run out of bounds")
		for k in t0:
			out[op] = src[ip]
			ip += 1
			op += 1
		state = 4 if t0 >= 4 else t0
	while true:
		if ip >= src.size():
			return _fail("unexpected end of input")
		var t: int = src[ip]
		ip += 1
		var dist := 0
		var n := 0
		var s := t & 3
		if t < 16:
			if state == 0:
				n = t
				if t == 0:
					var e := 0
					while true:
						if ip >= src.size():
							return _fail("unexpected end of input")
						if src[ip] != 0:
							break
						e += 255
						ip += 1
					if ip >= src.size():
						return _fail("unexpected end of input")
					n = e + 15 + src[ip]
					ip += 1
				var lit := n + 3
				if ip + lit > src.size() or op + lit > out_len:
					return _fail("literal run out of bounds")
				for k in lit:
					out[op] = src[ip]
					ip += 1
					op += 1
				state = 4
				continue
			if ip >= src.size():
				return _fail("unexpected end of input")
			var h: int = src[ip]
			ip += 1
			if state == 4:
				dist = (h << 2) + ((t >> 2) & 3) + 2049
				n = 3
			else:
				dist = (h << 2) + ((t >> 2) & 3) + 1
				n = 2
		elif t < 32:
			n = t & 7
			if n == 0:
				var e := 0
				while true:
					if ip >= src.size():
						return _fail("unexpected end of input")
					if src[ip] != 0:
						break
					e += 255
					ip += 1
				if ip >= src.size():
					return _fail("unexpected end of input")
				n = e + 7 + src[ip]
				ip += 1
			if ip + 2 > src.size():
				return _fail("unexpected end of input")
			var d: int = src[ip] | (src[ip + 1] << 8)
			ip += 2
			dist = 16384 + ((t & 8) << 11) + (d >> 2)
			if dist == 16384:
				break
			n += 2
			s = d & 3
		elif t < 64:
			n = t & 31
			if n == 0:
				var e := 0
				while true:
					if ip >= src.size():
						return _fail("unexpected end of input")
					if src[ip] != 0:
						break
					e += 255
					ip += 1
				if ip >= src.size():
					return _fail("unexpected end of input")
				n = e + 31 + src[ip]
				ip += 1
			if ip + 2 > src.size():
				return _fail("unexpected end of input")
			var d: int = src[ip] | (src[ip + 1] << 8)
			ip += 2
			dist = (d >> 2) + 1
			n += 2
			s = d & 3
		else:
			if ip >= src.size():
				return _fail("unexpected end of input")
			var h: int = src[ip]
			ip += 1
			n = 3 + ((t >> 5) & 1) if t < 128 else 5 + ((t >> 5) & 3)
			dist = (h << 3) + ((t >> 2) & 7) + 1
		var start := op - dist
		if start < 0:
			return _fail("match distance before output start")
		if op + n > out_len:
			return _fail("match writes past output")
		for k in n:  # byte-wise: overlapping copies are legal
			out[op] = out[start + k]
			op += 1
		if ip + s > src.size() or op + s > out_len:
			return _fail("literal run out of bounds")
		for k in s:
			out[op] = src[ip]
			ip += 1
			op += 1
		state = s
	if op != out_len:
		return _fail("final size %d != %d" % [op, out_len])
	return out
