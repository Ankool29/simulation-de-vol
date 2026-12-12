#pragma once
// JSBSimFDM : enveloppe minimale de JSBSim pour GDScript (lecture/écriture de propriétés, pas de temps).
#include <godot_cpp/classes/ref_counted.hpp>
#include <memory>

namespace JSBSim { class FGFDMExec; }

namespace godot {

class JSBSimFDM : public RefCounted {
	GDCLASS(JSBSimFDM, RefCounted)

	std::unique_ptr<JSBSim::FGFDMExec> fdm;
	double reste = 0.0;

protected:
	static void _bind_methods();

public:
	JSBSimFDM();
	~JSBSimFDM();
	bool charger(const String &racine, const String &avion, double pas);
	bool initialiser();
	int avancer(double duree);
	void ecrire(const String &nom, double valeur);
	double lire(const String &nom) const;
};

}
