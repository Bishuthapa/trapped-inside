extends CanvasLayer

const FILL_DURATION: float = 3.0  # default; gamescene passes the real wait

@onready var _progress_bar: TextureProgressBar = %ProgressBar
@onready var _subtitle: Label = %Subtitle


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_progress_bar.value = 0.0

	_fill(FILL_DURATION)


var _fill_tween: Tween


func _fill(seconds: float) -> void:
	if _fill_tween and _fill_tween.is_valid():
		_fill_tween.kill()
	_progress_bar.value = 0.0
	_fill_tween = create_tween()
	_fill_tween.tween_property(_progress_bar, "value", 100.0, seconds)


func set_duration(seconds: float) -> void:
	# Room-to-room loads are short; match the bar to the actual wait.
	if is_node_ready():
		_fill(seconds)
	else:
		ready.connect(_fill.bind(seconds), CONNECT_ONE_SHOT)


func set_message(subtitle: String) -> void:
	if _subtitle:
		_subtitle.text = subtitle
