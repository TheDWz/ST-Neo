extends TestCase


func test_literal_and_match() -> void:
	var src := PackedByteArray([0x15, 0x61, 0x62, 0x63, 0x64, 0x22, 0x0C, 0x00, 0x11, 0x00, 0x00])
	check_eq(Lzo1x.decompress(src, 8), "abcdabcd".to_ascii_buffer(), "short literal plus match")


func test_extended_literal_run() -> void:
	var src := PackedByteArray([0x00, 0x03]) + "ABCDEFGHIJKLMNOPQRSTU".to_ascii_buffer()
	src.append_array(PackedByteArray([0x11, 0x00, 0x00]))
	check_eq(Lzo1x.decompress(src, 21), "ABCDEFGHIJKLMNOPQRSTU".to_ascii_buffer(), "extended literal run")


func test_distance_before_start_is_rejected() -> void:
	expected_errors = 1  # Lzo1x reports the bad distance
	var src := PackedByteArray([0x15, 0x61, 0x62, 0x63, 0x64, 0x22, 0xFC, 0x00, 0x11, 0x00, 0x00])
	check(Lzo1x.decompress(src, 8).is_empty(), "match distance past the output start must fail")


func test_truncated_input_is_rejected() -> void:
	expected_errors = 1  # Lzo1x reports the truncation
	var src := PackedByteArray([0x15, 0x61, 0x62, 0x63, 0x64, 0x22, 0x0C])
	check(Lzo1x.decompress(src, 8).is_empty(), "truncated input must fail")
