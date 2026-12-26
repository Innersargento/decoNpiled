class_name DeviceStats
extends RefCounted
## Uso do processador e da placa segundo o Linux (R36S, Android, PC). O que o aparelho nao
## informa fica em -1 e nao e mostrado.

const TICKS := 100.0  # unidades de /proc/*/stat por segundo
const MIN_INTERVAL := 0.9  # menos que isto, a conta fica grosseira

var main_load := -1.0  # 1.0 = um nucleo inteiro
var total_load := -1.0  # todas as linhas de execucao do jogo
var cpu_ghz := -1.0
var temperature := -1.0
var gpu_load := -1.0  # 0 a 1
var gpu_mhz := -1.0
var memory_mb := -1.0
var free_mb := -1.0

var _root: String
var _gpu_dir := ""
var _last_time := 0
var _last_main := -1.0
var _last_total := -1.0


## `root`: onde estao /proc e /sys; so os testes mudam.
func _init(root := "") -> void:
	_root = root
	var folder := _root + "/sys/class/devfreq"
	if DirAccess.dir_exists_absolute(folder):
		for device in DirAccess.get_directories_at(folder):
			if device.contains("gpu") or device.contains("mali"):
				_gpu_dir = folder.path_join(device)


func update() -> void:
	var now := Time.get_ticks_usec()
	var seconds := (now - _last_time) / 1000000.0
	if _last_time > 0 and seconds < MIN_INTERVAL:
		return
	_last_time = now
	var main := cpu_seconds(_line("/proc/self/task/%d/stat" % OS.get_process_id()))
	var total := cpu_seconds(_line("/proc/self/stat"))
	main_load = (main - _last_main) / seconds if main >= 0.0 and _last_main >= 0.0 else -1.0
	total_load = (total - _last_total) / seconds if total >= 0.0 and _last_total >= 0.0 else -1.0
	_last_main = main
	_last_total = total
	cpu_ghz = _number("/sys/devices/system/cpu/cpu0/cpufreq/scaling_cur_freq", 1000000.0)
	temperature = _number("/sys/class/thermal/thermal_zone0/temp", 1000.0)
	_read_gpu()
	_read_memory()


## Tempo de processador numa linha de /proc/*/stat. O nome, entre parenteses, pode ter espacos.
static func cpu_seconds(line: String) -> float:
	var fields := line.substr(line.rfind(")") + 2).split(" ")
	if fields.size() < 13:
		return -1.0
	return (fields[11].to_int() + fields[12].to_int()) / TICKS


## "45@480000000Hz", o formato dos Rockchip.
func _read_gpu() -> void:
	gpu_load = -1.0
	gpu_mhz = -1.0
	if _gpu_dir.is_empty():
		return
	var folder := _gpu_dir.trim_prefix(_root)
	var load_text := _line(folder + "/load")
	if not load_text.is_empty():
		gpu_load = load_text.get_slice("@", 0).to_int() / 100.0
	gpu_mhz = _number(folder + "/cur_freq", 1000000.0)


func _read_memory() -> void:
	memory_mb = -1.0
	var pages := _line("/proc/self/statm").split(" ")
	if pages.size() > 1:
		memory_mb = pages[1].to_int() * 4096.0 / 1048576.0
	elif OS.get_static_memory_usage() > 0:  # 0 nas versoes finais
		memory_mb = OS.get_static_memory_usage() / 1048576.0
	var available: int = OS.get_memory_info()["available"]
	free_mb = available / 1048576.0 if available > 0 else -1.0


func _number(path: String, divisor: float) -> float:
	var text := _line(path)
	return text.to_float() / divisor if text.is_valid_float() else -1.0


func _line(path: String) -> String:
	if not FileAccess.file_exists(_root + path):
		return ""
	var file := FileAccess.open(_root + path, FileAccess.READ)
	return "" if file == null else file.get_line().strip_edges()
