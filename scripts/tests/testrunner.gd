extends Node

const CPU := preload("res://scripts/cpu/cpu6502.gd")

var passed := 0
var failed := 0

func _ready() -> void:
	test_reset()
	test_load_store()
	test_control_flow()
	test_shifting()
	test_arithmetic()
	test_addressing()
	test_expressions()
	test_directives()
	test_interrupts()
	test_opcode_table()
	test_drone_computer()
	test_farm()
	test_opcode_count()
	test_assembler()
	test_decimal()
	test_logic()
	test_copy_loop()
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

func test_control_flow() -> void:
	## JSR sub, PHA, LDA #0, PLA, CMP #7, NOP, sub: LDA #7 RTS
	var cpu := make_cpu([0x20, 0x0A, 0x06, 0x48, 0xA9, 0x00, 0x68, 0xC9, 0x07, 0xEA, 0xA9, 0x07, 0x60])
	for i in 7:
		cpu.step()
	check("pla restores a", cpu.a, 7)
	check("cmp sets C", cpu.get_flag(CPU.FLAG_C), true)
	check("cmp sets Z", cpu.get_flag(CPU.FLAG_Z), true)
	check("stack balanced", cpu.sp, 0xFD)
	check("returned from sub", cpu.pc, 0x0609)
	check("cycles", cpu.cycles, 25)
	
	cpu = make_cpu([0x6C, 0xFF, 0x02])
	cpu.load_bytes(0x02FF, PackedByteArray([0x34, 0x99]))
	cpu.load_bytes(0x0200, PackedByteArray([0x12]))
	cpu.step()
	check("jmp indirect bug", cpu.pc, 0x1234)
	
	cpu = make_cpu([])
	cpu.load_bytes(0x06FD, PackedByteArray([0xD0, 0x10]))
	cpu.pc = 0x06FD
	check("branch across page cost", cpu.step(), 4)
	
	cpu = make_cpu([0x08, 0x28])
	cpu.step()
	check("php sets B", cpu.peek(0x01FD), 0x34)
	cpu.step()
	check("plp drops B", cpu.p, 0x24)

func test_copy_loop() -> void:
	var cpu := make_cpu([
		0xA2, 0x00,  ## 0600, LDX #0100
		0xBD, 0x11, 0x06, ## 0602 loop: LDA text,X
		0xF0, 0x07, ## 0605  BEQ done
		0x9D, 0x00, 0x02, ## 0607  STA $0200,X
		0xE8, ## 060A  INX
		0x4C, 0x02, 0x06, ## 060B  JMP loop
		0x4C, 0x0E, 0x06, ## 060E done: JMP done
		0x50, 0x49, 0x4E, 0x45, 0x00, ## 0611 text: "PINE", 0
	])
	for i in 100:
		if cpu.pc == 0x060E:
			break
		cpu.step()
	check("reached trap", cpu.pc, 0x060E)
	check("copied text", cpu.memory.slice(0x0200, 0x0204).get_string_from_ascii(), "PINE")
	check("x is length", cpu.x, 4)
	check("Z from terminator", cpu.get_flag(CPU.FLAG_Z), true)
	check("loop cycles", cpu.cycles, 73)

func test_logic() -> void:
	## AND #$AA, ORA #$11, EOR #$FF
	var cpu := make_cpu([0x29, 0xAA, 0x09, 0x11, 0x49, 0xFF])
	cpu.a = 0xCC
	cpu.step()
	check("and", cpu.a, 0x88)
	check("and sets N", cpu.get_flag(CPU.FLAG_N), true)
	cpu.step()
	check("ora", cpu.a, 0x99)
	cpu.step()
	check("eor", cpu.a, 0x66)
	check("eor clears N", cpu.get_flag(CPU.FLAG_N), false)
	
	## BIT $10
	cpu = make_cpu([0x24, 0x10])
	cpu.a = 0x01
	cpu.write(0x0010, 0xC0)
	check("bit cost", cpu.step(), 3)
	check("bit Z", cpu.get_flag(CPU.FLAG_Z), true)
	check("bit N", cpu.get_flag(CPU.FLAG_N), true)
	check("bit V", cpu.get_flag(CPU.FLAG_V), true)
	check("bit keeps a", cpu.a, 0x01)
	
	## AND $02FF, X
	cpu = make_cpu([0x3D, 0xFF, 0x02])
	cpu.x = 1
	check("and page cross cost", cpu.step(), 5)

