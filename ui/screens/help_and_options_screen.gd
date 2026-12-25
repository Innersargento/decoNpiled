class_name HelpAndOptionsScreen
extends ScreenController

const TARGETS := {
	"HowToPlayBtn": "HowToPlay", "ControlsBtn": "Controls", "StoryBtn": "StoryScreen",
	"SettingsBtn": "Settings", "CreditsBtn": "Credits",
}


func _on_activated(button: String) -> void:
	if TARGETS.has(button):
		_play(SOUND_FORWARD)
		app.open(TARGETS[button])
	elif button == "DoneBtn":
		cancel()
