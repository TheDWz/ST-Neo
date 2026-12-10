extends TestCase


## zlib-wrapped deflate minus its 2-byte header and 4-byte Adler-32 trailer is raw deflate.
func _raw_deflate(data: PackedByteArray) -> PackedByteArray:
	var z := data.compress(FileAccess.COMPRESSION_DEFLATE)
	return z.slice(2, z.size() - 4)


func _sample(size: int) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(size)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1234
	for i in size:  # half pattern, half noise: exercises both matches and literals
		out[i] = (i * 7 % 251) if i % 2 else rng.randi() % 256
	return out


func test_round_trip() -> void:
	for size in [1, 100, 65536, 300000]:
		var data := _sample(size)
		check_eq(RawInflate.inflate(_raw_deflate(data), size), data, "round trip of %d bytes" % size)


func test_wrong_size_is_rejected() -> void:
	var data := _sample(1000)
	check(RawInflate.inflate(_raw_deflate(data), 999).is_empty(), "short expected_size must fail")


func test_garbage_is_rejected() -> void:
	expected_errors = 1  # zlib reports the bad data
	check(RawInflate.inflate(PackedByteArray([1, 2, 3, 4, 5]), 10).is_empty(), "garbage must fail")
