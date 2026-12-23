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
	return _read16_zp(fetch() + 1)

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
