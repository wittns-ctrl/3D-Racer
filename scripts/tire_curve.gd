class_name TireCurve
## The grip of a tyre, in the style of Pacejka's "Magic Formula". A tyre must slip a
## little to push at all. The push grows with the slip up to a peak, and then falls off
## slowly as the tyre starts to slide.
##
## The share of the peak grip is sin(C * atan(B * slip)). Slip is measured so that 1 is the
## peak. C is CarDynamics.grip_falloff: 1.0 = no loss after the peak, 1.6 = a sudden loss.
## B is tan(PI / (2 * C)), which puts the peak exactly at 1. CarDynamics works this out
## itself, because it does so thousands of times a second.

## Heavily loaded tyres grip a little less for each kilogram.
static func get_load_factor(load_now: float, usual_load: float, sensitivity: float) -> float:
	return clampf(1.0 - sensitivity * (load_now / usual_load - 1.0), 0.6, 1.25)
