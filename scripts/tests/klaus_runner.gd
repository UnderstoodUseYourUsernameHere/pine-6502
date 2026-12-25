extends Node

const CPU := preload("res://scripts/cpu/cpu6502.gd")
const ROM_PATH := "res://scripts/tests/6502_functional_test.bin"
const START := 0x0400
const SUCCESS := 0x3469
const STEPS_PER_FRAME := 20_000
const REPORT_EVERY := 500_000

var cpu := CPU.new()
var steps := 0
var next_report := REPORT_EVERY
var started_at := 0

func _ready() -> void:
	var rom := FileAccess.get_file_as_bytes(ROM_PATH)
	if rom.size() != 0x10000:
		print("Bad test file: expected 65536 bytes, got %d" % rom.size())
		finish(1)
		return
	cpu.load_bytes(0, rom)
	cpu.pc = START
	started_at = Time.get_ticks_msec()
	print("Running Klaus functional test...")

func _process(delta: float) -> void:
	for i in STEPS_PER_FRAME:
		var before := cpu.pc
		cpu.step()
		steps += 1
		if cpu.pc == before:
			report_trap()
			return
	if steps >= next_report:
		next_report += REPORT_EVERY
		print("%d instructions, %d cycles, %.1fs" % [steps, cpu.cycles, elapsed()])

func report_trap() -> void:
	if cpu.pc == SUCCESS and not cpu.jammed:
		print("KLAUS PASSED: %d instructions, %d cycles, %.1fs" % [steps, cpu.cycles, elapsed()])
		finish(0)
		return
	print("KLAUS FAILED at $%04X, test $%02X opcode $%02X, jammed=%s" % [
		cpu.pc, cpu.peek(0x0200), cpu.peek(cpu.pc), cpu.jammed
	])
	print("A=%02X X=%02X Y=%02X SP=%02X P=%02X" % [cpu.a, cpu.x, cpu.y, cpu.sp, cpu.p])
	finish(1)

func elapsed() -> float:
	return (Time.get_ticks_msec() - started_at) / 1000.0

func finish(code: int) -> void:
	set_process(false)
	get_tree().quit(code)
