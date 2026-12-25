class_name Rumble
## Vibracao do controle ou do celular. No original so a morte do ninja vibra (0x8210DB98):
## 70% de forca nos dois motores durante 0,2 s (0x82298BE8).

const STRENGTH := 0.7
const SECONDS := 0.2

static var enabled := true
static var pad := 0  # o controle que a pessoa esta usando


static func notice(event: InputEvent) -> void:
	if event is InputEventJoypadButton or event is InputEventJoypadMotion:
		pad = event.device


static func after_step(sim: Simulation) -> void:
	for event: Array in sim.events:
		if event[0] == "death":
			play()


static func play() -> void:
	if not enabled:
		return
	match KeyArt.device:
		KeyArt.Device.PAD:
			Input.start_joy_vibration(pad, STRENGTH, STRENGTH, SECONDS)
		KeyArt.Device.TOUCH:
			Input.vibrate_handheld(int(SECONDS * 1000.0), STRENGTH)