func check_shift(label: String, opcode: int, value: int, carry: bool, expected: int) -> void:
	var cpu := make_cpu([opcode])
	cpu.a = value
	cpu.set_flag(CPU.FLAG_C, carry)
	cpu.step()
	check(label, cpu.a, expected)
	check(label + " C", cpu.get_flag(CPU.FLAG_C), true)
	check(label + " Z", cpu.get_flag(CPU.FLAG_Z), expected == 0)
	check(label + " N", cpu.get_flag(CPU.FLAG_N), expected >= 0x80)

func test_shifting() -> void:
	check_shift("asl", 0x0A, 0x81, true, 0x02)
	check_shift("lsr", 0x4A, 0x01, true, 0x00)
	check_shift("rol", 0x2A, 0x80, true, 0x01)
	check_shift("ror", 0x6A, 0x01, true, 0x80)
	
	## ASL $10, INC $11
	var cpu := make_cpu([0x06, 0x10, 0xE6, 0x11])
	cpu.load_bytes(0x0010, PackedByteArray([0x40, 0xFF]))
	check("asl zp cost", cpu.step(), 5)
	check("asl zp", cpu.peek(0x0010), 0x80)
	cpu.set_flag(CPU.FLAG_C, true)
	cpu.step()
	check("inc wraps", cpu.peek(0x0011), 0x00)
	check("inc sets Z", cpu.get_flag(CPU.FLAG_Z), true)
	check("inc keeps C", cpu.get_flag(CPU.FLAG_C), true)
	
	## DEC $0200,X
	cpu = make_cpu([0xDE, 0x00, 0x02])
	check("dec absx cost", cpu.step(), 7)
	check("dec wraps", cpu.peek(0x0200), 0xFF)

func check_math(label: String, opcode: int, a: int, value: int, carry: bool, result: int, carry_out: bool, overflow: bool) -> void:
	var cpu := make_cpu([opcode, value])
	cpu.a = a
	cpu.set_flag(CPU.FLAG_C, carry)
	cpu.step()
	check(label, cpu.a, result)
	check(label + " C", cpu.get_flag(CPU.FLAG_C), carry_out)
	check(label + " V", cpu.get_flag(CPU.FLAG_V), overflow)

func test_arithmetic() -> void:
	check_math("adc carry in", 0x69, 0x01, 0x01, true, 0x03, false, false)
	check_math("adc overflow", 0x69, 0x50, 0x50, false, 0xA0, false, true)
	check_math("adc carry out", 0x69, 0xFF, 0x01, false, 0x00, true, false)
	check_math("sbc", 0xE9, 0x05, 0x03, true, 0x02, true, false)
	check_math("sbc borrow", 0xE9, 0x03, 0x05, true, 0xFE, false, false)
	check_math("sbc overflow", 0xE9, 0x50, 0xB0, true, 0xA0, false, true)

func to_bcd(n: int) -> int:
	@warning_ignore("integer_division")
	return (n / 10) * 16 + n % 10

