extends SceneTree
## Leitura de /proc e /sys numa pasta de mentira, e a escolha do que limita o jogo.

const ROOT := "user://test_device"

var failures := 0


func _init() -> void:
	_device()
	_limits()
	print("desempenho: %d falhas" % failures)
	quit(1 if failures > 0 else 0)


func _device() -> void:
	var root := ProjectSettings.globalize_path(ROOT)
	var gpu := "/sys/class/devfreq/ff400000.gpu"
	var files := {
		gpu + "/load": "45@480000000Hz\n", gpu + "/cur_freq": "480000000\n",
		"/sys/devices/system/cpu/cpu0/cpufreq/scaling_cur_freq": "1296000\n",
		"/sys/class/thermal/thermal_zone0/temp": "61500\n",
		"/proc/self/statm": "50000 25600 100 1 0 1 0\n",
	}
	for path: String in files:
		DirAccess.make_dir_recursive_absolute((root + path).get_base_dir())
		FileAccess.open(root + path, FileAccess.WRITE).store_string(files[path])
	var device := DeviceStats.new(root)
	device.update()
	_expect(is_equal_approx(device.gpu_load, 0.45) and is_equal_approx(device.gpu_mhz, 480.0), "placa")
	_expect(is_equal_approx(device.cpu_ghz, 1.296) and is_equal_approx(device.temperature, 61.5), "processador")
	_expect(is_equal_approx(device.memory_mb, 100.0), "memoria")
	_expect(device.main_load < 0.0, "sem /proc/self/stat nao ha uso")
	var empty := DeviceStats.new(root + "/nada")
	empty.update()
	_expect(empty.gpu_load < 0.0 and empty.cpu_ghz < 0.0, "aparelho que nao informa")
	_expect(is_equal_approx(DeviceStats.cpu_seconds("7 (a (b) c) S 1 2 3 4 5 6 7 8 9 10 150 50 0 0"), 2.0), "stat com nome estranho")
	for path: String in files:
		DirAccess.remove_absolute(root + path)


func _limits() -> void:
	const L := FrameStats.Limit
	# quadro, jogo, telas, envio, placa, resposta
	for c: Array in [[16.7, 15.0, 1.0, 0.5, 0.0, L.NONE], [33.0, 20.0, 3.0, 4.0, 0.0, L.GAME],
			[33.0, 3.0, 20.0, 4.0, 0.0, L.SCREENS], [33.0, 3.0, 4.0, 20.0, 0.0, L.RENDER],
			[33.0, 3.0, 3.0, 3.0, 0.0, L.GPU], [33.0, 3.0, 3.0, 3.0, 25.0, L.GPU],
			[33.0, 3.0, 3.0, 3.0, 2.0, L.DISPLAY]]:
		var s := FrameStats.Summary.new()
		s.budget = 16.7
		s.frame = c[0]
		s.game = c[1]
		s.screens = c[2]
		s.render = c[3]
		s.gpu = c[4]
		_expect(s.limit() == c[5], "limite de %s" % [c])


func _expect(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		print("FALHA: ", what)
