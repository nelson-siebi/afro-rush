extends RefCounted
class_name AudioUtils

# Central audio helpers for Afro Rush: proper looping, balanced mixer buses, Blur-style audio layers.

static func looped(stream: AudioStream) -> AudioStream:
	if stream == null:
		return null
	if stream is AudioStreamWAV:
		var s := (stream as AudioStreamWAV).duplicate() as AudioStreamWAV
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_begin = 0
		s.loop_end = int(s.get_length() * float(s.mix_rate))
		return s
	if stream is AudioStreamOggVorbis:
		var o := (stream as AudioStreamOggVorbis).duplicate() as AudioStreamOggVorbis
		o.loop = true
		return o
	return stream


static func make_loop_player(parent: Node, stream: AudioStream, bus: String, vol_db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = looped(stream)
	p.bus = bus
	p.volume_db = vol_db
	parent.add_child(p)
	p.play()
	return p


static func make_3d_loop_player(parent: Node, stream: AudioStream, bus: String, vol_db: float, max_dist: float = 40.0) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = looped(stream)
	p.bus = bus
	p.volume_db = vol_db
	p.max_distance = max_dist
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	p.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_PHYSICS_STEP
	parent.add_child(p)
	p.play()
	return p


static func setup_buses() -> void:
	if AudioServer.get_bus_index("SFX") != -1:
		return
	var master := AudioServer.get_bus_index("Master")
	AudioServer.set_bus_volume_db(master, 0.0)

	# Master limiter: cleanly prevents digital clipping during intense pile-ups
	var lim := AudioEffectHardLimiter.new()
	lim.ceiling_db = -0.5
	AudioServer.add_bus_effect(master, lim)

	_add_bus("Music", -2.0)
	_add_bus("Engine", -6.5)
	_add_bus("Ambience", -8.0)
	_add_bus("SFX", -3.5)
	_add_bus("Weapons", -3.0)

	# Music ducks ONLY under heavy Weapon detonations / Shockwave blasts, NOT normal engine or tires!
	var duck := AudioEffectCompressor.new()
	duck.threshold = -14.0
	duck.ratio = 2.8
	duck.attack_us = 6000.0
	duck.release_ms = 350.0
	duck.sidechain = "Weapons"
	AudioServer.add_bus_effect(AudioServer.get_bus_index("Music"), duck)


static func _add_bus(bus_name: String, vol_db: float) -> void:
	AudioServer.add_bus()
	var idx := AudioServer.bus_count - 1
	AudioServer.set_bus_name(idx, bus_name)
	AudioServer.set_bus_send(idx, "Master")
	AudioServer.set_bus_volume_db(idx, vol_db)