func test_decimal() -> void:
	var cpu := make_cpu([])
	var adc_errors := 0
	var sbc_errors := 0
	for left in 100:
		for right in 100:
			for carry in 2:
				cpu.load_bytes(0x0600, PackedByteArray([0x69, to_bcd(right)]))
				cpu.pc = 0x0600
				cpu.a = to_bcd(left)
				cpu.p = CPU.FLAG_U | CPU.FLAG_D | carry
				cpu.step()
				var sum: int = left + right + carry
				if cpu.a != to_bcd(sum % 100) or cpu.get_flag(CPU.FLAG_C) != (sum > 99):
					adc_errors += 1
				cpu.load_bytes(0x0600, PackedByteArray([0xE9, to_bcd(right)]))
				cpu.pc = 0x0600
				cpu.a = to_bcd(left)
				cpu.p = CPU.FLAG_U | CPU.FLAG_D | carry
				cpu.step()
				var difference: int = left - right - (1 - carry)
				if cpu.a != to_bcd(posmod(difference, 100)) or cpu.get_flag(CPU.FLAG_C) != (difference >= 0):
					sbc_errors += 1
	check("decimal adc errors", adc_errors, 0)
	check("decimal sbc errors", sbc_errors, 0)
	
	## NMOS quirk: $99 + $01 = $00, but Z is still clear
	cpu = make_cpu([0x69, 0x01])
	cpu.a = 0x99
	cpu.set_flag(CPU.FLAG_D, true)
	cpu.step()
	check("decimal wrap", cpu.a, 0x00)
	check("decimal wrap C", cpu.get_flag(CPU.FLAG_C), true)
	check("decimal wrap Z quirk", cpu.get_flag(CPU.FLAG_Z), false)
	
func make_interrupt_cpu() -> CPU:
	var cpu := make_cpu([0x00])
	## Vectors: nmi $0800, reset $0800, IRQ $0700
	cpu.load_bytes(0xFFFA, PackedByteArray([0x00, 0x08, 0x00, 0x06, 0x00, 0x07]))
	cpu.write(0x0700, 0x40) ## Rti
	cpu.p = CPU.FLAG_U
	return cpu

func test_interrupts() -> void:
	var cpu := make_interrupt_cpu()
	check("brk cost", cpu.step(), 7)
	check("brk vector", cpu.pc, 0x0700)
	check("brk pushes B", cpu.peek(0x01FB), 0x30)
	check("brk sets I", cpu.get_flag(CPU.FLAG_I), true)
	check("rti cost", cpu.step(), 6)
	check("rti pc", cpu.pc, 0x0602)
	check("rti p", cpu.p, 0x20)
	check("rti stack", cpu.sp, 0xFD)
	
	cpu = make_interrupt_cpu()
	check("irq cost", cpu.irq(), 7)
	check("irq vector", cpu.pc, 0x0700)
	check("irq pushes B clear", cpu.peek(0x01FB), 0x20)
	check("irq masked", cpu.irq(), 0)
	check("nmi ignores I", cpu.nmi(), 7)
	check("nmi vector", cpu.pc, 0x0800)

func test_opcode_count() -> void:
	var supported := 0
	for opcode in 256:
		var cpu := make_cpu([opcode])
		cpu.step()
		if not cpu.jammed:
			supported += 1
	check("official opcodes", supported, 151)

func test_opcode_table() -> void:
	var seen := {}
	var wrong_sizes := 0
	for op: String in Opcodes.TABLE:
		for mode: String in Opcodes.TABLE[op]:
			var opcode: int = Opcodes.TABLE[op][mode]
			seen[opcode] = true
			if op in ["JMP", "JSR", "RTS", "RTI", "BRK"]:
				continue
			var cpu := make_cpu([opcode])
			cpu.step()
			if cpu.pc - 0x0600 != Opcodes.SIZES[mode]:
				wrong_sizes += 1
				print("Wrong size: %s %s" % [op, mode])
	check("table opcodes", seen.size(), 151)
	check("table sizes match cpu", wrong_sizes, 0)

func check_eval(label: String, text: String, expected: int) -> void:
	var assembler := Assembler.new()
	assembler._result.symbols["TREE"]= 0x1234
	check(label, assembler._eval(assembler.tokenize(text)), expected)
	check(label + " is clean", assembler._problem + assembler._missing, "")

