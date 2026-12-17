@tool
class_name Crosshair
extends Control
## Four-arm crosshair drawn around this control's origin.
## Anchor the control to the screen centre (anchors preset "Center").

## Length of each arm, in pixels.
@export_range(1.0, 64.0, 1.0, "suffix:px") var arm_length: float = 8.0:
	set(value):
		arm_length = value
		queue_redraw()

## Empty space between the centre and each arm, in pixels.
@export_range(0.0, 64.0, 1.0, "suffix:px") var gap: float = 4.0:
	set(value):
		gap = value
		queue_redraw()

## Width of each arm, in pixels.
@export_range(1.0, 16.0, 1.0, "suffix:px") var thickness: float = 2.0:
	set(value):
		thickness = value
		queue_redraw()

@export var color: Color = Color(1, 1, 1, 0.9):
	set(value):
		color = value
		queue_redraw()

## Dark border that keeps the crosshair readable on bright surfaces.
@export var outline_color: Color = Color(0, 0, 0, 0.6):
	set(value):
		outline_color = value
		queue_redraw()


func _draw() -> void:
	var arms := _arm_rects()
	for arm: Rect2 in arms:
		draw_rect(arm.grow(1.0), outline_color)
	for arm: Rect2 in arms:
		draw_rect(arm, color)


func _arm_rects() -> Array[Rect2]:
	var half := thickness * 0.5
	return [
		Rect2(gap, -half, arm_length, thickness),                 # right
		Rect2(-gap - arm_length, -half, arm_length, thickness),   # left
		Rect2(-half, gap, thickness, arm_length),                 # down
		Rect2(-half, -gap - arm_length, thickness, arm_length),   # up
	]
