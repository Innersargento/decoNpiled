#include "character.h"
#include "effects.h"
#include "hud.h"
#include "sim.h"
#include "view.h"
#include "world.h"

#include <gdextension_interface.h>
#include <godot_cpp/godot.hpp>

static void start(ModuleInitializationLevel level) {
	if (level == MODULE_INITIALIZATION_LEVEL_SCENE) {
		GDREGISTER_CLASS(NativeWorld);
		GDREGISTER_CLASS(NativeCharacter);
		GDREGISTER_CLASS(NativeBody);
		GDREGISTER_CLASS(NativeEffects);
		GDREGISTER_CLASS(NativeHud);
		GDREGISTER_CLASS(NativeSim);
		GDREGISTER_CLASS(NativeView);
	}
}

static void finish(ModuleInitializationLevel level) {}

extern "C" GDExtensionBool GDE_EXPORT deconpiled_init(GDExtensionInterfaceGetProcAddress get_proc_address,
		GDExtensionClassLibraryPtr library, GDExtensionInitialization *initialization) {
	GDExtensionBinding::InitObject init(get_proc_address, library, initialization);
	init.register_initializer(start);
	init.register_terminator(finish);
	init.set_minimum_library_initialization_level(MODULE_INITIALIZATION_LEVEL_SCENE);
	return init.init();
}