func test_expressions() -> void:
	var assembler := Assembler.new()
	var tokens := assembler.tokenize("loop : LDA ($10),Y ; comment")
	check("tokens", " ".join(tokens), "loop : LDA ( $10 ) , Y")
	check_eval("hex", "$FF", 255)
	check_eval("binary", "%1010", 10)
	check_eval("math", "10 + 5 - 3", 12)
	check_eval("negative", "-1", -1)
	check_eval("low byte", "<TREE", 0x34)
	check_eval("high byte", ">TREE+$100", 0x13)
	assembler._eval(assembler.tokenize("1 +"))
	check("dangling plus", assembler._problem, "Expected a value")
	assembler._eval(assembler.tokenize("NOPE"))
	check("missing name", assembler._missing, "NOPE")

func check_asm(label: String, source: String, expected: Array) -> void:
	var result := Assembler.new().assemble(source)
	check(label + " errors", result.errors.size(), 0)
	check(label, result.to_bytes(), PackedByteArray(expected))

func check_asm_error(label: String, source: String, line: int, message: String) -> void:
	var result := Assembler.new().assemble(source)
	check(label + " count", result.errors.size(), 1)
	if result.errors.size() == 1:
		check(label + " line", result.errors[0]["line"], line)
		check(label, result.errors[0]["message"], message)

const DRIVE_EAST := """
MOVE = $4000
STATUS = $4002
loop: LDA #1
      STA MOVE
	  LDA STATUS
	  BPL loop
	  BRK
"""

func test_assembler() -> void:
	check_asm("sample", DRIVE_EAST, [0xA9, 0x01, 0x8D, 0x00, 0x40, 0xAD, 0x02, 0x40, 0x10, 0xF6, 0x00])
	check_asm("zero page", "lda $10\nsta $10,x\nldx $10,y", [0xA5, 0x10, 0x95, 0x10, 0xB6, 0x10])
	check_asm("absolute", "LDA $1234\nLDA $10,Y", [0xAD, 0x34, 0x12, 0xB9, 0x10, 0x00])
	check_asm("indirect", "LDA ($10,X)\nLDA ($10),Y\nJMP ($1234)", [0xA1, 0x10, 0xB1, 0x10, 0x6C, 0x34, 0x12])
	check_asm("accumulator", "ASL A\nASL", [0x0A, 0x0A])
	check_asm("forward label", "JMP end\nNOP\nend: RTS", [0x4C, 0x04, 0x06, 0xEA, 0x60])
	check_asm("negative immediate", "LDA #-1", [0xA9, 0xFF])
	
	var result := Assembler.new().assemble(DRIVE_EAST)
	check("line map", result.line_at[0x0602], 5)
	
	check_asm_error("bad instruction", "NOP\nLDQ #1", 2, "Unknown instruction 'LDQ'")
	check_asm_error("bad operand", "STA #1", 1, "STA cant use that kind of operand")
	check_asm_error("unknown name", "JMP nowhere", 1, "Unknown name 'nowhere'")
	check_asm_error("duplicate", "a1: NOP\na1: NOP", 2, "'a1' is already defined")
	check_asm_error("too big", "LDA #256", 1, "256 doesnt fit in 1 byte(s)")
	check_asm_error("far branch", "BNE $0700", 1, "Branch target is too far away (254 bytes)")

func test_directives() -> void:
	check_asm("byte", ".byte 1, $FF, -1, <$1234", [0x01, 0xFF, 0xFF, 0x34])
	check_asm("word", "start: .word $1234, start", [0x34, 0x12, 0x00, 0x06])
	check_asm_error("empty byte", ".byte 1,", 1, "Expected a value")
	check_asm_error("bad directive", ".wat 1", 1, "Unknown directive '.wat'")
	check_asm_error("overlap", "NOP\n.org $0600\nNOP", 3, "Address $0600 is already used")
	
	## Assemble a copy of the table and run it on the CPU
	var result := Assembler.new().assemble("""
		LDX #0
loop:	LDA table,X
		STA $0200,X
		INX
		CPX #3
		BNE loop
done:	JMP done
		.org $0700
table:	.byte 7, 8, 9
""")  ## i took the time to properly "indent" this or whatever, it looks nice

	check("table program errors", result.errors.size(), 0)
	check("org moves labels", result.symbols["table"], 0x0700)
	var cpu := make_cpu([])
	for address: int in result.bytes:
		cpu.write(address, result.bytes[address])
	for i in 50:
		cpu.step()
	check("table program output", cpu.memory.slice(0x0200, 0x0203), PackedByteArray([7, 8, 9]))
	check("table program trap", cpu.pc, result.symbols["done"])

