extends Resource

@export_group("Points")
@export_range(0, 1000, 1, "or_greater") var gold_coin := 10
@export_range(0, 1000, 1, "or_greater") var special_coin := 100
@export_range(0, 1000, 1, "or_greater") var basic_enemy := 100
@export_range(200, 300) var advanced_enemy := 250
@export_range(0, 1000, 1, "or_greater") var completion := 500
@export_range(0, 1000, 1, "or_greater") var remaining_heart := 100
@export_range(0, 1000, 1, "or_greater") var no_damage := 300

@export_group("Time")
## Bonus decreases linearly to zero at this time. Play can continue indefinitely.
@export_range(1, 3600, 1, "or_greater", "suffix:s") var target_seconds := 180.0
@export_range(0, 1000, 1, "or_greater") var max_time_bonus := 500

@export_group("Star thresholds")
@export var two_stars := 1200
@export var three_stars := 2000
@export var coop_two_stars := 1200
@export var coop_three_stars := 2000


func time_bonus(seconds: float) -> int:
	var fraction := clampf(1.0 - seconds / maxf(target_seconds, 1.0), 0.0, 1.0)
	return roundi(max_time_bonus * fraction)


func stars_for(score: int, coop: bool) -> int:
	var lower := coop_two_stars if coop else two_stars
	var upper := coop_three_stars if coop else three_stars
	if score >= maxi(upper, lower + 1):
		return 3
	return 2 if score >= lower else 1
