extends RefCounted

# ==============================================================================
# PRIMAL PS1 — RUNTIME LOOPING ANIMATION SMOOTHER
# Cleans exported glTF loop animations once per shared Animation resource:
#   1. Fixes antipodal quaternion sign flips (q0.dot(q1) < 0)
#   2. Resamples sparse/optimizer-decimated tracks to uniform 30Hz cyclic grids
#   3. Applies gentle cyclic geodesic slerp smoothing to erase AUTO_CLAMPED
#      dead-stops (0 deg/frame) and single-frame velocity spikes (12..38 deg/frame)
#   4. Closes loop seams seamlessly (key_end == key_start, loop_wrap = true)
#      and sets INTERPOLATION_CUBIC for silky playback at 60/120/144+ FPS.
# ==============================================================================

const SMOOTH_META_KEY := "_primal_anim_smoothed_v1"
const DEATH_TRIM_META_KEY := "_primal_death_trimmed_v1"
const SAMPLE_HZ := 30.0


static func prepare_death_animation(ap: AnimationPlayer, trim_start_sec: float = 0.24) -> void:
	# Trims upright recoil lead-in frames from exported one-shot Death animations once per shared
	# Animation resource and guarantees a clean t=0.0 keyframe so grazing/running animals collapse
	# smoothly downward on frame 0 with ZERO upright stand-up pop!
	if ap == null or not is_instance_valid(ap) or not ap.has_animation("Death"):
		return
	var anim: Animation = ap.get_animation("Death")
	if anim == null:
		return
	anim.loop_mode = Animation.LOOP_NONE
	if anim.has_meta(DEATH_TRIM_META_KEY):
		return
	anim.set_meta(DEATH_TRIM_META_KEY, true)

	var orig_len: float = anim.length
	if trim_start_sec <= 0.001 or orig_len <= trim_start_sec + 0.25:
		return
	var new_len: float = orig_len - trim_start_sec
	var track_count: int = anim.get_track_count()

	for ti in range(track_count):
		var ttype := anim.track_get_type(ti)
		if ttype != Animation.TYPE_POSITION_3D and ttype != Animation.TYPE_ROTATION_3D and ttype != Animation.TYPE_SCALE_3D:
			continue
		var kc: int = anim.track_get_key_count(ti)
		if kc == 0:
			continue
		var times: Array[float] = [0.0]
		var vals: Array = []
		if ttype == Animation.TYPE_POSITION_3D:
			vals.append(anim.position_track_interpolate(ti, trim_start_sec))
		elif ttype == Animation.TYPE_ROTATION_3D:
			vals.append(anim.rotation_track_interpolate(ti, trim_start_sec).normalized())
		else:
			vals.append(anim.scale_track_interpolate(ti, trim_start_sec))

		for ki in range(kc):
			var kt: float = anim.track_get_key_time(ti, ki)
			if kt <= trim_start_sec + 0.004:
				continue
			var nt: float = clampf(kt - trim_start_sec, 0.004, new_len)
			if nt - times[times.size() - 1] < 0.003:
				continue
			times.append(nt)
			var kv: Variant = anim.track_get_key_value(ti, ki)
			if ttype == Animation.TYPE_ROTATION_3D and kv is Quaternion:
				var q: Quaternion = (kv as Quaternion).normalized()
				var prev_q: Quaternion = vals[vals.size() - 1]
				if prev_q.dot(q) < 0.0:
					q = -q
				vals.append(q)
			else:
				vals.append(kv)

		if new_len - times[times.size() - 1] > 0.004:
			times.append(new_len)
			if ttype == Animation.TYPE_POSITION_3D:
				vals.append(anim.position_track_interpolate(ti, orig_len))
			elif ttype == Animation.TYPE_ROTATION_3D:
				var q_end: Quaternion = anim.rotation_track_interpolate(ti, orig_len).normalized()
				var prev_q2: Quaternion = vals[vals.size() - 1]
				if prev_q2.dot(q_end) < 0.0:
					q_end = -q_end
				vals.append(q_end)
			else:
				vals.append(anim.scale_track_interpolate(ti, orig_len))

		for ki in range(kc - 1, -1, -1):
			anim.track_remove_key(ti, ki)
		for k in range(times.size()):
			if ttype == Animation.TYPE_POSITION_3D:
				anim.position_track_insert_key(ti, times[k], vals[k])
			elif ttype == Animation.TYPE_ROTATION_3D:
				anim.rotation_track_insert_key(ti, times[k], vals[k])
			else:
				anim.scale_track_insert_key(ti, times[k], vals[k])
		anim.track_set_interpolation_loop_wrap(ti, false)

	anim.length = new_len


static func smooth_looping_animations(ap: AnimationPlayer, anim_names: Array[String], passes: int = 2) -> void:
	if ap == null or not is_instance_valid(ap):
		return
	for aname in anim_names:
		if not ap.has_animation(aname):
			continue
		var anim: Animation = ap.get_animation(aname)
		if anim == null:
			continue
		anim.loop_mode = Animation.LOOP_LINEAR
		if anim.has_meta(SMOOTH_META_KEY):
			continue
		_smooth_single_loop(anim, passes)
		anim.set_meta(SMOOTH_META_KEY, true)


