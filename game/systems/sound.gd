extends Node
const CUES := {"tune":preload("res://assets/tune.wav"),"pulse":preload("res://assets/pulse.wav"),"bump":preload("res://assets/bump.wav"),"step":preload("res://assets/step.wav"),"coin":preload("res://assets/coin.wav")}
var speech := AudioStreamPlayer.new()
var engine := AudioStreamPlayer.new()
var siren := AudioStreamPlayer.new()
var voices: Array[AudioStreamPlayer] = []
var idx := 0

func _ready() -> void:
	add_child(speech)
	for i in 5:
		var v := AudioStreamPlayer.new()
		voices.append(v)
		add_child(v)
	for pair in [[engine,preload("res://assets/motor.wav"),-19],[siren,preload("res://assets/siren.wav"),-22]]:
		var stream: AudioStreamWAV = pair[1].duplicate()
		stream.loop_mode=AudioStreamWAV.LOOP_FORWARD
		stream.loop_end = stream.data.size()/2
		pair[0].stream=stream
		pair[0].volume_db=pair[2]
		add_child(pair[0])

func cue(id: String) -> void:
	var voice := voices[idx]
	idx=(idx+1)%voices.size()
	voice.stream=CUES[id]
	voice.volume_db=-18 if id=="step" else -9
	voice.play()

func loops(driving: bool, speed: float, alert: bool) -> void:
	engine.pitch_scale = .75+absf(speed)*.045
	for pair in [[engine,driving],[siren,alert]]:
		if pair[1] and not pair[0].playing: pair[0].play()
		if not pair[1] and pair[0].playing: pair[0].stop()

func speak(id: String) -> float:
	var clip := load("res://assets/voice/%s.ogg"%id) as AudioStream
	speech.stream=clip
	speech.volume_db=-2
	speech.play()
	return clip.get_length()
