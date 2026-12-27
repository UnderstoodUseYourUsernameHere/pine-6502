class_name DroneComputer
extends CPU6502

const IO_START := 0x4000
const IO_END := 0x400F
const MOVE := 0x4000
const ACT := 0x4001
const STATUS := 0x4002
const SCAN_HERE := 0x4003
const SCAN_NORTH := 0x4004
const SCAN_WEST := 0x4007
const CARGO := 0x4008
const HALT := 0x400F
const ROM_START := 0xFF00

const CYCLES_PER_TICK := 100
const COMMAND_TICKS := 5
const FAILED_TICKS := 2

var farm: Farm
var command_failed := false
var halted := false
var busy_ticks := 0
var busy_total := 0
var ticks := 0

var _budget := 0

func _init(target_farm: Farm) -> void:
	farm = target_farm
	super()

func load_program(program: Assembler.Result) -> void:
	memory.fill(0)
	for address: int in program.bytes:
		memory[address] = program.bytes[address]
	
	## ROM for BRK which STA, HALT, then JMP to itself
	load_bytes(ROM_START, PackedByteArray([0x8D, 0x0F, 0x40, 0x4C, 0x03, 0xFF]))
	##  Vectors: NMI $FF00 reset $0600, IRQ/BRK $FF00
	load_bytes(NMI_VECTOR, PackedByteArray([0x00, 0xFF, 0x00, 0x06, 0x00, 0xFF]))
	command_failed = false
	halted = false
	busy_ticks = 0
	busy_total = 0
	ticks = 0
	_budget = 0
	reset()

func is_running() -> bool:
	return not halted and not jammed

# one tick
func tick() -> void:
	if not is_running():
		return
	ticks += 1
	farm.grow()
	if busy_ticks > 0:
		busy_ticks -= 1
		return
	_budget += CYCLES_PER_TICK
	while _budget > 0 and busy_ticks == 0 and is_running():
		_budget -= step()
	if busy_ticks > 0:
		_budget = 0

## bus
func read(address: int) -> int:
	address &= 0xFFFF
	if address < IO_START or address > IO_END:
		return memory[address]
	if address == STATUS:
		return 0x80 if command_failed else 0x00
	if address == SCAN_HERE:
		return farm.get_tile(farm.drone)
	if address >= SCAN_NORTH and address <= SCAN_WEST:
		return farm.get_tile(farm.drone + Farm.DIRECTIONS[address - SCAN_NORTH])
	if address == CARGO:
		return farm.cargo
	return 0

func peek(address: int) -> int:
	return read(address)

func write(address: int, value: int) -> void:
	address &= 0xFFFF
	value &= 0xFF
	if address >= ROM_START:
		return
	if address < IO_START or address > IO_END:
		memory[address] = value
	elif address == MOVE:
		_finish_command(farm.move(value))
	elif address == ACT:
		_finish_command(farm.act(value))
	elif address == HALT:
		halted = true

func _finish_command(success: bool) -> void:
	command_failed = not success
	busy_total = COMMAND_TICKS if success else FAILED_TICKS
	busy_ticks = busy_total