static func _smooth_single_loop(anim: Animation, passes: int) -> void:
	var length: float = anim.length
	if length <= 0.05:
		return
	var n_steps: int = clampi(roundi(length * SAMPLE_HZ), 12, 120)
	var track_count: int = anim.get_track_count()

	for ti in range(track_count):
		var ttype := anim.track_get_type(ti)
		if ttype != Animation.TYPE_ROTATION_3D and ttype != Animation.TYPE_POSITION_3D:
			continue
		var kc: int = anim.track_get_key_count(ti)
		if kc < 3:
			anim.track_set_interpolation_loop_wrap(ti, true)
			continue

		if ttype == Animation.TYPE_ROTATION_3D:
			# 1. Fix any antipodal quaternion flips in the source track before sampling
			var prev_q: Quaternion = (anim.track_get_key_value(ti, 0) as Quaternion).normalized()
			anim.track_set_key_value(ti, 0, prev_q)
			for ki in range(1, kc):
				var cur_q: Quaternion = (anim.track_get_key_value(ti, ki) as Quaternion).normalized()
				if prev_q.dot(cur_q) < 0.0:
					cur_q = -cur_q
				anim.track_set_key_value(ti, ki, cur_q)
				prev_q = cur_q

			# 2. Sample uniformly across [0, length)
			var samples: Array[Quaternion] = []
			samples.resize(n_steps)
			for k in range(n_steps):
				var t_s: float = (float(k) / float(n_steps)) * length
				var q: Quaternion = anim.rotation_track_interpolate(ti, t_s).normalized()
				if k > 0 and samples[k - 1].dot(q) < 0.0:
					q = -q
				samples[k] = q

			# 3. Gentle cyclic geodesic smoothing passes (0.22 / 0.56 / 0.22)
			for _p in range(passes):
				var nxt: Array[Quaternion] = []
				nxt.resize(n_steps)
				for k in range(n_steps):
					var q_prev: Quaternion = samples[(k - 1 + n_steps) % n_steps]
					var q_cur: Quaternion = samples[k]
					var q_next: Quaternion = samples[(k + 1) % n_steps]
					if q_cur.dot(q_prev) < 0.0:
						q_prev = -q_prev
					if q_cur.dot(q_next) < 0.0:
						q_next = -q_next
					var q_avg_nb: Quaternion = q_prev.slerp(q_next, 0.5).normalized()
					if q_cur.dot(q_avg_nb) < 0.0:
						q_avg_nb = -q_avg_nb
					nxt[k] = q_cur.slerp(q_avg_nb, 0.44).normalized()
				samples = nxt

			# Ensure strict forward hemisphere consistency across rebuilt keys + wrap closure
			for k in range(1, n_steps):
				if samples[k - 1].dot(samples[k]) < 0.0:
					samples[k] = -samples[k]
			var q_end: Quaternion = samples[0]
			if samples[n_steps - 1].dot(q_end) < 0.0:
				q_end = -q_end

			# 4. Rebuild track with uniform cyclic keys & exact seam closure
			for ki in range(kc - 1, -1, -1):
				anim.track_remove_key(ti, ki)
			for k in range(n_steps):
				var t_k: float = (float(k) / float(n_steps)) * length
				anim.rotation_track_insert_key(ti, t_k, samples[k])
			anim.rotation_track_insert_key(ti, length, q_end)
			anim.track_set_interpolation_type(ti, Animation.INTERPOLATION_CUBIC)
			anim.track_set_interpolation_loop_wrap(ti, true)

		elif ttype == Animation.TYPE_POSITION_3D:
			# 1. Sample uniformly across [0, length)
			var p_samples: Array[Vector3] = []
			p_samples.resize(n_steps)
			for k in range(n_steps):
				var t_s: float = (float(k) / float(n_steps)) * length
				p_samples[k] = anim.position_track_interpolate(ti, t_s)

			# If first/last frame had a calibration height offset (e.g. Goat Graze 7.7cm pop),
			# gently eliminate the step discontinuity before cyclic smoothing!
			var p_end_raw: Vector3 = anim.position_track_interpolate(ti, length)
			var seam_err: Vector3 = p_end_raw - p_samples[0]
			if seam_err.length() > 0.015:
				for k in range(n_steps):
					var w_fix: float = 1.0 - (float(k) / float(n_steps))
					p_samples[k] += seam_err * w_fix

			# 2. Gentle cyclic smoothing passes
			for _p in range(passes):
				var p_nxt: Array[Vector3] = []
				p_nxt.resize(n_steps)
				for k in range(n_steps):
					var pp: Vector3 = p_samples[(k - 1 + n_steps) % n_steps]
					var pc: Vector3 = p_samples[k]
					var pn: Vector3 = p_samples[(k + 1) % n_steps]
					p_nxt[k] = pp * 0.22 + pc * 0.56 + pn * 0.22
				p_samples = p_nxt

			# 3. Rebuild track with exact seam closure
			for ki in range(kc - 1, -1, -1):
				anim.track_remove_key(ti, ki)
			for k in range(n_steps):
				var t_k: float = (float(k) / float(n_steps)) * length
				anim.position_track_insert_key(ti, t_k, p_samples[k])
			anim.position_track_insert_key(ti, length, p_samples[0])
			anim.track_set_interpolation_type(ti, Animation.INTERPOLATION_CUBIC)
			anim.track_set_interpolation_loop_wrap(ti, true)
