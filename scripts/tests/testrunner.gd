extends Node

const CPU := preload("res://scripts/cpu/cpu6502.gd")

var passed := 0
var failed := 0

func _ready() -> void:
	test_reset()
	test_load_store()
	test_addressing()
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

func test_addressing() -> void:
	var cpu := make_cpu([0x34, 0x12])
	check("abs", cpu.addr_abs(), 0x1234)
	check("abs advances pc", cpu.pc, 0x0602)
	
	cpu = make_cpu([0xFF])
	cpu.x = 2
	check("zpx wraps", cpu.addr_zpx(), 0x01)
	
	cpu = make_cpu([0xFF, 0x12])
	cpu.x = 1
	check("absx", cpu.addr_absx(), 0x1300)
	check("absx page cross", cpu.page_crossed, true)
	
	cpu = make_cpu([0xFE])
	cpu.x = 1
	cpu.load_bytes(0x00FF, PackedByteArray([0x78]))
	cpu.load_bytes(0x0000, PackedByteArray([0x56]))
	check("indx pointer wraps", cpu.addr_indx(), 0x5678)
	
	
	cpu = make_cpu([0x10])
	cpu.y = 5
	cpu.load_bytes(0x0010, PackedByteArray([0x00, 0x20]))
	check("indy", cpu.addr_indy(), 0x2005)

func test_load_store() -> void:
	var cpu := make_cpu([0xA9, 0x80, 0xAA, 0x8D, 0x00, 0x02, 0xA0, 0x00, 0x8C, 0x01, 0x02])
	cpu.load_bytes(0x0201, PackedByteArray([0xFF]))
	for i in 5:
		cpu.step()
	check("lda", cpu.a, 0x80)
	check("tax", cpu.x, 0x80)
	check("sta", cpu.peek(0x0200), 0x80)
	check("sty", cpu.peek(0x0201), 0)
	check("Z after ldy #0", cpu.get_flag(CPU.FLAG_Z), true)
	check("N after ldy #0", cpu.get_flag(CPU.FLAG_N), false)
	check("cycles", cpu.cycles, 14)
	
	cpu = make_cpu([0xBD, 0xFF, 0x02])
	cpu.x = 1
	check("load page cross cost", cpu.step(), 5)
	
	cpu = make_cpu([0x9D, 0xFF, 0x02])
	cpu.x = 1
	check("Store fixed cost", cpu.step(), 5)
	
	cpu = make_cpu([0x02])
	check("bad opcode cycles", cpu.step(), 0)
	check("bad opcode jams", cpu.jammed, true)
	check("bad opcode keeps pc", cpu.pc, 0x0600)
