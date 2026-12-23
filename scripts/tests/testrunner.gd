extends Node

const CPU := preload("res://scripts/cpu/cpu6502.gd")

var passed := 0
var failed := 0

func _ready() -> void:
	test_reset()
	print ("%d passed, %d failed" % [passed, failed])
	get_tree().quit(1 if failed > 0 else 0)

func check(label: String, actual: Variant, expected: Variant) -> void:
	if actual == expected:
		passed += 1
	else:
		failed += 1
		print("FAIL %s: expected %s, got %s" % [label, expected, actual])

func make_cpu(code: Array) -> CPU:
	var cpu := CPU.new()
	cpu.load_bytes(0x0600, PackedByteArray(code))
	cpu.pc = 0x0600
	return cpu

func test_reset() -> void:
	var cpu := CPU.new()
	cpu.load_bytes(0xFFFC, PackedByteArray([0x00, 0x06]))
	cpu.reset()
	check("reset pc", cpu.pc, 0x0600)
	check("reset sp", cpu.sp, 0xFD)
	check("reset p", cpu.p, 0x24)
	check("reset a", cpu.a, 0)
	cpu.write(0x0200, 0x1AB)
	check("write masks to a byte", cpu.peek(0x0200), 0xAB)
	
	
