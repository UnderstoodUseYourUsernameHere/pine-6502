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
const NMI_VECTOR := 0xFFFA
const IRQ_VECTOR := 0xFFFE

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
		0x8E: _store(addr_abs(), x, 4)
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
		## Stack
		0x48:
			_push(a)
			cycles += 3
		0x68:
			a = _set_nz(_pull())
			cycles += 4
		0x08:
			_push(p | FLAG_B | FLAG_U)
			cycles += 3
		0x28:
			p = (_pull() | FLAG_U) & ~FLAG_B
			cycles += 4
		## Jumps
		0x4C:
			pc = addr_abs()
			cycles += 3
		0x6C: _jmp_indirect()
		0x20: _jsr()
		0x60: _rts()
		## Branches
		0x10: _branch(not get_flag(FLAG_N))
		0x30: _branch(get_flag(FLAG_N))
		0x50: _branch(not get_flag(FLAG_V))
		0x70: _branch(get_flag(FLAG_V))
		0x90: _branch(not get_flag(FLAG_C))
		0xB0: _branch(get_flag(FLAG_C))
		0xD0: _branch(not get_flag(FLAG_Z))
		0xF0: _branch(get_flag(FLAG_Z))
		## CMP
		0xC9: _compare(a, addr_imm(), 2)
		0xC5: _compare(a, addr_zp(), 3)
		0xD5: _compare(a, addr_zpx(), 4)
		0xCD: _compare(a, addr_abs(), 4)
		0xDD: _compare(a, addr_absx(), 4)
		0xD9: _compare(a, addr_absy(), 4)
		0xC1: _compare(a, addr_indx(), 6)
		0xD1: _compare(a, addr_indy(), 5)
		## CPX & CPY
		0xE0: _compare(x, addr_imm(), 2)
		0xE4: _compare(x, addr_zp(), 3)
		0xEC: _compare(x, addr_abs(), 4)
		0xC0: _compare(y, addr_imm(), 2)
		0xC4: _compare(y, addr_zp(), 3)
		0xCC: _compare(y, addr_abs(), 4)
		## INDex inc/dec
		0xE8: x = _implied((x + 1) & 0xFF)
		0xC8: y = _implied((y + 1) & 0xFF)
		0xCA: x = _implied((x - 1) & 0xFF)
		0x88: y = _implied((y - 1) & 0xFF)
		## Flags
		0x18: _flag_op(FLAG_C, false)
		0x38: _flag_op(FLAG_C, true)
		0x58: _flag_op(FLAG_I, false)
		0x78: _flag_op(FLAG_I, true)
		0xB8: _flag_op(FLAG_V, false)
		0xD8: _flag_op(FLAG_D, false)
		0xF8: _flag_op(FLAG_D, true)
		## NOP
		0xEA: cycles += 2
		## AND
		0x29: _and(addr_imm(), 2)
		0x25: _and(addr_zp(), 3)
		0x35: _and(addr_zpx(), 4)
		0x2D: _and(addr_abs(), 4)
		0x3D: _and(addr_absx(), 4)
		0x39: _and(addr_absy(), 4)
		0x21: _and(addr_indx(), 6)
		0x31: _and(addr_indy(), 5)
		## ORA
		0x09: _ora(addr_imm(), 2)
		0x05: _ora(addr_zp(), 3)
		0x15: _ora(addr_zpx(), 4)
		0x0D: _ora(addr_abs(), 4)
		0x1D: _ora(addr_absx(), 4)
		0x19: _ora(addr_absy(), 4)
		0x01: _ora(addr_indx(), 6)
		0x11: _ora(addr_indy(), 5)
		## EOR
		0x49: _eor(addr_imm(), 2)
		0x45: _eor(addr_zp(), 3)
		0x55: _eor(addr_zpx(), 4)
		0x4D: _eor(addr_abs(), 4)
		0x5D: _eor(addr_absx(), 4)
		0x59: _eor(addr_absy(), 4)
		0x41: _eor(addr_indx(), 6)
		0x51: _eor(addr_indy(), 5)
		## BIt
		0x24: _bit(addr_zp(), 3)
		0x2C: _bit(addr_abs(), 4)
		## Shifts on A
		0x0A:
			a = _asl(a)
			cycles += 2
		0x4A: 
			a = _lsr(a)
			cycles += 2
		0x2A:
			a = _rol(a)
			cycles += 2
		0x6A:
			a = _ror(a)
			cycles += 2
		## ASL
		0x06: _modify(addr_zp(), _asl, 5)
		0x16: _modify(addr_zpx(), _asl, 6)
		0x0E: _modify(addr_abs(), _asl, 6)
		0x1E: _modify(addr_absx(), _asl, 7)
		## LSR
		0x46: _modify(addr_zp(), _lsr, 5)
		0x56: _modify(addr_zpx(), _lsr, 6)
		0x4E: _modify(addr_abs(), _lsr, 6)
		0x5E: _modify(addr_absx(), _lsr, 7)
		## ROL
		0x26: _modify(addr_zp(), _rol, 5)
		0x36: _modify(addr_zpx(), _rol, 6)
		0x2E: _modify(addr_abs(), _rol, 6)
		0x3E: _modify(addr_absx(), _rol, 7)
		## ROR
		0x66: _modify(addr_zp(), _ror, 5)
		0x76: _modify(addr_zpx(), _ror, 6)
		0x6E: _modify(addr_abs(), _ror, 6)
		0x7E: _modify(addr_absx(), _ror, 7)
		## INC
		0xE6: _modify(addr_zp(), _inc, 5)
		0xF6: _modify(addr_zpx(), _inc, 6)
		0xEE: _modify(addr_abs(), _inc, 6)
		0xFE: _modify(addr_absx(), _inc, 7)
		## DEC
		0xC6: _modify(addr_zp(), _dec, 5)
		0xD6: _modify(addr_zpx(), _dec, 6)
		0xCE: _modify(addr_abs(), _dec, 6)
		0xDE: _modify(addr_absx(), _dec, 7)
		## ADC
		0x69: _adc(addr_imm(), 2)
		0x65: _adc(addr_zp(), 3)
		0x75: _adc(addr_zpx(), 4)
		0x6D: _adc(addr_abs(), 4)
		0x7D: _adc(addr_absx(), 4)
		0x79: _adc(addr_absy(), 4)
		0x61: _adc(addr_indx(), 6)
		0x71: _adc(addr_indy(), 5)
		## SBC
		0xE9: _sbc(addr_imm(), 2)
		0xE5: _sbc(addr_zp(), 3)
		0xF5: _sbc(addr_zpx(), 4)
		0xED: _sbc(addr_abs(), 4)
		0xFD: _sbc(addr_absx(), 4)
		0xF9: _sbc(addr_absy(), 4)
		0xE1: _sbc(addr_indx(), 6)
		0xF1: _sbc(addr_indy(), 5)
		## Interrupts
		0x00:
			pc = (pc + 1) & 0xFFFF
			_interrupt(IRQ_VECTOR, true)
		0x40: _rti()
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

