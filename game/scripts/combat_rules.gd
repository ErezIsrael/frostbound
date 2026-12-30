extends RefCounted
## Shared combat rules — classic-RTS-style damage math (researched 12-23).
## Pipeline: base damage × (attack type vs armor type) × armor factor.
## Sources: pitpeon.com/classic/rules/armor, unitstatistics.com damage table.

# attack_type -> armor_type -> multiplier
const DAMAGE_MATRIX := {
	"normal": {"light": 1.00, "medium": 1.50, "heavy": 1.00, "fortified": 0.70, "hero": 1.00, "unarmored": 1.00},
	"pierce": {"light": 2.00, "medium": 0.75, "heavy": 1.00, "fortified": 0.35, "hero": 0.50, "unarmored": 1.50},
	"siege":  {"light": 1.00, "medium": 0.50, "heavy": 1.00, "fortified": 1.50, "hero": 0.50, "unarmored": 1.50},
	"magic":  {"light": 1.25, "medium": 0.75, "heavy": 2.00, "fortified": 0.35, "hero": 0.50, "unarmored": 1.00},
	"chaos":  {"light": 1.00, "medium": 1.00, "heavy": 1.00, "fortified": 1.00, "hero": 1.00, "unarmored": 1.00},
	"hero":   {"light": 1.00, "medium": 1.00, "heavy": 1.00, "fortified": 0.50, "hero": 1.00, "unarmored": 1.00},
	"spell":  {"light": 1.00, "medium": 1.00, "heavy": 1.00, "fortified": 1.00, "hero": 0.70, "unarmored": 1.00},
}

static func type_multiplier(attack_type: String, armor_type: String) -> float:
	return DAMAGE_MATRIX.get(attack_type, {}).get(armor_type, 1.0)

static func armor_factor(armor: float) -> float:
	if armor > 0.0:
		# reduction = armor*0.06 / (1 + armor*0.06)  =>  taken = 1/(1+0.06*armor)
		return 1.0 / (1.0 + 0.06 * armor)
	if armor < 0.0:
		# extra damage = 1 - 0.94^(-armor), capped at -20 armor (+71%)
		return 2.0 - pow(0.94, -min(armor, -20.0))
	return 1.0

static func final_damage(amount: float, attack_type: String, armor: float, armor_type: String) -> float:
	return amount * type_multiplier(attack_type, armor_type) * armor_factor(armor)