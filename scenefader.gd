extends CanvasLayer

@onready var _player: AnimationPlayer = $Fade/AnimationPlayer

@onready var _fade: ColorRect = $Fade

func fade_out() -> void:
	_fade.mouse_filter = Control.MOUSE_FILTER_STOP
	_player.play("fade_in")
	await _player.animation_finished

func fade_in() -> void:
	_fade.mouse_filter = Control.MOUSE_FILTER_STOP
	_player.play("fade_out")
	_player.advance(0)
	await _player.animation_finished
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