## Stack
func _push(value: int) -> void:
	write(0x0100 | sp, value)
	sp = (sp - 1) & 0xFF

func _pull() -> int:
	sp = (sp + 1) & 0xFF
	return read(0x0100 | sp)

## control fllows
func _jmp_indirect() -> void:
	var pointer := fetch16()
	var lo := read(pointer)
	var hi := read((pointer & 0xFF00) | ((pointer + 1) & 0xFF))
	pc = lo | (hi << 8)
	cycles += 5

func _jsr() -> void:
	var target := fetch16()
	var return_address := (pc - 1) & 0xFFFF
	_push(return_address >> 8)
	_push(return_address & 0xFF)
	pc = target 
	cycles += 6

func _rts() -> void:
	var lo := _pull()
	var hi := _pull()
	pc = ((lo | (hi << 8)) + 1) & 0xFFFF
	cycles += 6

func _branch(taken: bool) -> void:
	var offset := fetch()
	if offset >= 0x80:
		offset -= 0x100
	cycles += 2
	if taken:
		var target := (pc + offset) & 0xFFFF
		cycles += 1
		if (target & 0xFF00) != (pc & 0xFF00):
			cycles += 1
		pc = target

func _compare(register: int, address: int, base_cycles: int) -> void:
	var value := _read_operand(address)
	set_flag(FLAG_C, register >= value)
	_set_nz((register - value) & 0xFF)
	cycles += base_cycles

func _flag_op(flag: int, on: bool) -> void:
	set_flag(flag, on)
	cycles += 2 

## LOgic
func _and(address: int, base_cycles: int) -> void:
	a = _set_nz(a & _read_operand(address))
	cycles += base_cycles

