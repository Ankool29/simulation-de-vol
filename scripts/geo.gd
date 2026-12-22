class_name Geo
## Conversion latitude/longitude (degrés, ellipsoïde GRS80) -> Lambert 93 (mètres), formules IGN.

const N := 0.7256077650
const C := 11754255.426
const XS := 700000.0
const YS := 12655612.050
const E := 0.08181919112
const LON0_DEG := 3.0


## Position dans le jeu (x est, z sud, mètres) par rapport au centre de zone (cx, cy) en Lambert 93.
## Calcul en double précision avant soustraction (un Vector2 en Lambert 93 perdrait ~0,5 m).
static func vers_jeu(lat_deg: float, lon_deg: float, cx: float, cy: float) -> Vector2:
	var p := _l93(lat_deg, lon_deg)
	return Vector2(p[0] - cx, cy - p[1])


static func vers_l93(lat_deg: float, lon_deg: float) -> Vector2:
	var p := _l93(lat_deg, lon_deg)
	return Vector2(p[0], p[1])


## [x, y] Lambert 93 en double précision.
static func l93(lat_deg: float, lon_deg: float) -> Array:
	return _l93(lat_deg, lon_deg)


static func _l93(lat_deg: float, lon_deg: float) -> Array:
	var lat := deg_to_rad(lat_deg)
	var es := E * sin(lat)
	var iso := log(tan(PI / 4.0 + lat / 2.0) * pow((1.0 - es) / (1.0 + es), E / 2.0))
	var r := C * exp(-N * iso)
	var g := N * deg_to_rad(lon_deg - LON0_DEG)
	return [XS + r * sin(g), YS - r * cos(g)]


## Angle (radians, sens horaire) entre le nord du quadrillage Lambert 93 et le nord vrai.
static func convergence(lat_deg: float, lon_deg: float) -> float:
	var a := _l93(lat_deg, lon_deg)
	var b := _l93(lat_deg + 0.01, lon_deg)
	return atan2(b[0] - a[0], b[1] - a[1])