func test_farm() -> void:
	var farm := Farm.new()
	farm.grow_ticks = 3
	farm.load_map(["D*#", "..P"], Vector2i(0, 0))
	check("west edge blocks", farm.move(3), false)
	check("bad direction fails", farm.move(9), false)
	check("move east", farm.move(1), true)
	check("rock blocks", farm.move(1), false)
	check("drone position", farm.drone, Vector2i(1, 0))
	check("plant on snow fails", farm.act(2), false)
	check("clear snow", farm.act(1), true)
	check("plant", farm.act(2), true)
	check("chop sapling fails", farm.act(3), false)
	farm.grow()
	farm.grow()
	check("still a sapling", farm.get_tile(farm.drone), Farm.Tile.SAPLING)
	farm.grow()
	check("grown", farm.get_tile(farm.drone), Farm.Tile.PINE)
	check("chop", farm.act(3), true)
	check("cargo", farm.cargo, 1)
	check("deliver off depot fails", farm.act(5), false)
	farm.move(3)
	check("deliver", farm.act(5), true)
	check("delivered", farm.delivered, 1)
	check("cargo emptied", farm.cargo, 0)
	check("outside is rock", farm.get_tile(Vector2i(-1, 0)), Farm.Tile.ROCK)

const FARM_ROW := """
MOVE    = $4000
ACT     = $4001
STATUS  = $4002
HERE    = $4003
SAPLING = 2 

sow:   LDA #1 ; clear
       STA ACT
       LDA #2 ; clear
       STA ACT
       LDA #1 ; east
       STA MOVE
       LDA STATUS
       BPL sow
reap:  LDA HERE
       CMP #SAPLING
       BEQ reap  ; wait for it to grow
       LDA #3    ; chop
       STA ACT
       LDA #3    ; west
       STA MOVE
       LDA STATUS
       BPL reap
       LDA #5    ; deliver
       STA ACT
       BRK
""" ## assembly indenting stuff

func make_computer(source: String, rows: Array) -> DroneComputer:
	var farm := Farm.new()
	farm.load_map(rows, Vector2i(0, 0))
	var computer := DroneComputer.new(farm)
	computer.load_program(Assembler.new().assemble(source))
	return computer

func test_drone_computer() -> void:
	var computer := make_computer(DRIVE_EAST, ["...#"])
	computer.tick()
	check("command stalls cpu", computer.busy_ticks, 5)
	check("stalled after sta", computer.pc, 0x0605)
	for i in 5:
		computer.tick()
	check("stall ends", computer.busy_ticks, 0)
	check("cpu waited", computer.pc, 0x0605)
	for i in 100:
		computer.tick()
	check("drove to the rock", computer.farm.drone, Vector2i(2,0))
	check("status failed", computer.peek(0x4002), 0x80)
	check("scan east", computer.peek(0x4005), Farm.Tile.ROCK)
	check("brk halts", computer.halted, true)
	
	computer = make_computer("loop: JMP loop", ["."])
	for i in 10:
		computer.tick()
	check("infinite loop is bounded", computer.cycles, 1002)
	check("infinite loop still running", computer.is_running(), true)
	
	computer = make_computer(".byte $02", ["."])
	computer.tick()
	check("bad opcode stops", computer.is_running(), false)
	
	computer = make_computer(FARM_ROW, ["D****"])
	for i in 2000:
		computer.tick()
	check("farm program halts", computer.halted, true)
	check("farm program delivers", computer.farm.delivered, 4)