func _ora(address: int, base_cycles: int) -> void:
	a = _set_nz(a | _read_operand(address))
	cycles += base_cycles

func _eor(address: int, base_cycles: int) -> void:
	a = _set_nz(a ^ _read_operand(address))
	cycles += base_cycles

func _bit(address: int, base_cyles: int) -> void:
	var value := read(address)
	set_flag(FLAG_Z, (a & value) == 0)
	set_flag(FLAG_N, (value & 0x80) != 0)
	set_flag(FLAG_V, (value & 0x40) != 0)
	cycles += base_cyles

## Read modify write
func _modify(address: int, operation: Callable, base_cycles: int) -> void:
	write(address, operation.call(read(address)))
	cycles += base_cycles

func _asl(value: int) -> int:
	set_flag(FLAG_C, (value & 0x80) != 0)
	return _set_nz((value << 1) & 0xFF)

func _lsr(value: int) -> int:
	set_flag(FLAG_C, (value & 0x01) != 0)
	return _set_nz(value >> 1)

func _rol(value: int) -> int:
	var carry_in := p & FLAG_C
	set_flag(FLAG_C, (value & 0x80) != 0)
	return _set_nz(((value << 1) | carry_in) & 0xFF)

func _ror(value: int) -> int:
	var carry_in := p & FLAG_C
	set_flag(FLAG_C, (value & 0x01) != 0)
	return _set_nz((value >> 1) | (carry_in << 7))

func _inc(value: int) -> int:
	return _set_nz((value + 1) & 0xFF)

func _dec(value: int) -> int:
	return _set_nz((value - 1) & 0xFF)

## Arithmetic
func _adc(address: int, base_cycles: int) -> void:
	var value := _read_operand(address)
	if get_flag(FLAG_D):
		_add_decimal(value)
	else:
		_add_binary(value)
	cycles += base_cycles

func _sbc(address: int, base_cyles: int) -> void:
	var value := _read_operand(address)
	if get_flag(FLAG_D):
		_subtract_decimal(value)
	else:
		_add_binary(value ^ 0xFF)
	cycles += base_cyles

func _add_binary(value: int) -> void:
	var sum := a + value + (p & FLAG_C)
	set_flag(FLAG_C, sum > 0xFF)
	set_flag(FLAG_V, (~(a ^ value) & (a ^ sum) & 0x80) != 0)
	a = _set_nz(sum & 0xFF)
	
func _add_decimal(value: int) -> void:
	var carry_in := p & FLAG_C
	var binary := (a + value + carry_in) & 0xFF
	var low := (a & 0x0F) + (value & 0x0F) + carry_in
	if low > 0x09:
		low = ((low + 0x06) & 0x0F) + 0x10
	var sum := (a & 0xF0) + (value & 0xF0) + low
	## NMOS quirk
	set_flag(FLAG_Z, binary == 0)
	set_flag(FLAG_N, (sum & 0x80) != 0)
	set_flag(FLAG_V, (~(a ^ value) & (a ^ sum) & 0x80) != 0)
	if sum >= 0xA0:
		sum += 0x60
	set_flag(FLAG_C, sum > 0xFF)
	a = sum & 0xFF

func _subtract_decimal(value: int) -> void:
	var old_a := a
	var borrow := 1 - (p & FLAG_C)
	_add_binary(value ^ 0xFF)
	var low := (old_a & 0x0F) - (value & 0x0F) - borrow
	if low < 0:
		low = ((low - 0x06) & 0x0F) - 0x10
	var result := (old_a & 0xF0) - (value & 0xF0) + low
	if result < 0:
		result -= 0x60
	a = result & 0xFF
	
## Interrupts
func irq() -> int:
	if jammed or get_flag(FLAG_I):
		return 0
	return _interrupt(IRQ_VECTOR, false)

func nmi() -> int:
	if jammed:
		return 0
	return _interrupt(NMI_VECTOR, false)

func _interrupt(vector: int, from_brk: bool) -> int:
	_push(pc >> 8)
	_push(pc & 0xFF)
	var status := (p | FLAG_U) & ~FLAG_B
	if from_brk:
		status |= FLAG_B
	_push(status)
	set_flag(FLAG_I, true)
	pc = read16(vector)
	cycles += 7
	return 7

func _rti() -> void:
	p = (_pull() | FLAG_U) & ~FLAG_B
	var lo := _pull()
	var hi := _pull()
	pc = lo | (hi << 8)
	cycles += 6
