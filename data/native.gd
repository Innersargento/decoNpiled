class_name Native
## Biblioteca em C++ com as partes mais pesadas (pasta native/), so para aparelhos fracos.
## Sem ela, ou se ela falhar, vale o GDScript: o resultado e o mesmo (tests/test_native.gd).

const VARIABLE := "DECONPILED_NATIVE"  # caminho do .gdextension; quem define e dev/r36s/decoNpiled.sh

static var enabled := _load()


## Uma instancia da classe em C++, ou null.
static func create(native_class: StringName) -> RefCounted:
	return ClassDB.instantiate(native_class) if enabled else null


static func _load() -> bool:
	var path := OS.get_environment(VARIABLE)
	if path.is_empty():
		return false
	var status := GDExtensionManager.load_extension(path)
	var ok := status == GDExtensionManager.LOAD_STATUS_OK or status == GDExtensionManager.LOAD_STATUS_ALREADY_LOADED
	print("Biblioteca nativa: ", "ligada" if ok else "falhou, segue o GDScript")
	return ok
