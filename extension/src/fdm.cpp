#include "fdm.h"

#include <FGFDMExec.h>
#include <FGJSBBase.h>
#include <simgear/misc/sg_path.hxx>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/utility_functions.hpp>

using namespace godot;

JSBSimFDM::JSBSimFDM() {}
JSBSimFDM::~JSBSimFDM() {}

void JSBSimFDM::_bind_methods() {
	ClassDB::bind_method(D_METHOD("charger", "racine", "avion", "pas"), &JSBSimFDM::charger);
	ClassDB::bind_method(D_METHOD("initialiser"), &JSBSimFDM::initialiser);
	ClassDB::bind_method(D_METHOD("avancer", "duree"), &JSBSimFDM::avancer);
	ClassDB::bind_method(D_METHOD("ecrire", "nom", "valeur"), &JSBSimFDM::ecrire);
	ClassDB::bind_method(D_METHOD("lire", "nom"), &JSBSimFDM::lire);
}

// racine : dossier réel contenant aircraft/, engine/, systems/.
bool JSBSimFDM::charger(const String &racine, const String &avion, double pas) {
	try {
		JSBSim::FGJSBBase::debug_lvl = 0;
		fdm = std::make_unique<JSBSim::FGFDMExec>();
		fdm->SetRootDir(SGPath::fromUtf8(racine.utf8().get_data()));
		fdm->SetAircraftPath(SGPath("aircraft"));
		fdm->SetEnginePath(SGPath("engine"));
		fdm->SetSystemsPath(SGPath("systems"));
		if (!fdm->LoadModel(avion.utf8().get_data())) {
			UtilityFunctions::push_error("JSBSim : modèle introuvable ", avion);
			fdm.reset();
			return false;
		}
		fdm->Setdt(pas);
		reste = 0.0;
		return true;
	} catch (const std::exception &e) {
		UtilityFunctions::push_error("JSBSim : ", e.what());
	} catch (...) {
		UtilityFunctions::push_error("JSBSim : erreur au chargement");
	}
	fdm.reset();
	return false;
}

bool JSBSimFDM::initialiser() {
	if (!fdm) return false;
	try {
		return fdm->RunIC();
	} catch (const std::exception &e) {
		UtilityFunctions::push_error("JSBSim : ", e.what());
	}
	return false;
}

// Avance la simulation de `duree` secondes par pas fixes ; renvoie le nombre de pas joués (10 au plus).
int JSBSimFDM::avancer(double duree) {
	if (!fdm) return 0;
	double dt = fdm->GetDeltaT();
	reste += duree;
	int n = 0;
	try {
		while (reste >= dt && n < 10) {
			fdm->Run();
			reste -= dt;
			n++;
		}
	} catch (const std::exception &e) {
		UtilityFunctions::push_error("JSBSim : ", e.what());
	}
	if (n == 10) reste = 0.0;
	return n;
}

void JSBSimFDM::ecrire(const String &nom, double valeur) {
	if (fdm) fdm->SetPropertyValue(nom.utf8().get_data(), valeur);
}

double JSBSimFDM::lire(const String &nom) const {
	return fdm ? fdm->GetPropertyValue(nom.utf8().get_data()) : 0.0;
}
