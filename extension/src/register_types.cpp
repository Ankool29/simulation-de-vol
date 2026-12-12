#include "fdm.h"

#include <gdextension_interface.h>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/core/defs.hpp>
#include <godot_cpp/godot.hpp>

using namespace godot;

static void initialiser_module(ModuleInitializationLevel niveau) {
	if (niveau == MODULE_INITIALIZATION_LEVEL_SCENE) GDREGISTER_CLASS(JSBSimFDM);
}

static void terminer_module(ModuleInitializationLevel) {}

extern "C" GDExtensionBool GDE_EXPORT vol_init(GDExtensionInterfaceGetProcAddress p, const GDExtensionClassLibraryPtr l, GDExtensionInitialization *init) {
	GDExtensionBinding::InitObject obj(p, l, init);
	obj.register_initializer(initialiser_module);
	obj.register_terminator(terminer_module);
	obj.set_minimum_library_initialization_level(MODULE_INITIALIZATION_LEVEL_SCENE);
	return obj.init();
}
