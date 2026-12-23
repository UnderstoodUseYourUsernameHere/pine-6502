class_name CPU6502
extends RefCounted

const FLAG_C := 0x01
const FLAG_Z := 0x02
const FLAG_I := 0x04
const FLAG_D := 0x08
const FLAG_B := 0x10
const FLAG_U := 0x20
const FLAG_V := 0x40
const FLAG_N := 0x80

const RESET_VECTOR := 0xFFFc

var a := 0
var x := 0
var y := 0
var sp := 0xFD
var pc := 0
var p := FLAG_U  |  FLAG_I
var cycles := 0
var memory := PackedByteArray()
var page_crossed := false
var jammed := false

func _init() -> void:
	memory.resize(0x10000)
	memory.fill(0)
	reset()

func reset() -> void:
	a = 0
	x = 0
	y = 0
	sp = 0xFD
	p = FLAG_U  |  FLAG_I
	cycles = 0 
	page_crossed = false
	jammed = false
	pc = read16(RESET_VECTOR)

## Bus stuff
func read(address: int) -> int:
	return memory[address & 0xFFFF]

func write(address: int, value: int) -> void:
	memory[address & 0xFFFF] = value & 0xFF

func peek(address: int) -> int:
	return memory[address & 0xFFFF]

func read16(address: int) -> int:
	var lo := read(address)
	var hi := read(address + 1)
	return lo | (hi << 8)

func load_bytes(address: int, data: PackedByteArray) -> void:
	for i in data.size():
		memory[(address + i) & 0xFFFF] = data[i]

## Flags
func get_flag(flag: int) -> bool:
	return (p & flag) != 0

func set_flag(flag: int, on: bool) -> void:
	if on:
		p |= flag
	else:
		p &= ~flag

## Fetching stuff
func fetch() -> int:
	var value := read(pc)
	pc = (pc + 1) & 0xFFFF
	return value

func fetch16() -> int:
	var lo := fetch()
	var hi := fetch()
	return lo | (hi << 8)

## Addresses modes
func addr_imm() -> int:
	var address := pc
	pc = (pc + 1) & 0xFFFF
	return address

func addr_zp() -> int:
	return fetch()

func addr_zpx() -> int:
	return (fetch() + x) & 0xFF

func addr_zpy() -> int:
	return (fetch() + y) & 0xFF

func addr_abs() -> int:
	return fetch16()

func addr_absx() -> int:
	return _indexed(fetch16(), x)

func addr_absy() -> int:
	return _indexed(fetch16(), y)

func addr_indx() -> int:
	return _read16_zp(fetch() + x)

func addr_indy() -> int:
	return _indexed(_read16_zp(fetch()), y)

func _indexed(base: int, offset: int) -> int:
	var address := (base + offset) & 0xFFFF
	page_crossed = (base & 0xFF00) != (address & 0xFF00)
	return address

func _read16_zp(zp: int) -> int:
	var lo := read(zp & 0xFF)
	var hi := read((zp + 1) & 0xFF)
	return lo | (hi << 8)

## Execution
func step() -> int:
	if jammed:
		return 0
	var start_cycles := cycles
	var start_pc := pc
	page_crossed = false
	var opcode := fetch()
	
	
	match opcode:
		## LDA 
		0xA9: _lda(addr_imm(), 2)
		0xA5: _lda(addr_zp(), 3)
		0xB5: _lda(addr_zpx(), 4)
		0xAD: _lda(addr_abs(), 4)
		0xBD: _lda(addr_absx(), 4)
		0xB9: _lda(addr_absy(), 4)
		0xA1: _lda(addr_indx(), 6)
		0xB1: _lda(addr_indy(), 5)
		## LDX
		0xA2: _ldx(addr_imm(), 2)
		0xA6: _ldx(addr_zp(), 3)
		0xB6: _ldx(addr_zpy(), 4)
		0xAE: _ldx(addr_abs(), 4)
		0xBE: _ldx(addr_absy(), 4)
		## LDY
		0xA0: _ldy(addr_imm(), 2)
		0xA4: _ldy(addr_zp(), 3)
		0xB4: _ldy(addr_zpx(), 4)
		0xAC: _ldy(addr_abs(), 4)
		0xBC: _ldy(addr_absx(), 4)
		## STA
		0x85: _store(addr_zp(), a, 3)
		0x95: _store(addr_zpx(), a, 4)
		0x8D: _store(addr_abs(), a, 4)
		0x9D: _store(addr_absx(), a, 5)
		0x99: _store(addr_absy(), a, 5)
		0x81: _store(addr_indx(), a, 6)
		0x91: _store(addr_indy(), a, 6)
		## STX, STY
		0x86: _store(addr_zp(), x, 3)
		0x96: _store(addr_zpy(), x, 4)
		0x8E: _store(addr_zp(), x, 4)
		0x84: _store(addr_zp(), y, 3)
		0x94: _store(addr_zpx(), y, 4)
		0x8C: _store(addr_abs(), y, 4)
		## Transfers
		0xAA: x = _implied(a)
		0xA8: y = _implied(a)
		0x8A: a = _implied(x)
		0x98: a = _implied(y)
		0xBA: x = _implied(sp)
		0x9A:
			sp = x
			cycles += 2
		_:
			jammed = true
			pc = start_pc
	return cycles - start_cycles

func _set_nz(value: int) -> int:
	set_flag(FLAG_Z, value == 0)
	set_flag(FLAG_N, (value & 0x80) != 0)
	return value

func _read_operand(address: int) -> int:
	if page_crossed:
		cycles += 1
	return read(address)

func _lda(address: int, base_cycles: int) -> void:
	a = _set_nz(_read_operand(address))
	cycles += base_cycles

func _ldx(address: int, base_cycles: int) -> void:
	x = _set_nz(_read_operand(address))
	cycles += base_cycles

func _ldy(address: int, base_cycles: int) -> void:
	y = _set_nz(_read_operand(address))
	cycles += base_cycles

func _store(address: int, value: int, base_cycles: int) -> void:
	write(address, value)
	cycles += base_cycles

func _implied(value: int) -> int:
	cycles += 2
	return _set_nz(value)
