extends "first_input.gd"
## godot --headless --audio-driver Dummy --path prototype --script ../tools/soundscape_check.gd
## Run without --silent. Capture only the game's mix in memory, never a microphone.
## Match time is stepped explicitly. Dummy renders the original streams in real time.
const Game = preload("res://game.gd")
var mix
var meter := AudioEffectCapture.new()


func step(dt: float):
	app.time += dt
	mix.mix(app, dt)


func voices(channel := "effects") -> Array[AudioStreamPlayer]:
	var found: Array[AudioStreamPlayer] = []
	for child in app.get_children():
		if child is AudioStreamPlayer and child.playing and not child.is_queued_for_deletion():
			if child.has_meta("channel") and child.get_meta("channel") == channel:
				found.append(child)
	return found


func only(key: String, channel := "effects") -> bool:
	var active := voices(channel)
	return check(
		active.size() == 1 and active[0].stream == mix.sounds[key],
		"Один звук %s на канале %s" % [key, channel]
	)


func clear_fx():
	for player in voices() + voices("ambience"):
		player.stop()
		player.queue_free()
	# Flush the previous stream's last audio block before sampling the next.
	await create_timer(.08).timeout


func measure(label: String, quiet := false, duration := .4):
	# A pause or a volume change can take a whole mixer block to reach Master.
	var skip := roundi(AudioServer.get_mix_rate() * .08)
	var count := roundi(AudioServer.get_mix_rate() * duration)
	var until := Time.get_ticks_msec() + 2000
	while meter.get_frames_available() < count and Time.get_ticks_msec() < until:
		await process_frame
	var frames := meter.get_buffer(count)
	if frames.size() != count:
		check(false, label + " / Dummy не отдал полный буфер")
		return
	var peak := 0.
	for i in range(skip if quiet else 0, count):
		peak = maxf(peak, maxf(absf(frames[i].x), absf(frames[i].y)))
	# Treat noise below half of one signed 16-bit sample as silence.
	var ok := (peak < 1. / 65536.) if quiet else (peak > .0001 and peak < 1.)
	if quiet:
		# voices() ignores stopped players. They must also leave the scene tree.
		var remaining := 0
		for child in app.get_children():
			if child is AudioStreamPlayer and child.has_meta("channel"):
				remaining += 1
		ok = ok and remaining == 0
		label += " / осталось звуковых узлов %d" % remaining
	check(ok, "%s / пик %.1f dBFS" % [label, linear_to_db(peak)])


func song(key: String):
	var player: AudioStreamPlayer = mix.music
	if not check(
		player.playing and not player.stream_paused and player.stream == mix.SONGS[key],
		"Играет " + key
	):
		return
	# Skip the quiet fade-in, but let the game start and select the stream.
	player.seek(player.stream.get_length() * .5)
	await create_timer(.08).timeout
	meter.clear_buffer()
	await measure(key)


func title():
	for key in ["tap", "back", "coin", "deal", "wood", "bell", "signal", "paper", "ice", "shore", "grove"]:
		var asset = mix.sounds.get(key)
		var single: bool = (
			(asset is AudioStreamWAV and asset.loop_mode == AudioStreamWAV.LOOP_DISABLED)
			or (asset is AudioStreamOggVorbis and not asset.loop)
		)
		check(single and asset.get_length() > .03, "Эффект " + key)
	var songs := {"coast": "tide.ogg", "night": "tide_night.ogg", "march": "tide_march.ogg"}
	for key in songs:
		var asset = mix.SONGS.get(key)
		check(
			asset is AudioStreamOggVorbis and asset.resource_path.get_file() == songs[key]
			and asset.get_length() > 1. and not asset.loop, "Композиция " + key
		)
	# Exercise the real frame hook once before advancing the audio clock alone.
	app._process(.1)
	check(mix.music.playing, "Главная сцена запускает микшер")
	step(.5)
	check(mix.last_track in ["night", "coast"], "В меню спокойная музыка")
	await song(mix.last_track)
	app.open_menu("watch")
	step(.1)
	check(mix.music.stream_paused, "Наблюдение приостанавливает музыку заголовка")
	app.open_menu("title")
	step(.1)
	check(mix.music.playing and not mix.music.stream_paused, "Возврат к музыке")
	mix.music.stop()
	step(120.)
	check(not mix.music.playing, "В меню нет непрерывного повтора")
	meter.clear_buffer()
	app.tap("settings", Vector2.ZERO)
	app.tap("settings_audio", Vector2.ZERO)
	only("tap")
	await measure("Щелчок кнопки")
	step(.1)
	app.tap("level_music", Vector2.ZERO)
	app.tap("block", Vector2.ZERO)
	check(voices().is_empty(), "Щелчок закончился, ползунок и пустая область молчат")
	meter.clear_buffer()
	app.tap("esc", Vector2.ZERO)
	only("back")
	await measure("Возврат")
	app.set_option("effects", 0)
	step(.1)
	app.tap("settings", Vector2.ZERO)
	app.tap("esc", Vector2.ZERO)
	check(voices().is_empty(), "При нуле эффектов кнопки молчат")
	app.set_option("effects", app.DEFAULTS.effects)
	return true


func camera():
	app.reset()
	app.running = true
	app.close_menu()
	app.set_option("music", 0)
	app.game.s.t = 10
	app.sea.focus = Vector2(129, 237)
	app.sea.zoom = 4.
	app.sea.change()
	check(app.sea.region_at(app.sea.focus) < 0, "Камера над проливом")
	app.sea.detail = .17
	step(3.)
	check(voices("ambience").is_empty() and not mix.music.playing, "Обзор 17%, музыка выключена")
	app.sea.change()
	step(.1)
	if only("shore", "ambience"):
		var full: float = mix.ambience.volume_db
		meter.clear_buffer()
		mix.ambience.seek(mix.ambience.stream.get_length() * .5)
		await measure("Вода")
		app.sea.detail = 1.
		step(1.)
		check(mix.ambience.volume_db < full - 3., "Звук вдали тише")
		app.sea.detail = .17
		step(2.)
		await frame()
		check(voices("ambience").is_empty(), "На общем плане окружение затихло")
	app.sea.focus = app.game.positions[1]
	app.sea.change()
	check(app.game.biome(app.sea.region_at(app.sea.focus)) == 1, "Камера над лесом")
	app.game.s.t = 90
	step(25.)
	check(voices("ambience").is_empty(), "Ночью нет дневных звуков леса")
	app.game.s.t = 10
	step(5.1)
	if only("grove", "ambience"):
		meter.clear_buffer()
		mix.ambience.seek(mix.ambience.stream.get_length() * .5)
		await measure("Лес")
	app.open_menu("pause")
	step(2.)
	await frame()
	check(app.paused and voices("ambience").is_empty(), "Пауза убирает окружение")
	app.close_menu()
	step(1.)
	check(voices("ambience").is_empty(), "Нет мгновенного повтора леса")
	app.sea.focus = app.game.positions[app.game.capital(app.me)]
	app.sea.change()
	app.sea.detail = .70
	app.game.s.villages[app.game.capital(app.me)].last = app.game.s.t
	step(25.)
	if only("wood", "ambience"):
		var onset: float = mix.ambience.volume_db
		step(1.)
		var settled: float = mix.ambience.volume_db
		check(
			onset <= settled + .1,
			"Стройка на 70%% без всплеска в начале (%.1f → %.1f дБ)" % [onset, settled]
		)
		app.set_option("effects", 0)
		check(
			mix.ambience.volume_db <= settled + .1,
			"Отключение эффектов не усиливает окружение (%.1f → %.1f дБ)" % [settled, mix.ambience.volume_db]
		)
		app.set_option("effects", app.DEFAULTS.effects)
	app.set_option("ambience", 0)
	step(2.)
	await frame()
	step(20.)
	check(voices("ambience").is_empty(), "При нуле окружения стройка молчит")
	return true


func orders():
	meter.clear_buffer()
	check(app.issue(Game.BUILD, app.game.capital(app.me), 1), "Начато строительство")
	app.play_fx("wood", true)
	if only("wood"):
		var order := voices()[0]
		var db := order.volume_db
		var factor: float = app.options.volume * app.options.effects / 10000.
		check(is_equal_approx(db, mix.CUES.wood + linear_to_db(factor)), "Общий уровень × эффекты")
		app.set_option("volume", app.DEFAULTS.volume / 2)
		check(is_equal_approx(order.volume_db, db + linear_to_db(.5)), "Громкость меняет уже начатый звук")
		app.set_option("volume", app.DEFAULTS.volume)
	await measure("Постройка")
	await clear_fx()
	step(.5)
	meter.clear_buffer()
	check(app.issue(Game.TRAIN, 0), "Оплачено улучшение")
	only("coin")
	await measure("Монеты")
	await clear_fx()
	meter.clear_buffer()
	app.game.s.deal += 1
	app.game.draw(app.me)
	app.observe()
	only("deal")
	await measure("Раздача")
	await clear_fx()
	for card in [0, 1]:
		step(.5)
		var p: Dictionary = app.game.s.f[app.me]
		p.hand = [card]
		meter.clear_buffer()
		check(app.issue(Game.PICK, card, p.draft), "Выбор карточки")
		var key := "ice" if card == 0 else "paper"
		only(key)
		await measure(key, false, .8 if card == 0 else .4)
		await clear_fx()
	return true


func volleys():
	app.reset()
	app.running = true
	app.close_menu()
	var old: int = app.options.ambience
	app.set_option("ambience", 0)
	step(.5)
	meter.clear_buffer()
	app.play_fx("march")
	only("march")
	await measure("Приказ о походе")
	await clear_fx()
	var g = app.game
	var town: int = g.capital(1)
	var start: int = g.capital(0)
	g.s.t = 60
	check(g.act(0, Game.TREATY, 1, g.treaties.WAR), "Перед осадой объявлена война")
	g.start_job(0, Game.ATTACK, town, Game.SIEGE, {
		"a": start, "time": 15, "power": 12, "u": 5, "siege": 1, "guns": 1
	})
	var j: Dictionary = g.s.jobs[0]
	app.sea.focus = g.positions[town]
	app.sea.zoom = 3.
	app.sea.change()
	var last := ""
	var close_db := -80.
	for n in mix.Battle.VOLLEY_TIMES.size():
		var when: float = j.clash + mix.Battle.VOLLEY_TIMES[n] * (j.end - j.clash) / 6.
		g.s.t = floori(when)
		app.frac = when - g.s.t - .025
		step(.8)
		check(voices().is_empty(), "До вспышки тихо")
		app.frac += .05
		if n == 2:
			app.sea.detail = .20
		meter.clear_buffer()
		step(.05)
		var take := "volley" if (town + j.start + n) % 2 == 0 else "volley_far"
		check(last != take, "Соседние залпы звучат по-разному")
		last = take
		if only(take):
			if n == 0:
				close_db = voices()[0].volume_db
			if n == 2:
				check(voices()[0].volume_db < close_db - 10., "Обзор приглушает залпы")
		await measure("Залп %d" % (n + 1))
		await clear_fx()
		step(.6)
		check(voices().is_empty(), "Повторный снимок не дублирует залп")
	# One pass per branch. Seeking back only establishes a baseline.
	for mode in ["paused", "effects", "far", "cart", "skip"]:
		g.s.t = j.clash
		app.frac = .02
		app.sea.focus = g.positions[start if mode == "far" else town]
		app.sea.zoom = 4.8
		app.sea.change()
		step(.6)
		app.paused = mode == "paused"
		var level: int = app.options.effects
		if mode == "effects":
			app.set_option("effects", 0)
		j.guns = 0 if mode == "cart" else 1
		g.s.t += 2 if mode == "skip" else 0
		app.frac = .5
		step(.5)
		app.paused = false
		app.set_option("effects", level)
		step(.1)
		check(voices().is_empty(), "Нет ложного залпа " + mode)
	app.set_option("ambience", old)
	await clear_fx()
	return true


func arrivals():
	app.reset()
	app.running = true
	app.close_menu()
	var g = app.game
	var pos: Vector2 = g.positions[g.capital(app.me)]
	app.sea.focus = pos
	app.sea.zoom = 2.
	app.sea.change()
	step(4.)
	var work := {"f": app.me, "pos": pos, "end": 1}
	var ship := {"f": app.me, "p": pos, "pay": 2, "paid_on": 2}
	g.s.works.append(work)
	g.s.fleet.append(ship)
	g.s.t = 1
	step(.6)
	only("wood")
	await clear_fx()
	step(.6)
	check(voices().is_empty(), "Завершение стройки звучит один раз")
	g.s.t = 2
	step(.8)
	only("coin")
	await clear_fx()
	ship.paid_on = 3
	g.s.t = 3
	step(1.)
	check(voices().is_empty(), "Второй корабль не создаёт частый звон")
	ship.f = 1
	ship.paid_on = 4
	g.s.t = 4
	step(6.)
	check(voices().is_empty(), "Чужой груз не озвучивает доход игрока")
	work.upgrade_end = 5
	g.s.t = 5
	step(.8)
	only("wood")
	await clear_fx()
	return true


func attack():
	var g = app.game
	var enemy := 1 - int(app.me)
	g.start_job(enemy, Game.ATTACK, g.capital(app.me), 0, {
		"a": g.capital(enemy), "time": 20, "power": 9, "u": 5
	})
	app.observe()


func alerts():
	# Seed the state normally seen by observe() on a host. No sockets or RPCs.
	app.reset()
	app.running = true
	app.net.mode = app.net.HOST
	app.game.s.beacon = true
	app.open_menu("pause")
	step(2.)
	check(not app.paused, "Меню ведущего не ставит матч на паузу")
	meter.clear_buffer()
	attack()
	app.observe()
	var pitch := 0.
	if only("bell"):
		pitch = voices()[0].pitch_scale
	await measure("Отдельно атака")
	await clear_fx()
	app.game.s.jobs.clear()
	step(3.)
	meter.clear_buffer()
	app.game.s.who[Game.BEACON] = 1
	app.observe()
	app.observe()
	if only("signal"):
		var signal_player := voices()[0]
		check(
			signal_player.stream != mix.sounds.bell or not is_equal_approx(signal_player.pitch_scale, pitch),
			"Маяк отличается от атаки звуком или высотой"
		)
	await measure("Отдельно Маяк")
	await clear_fx()
	step(3.)
	app.observe()
	check(voices().is_empty(), "Повтор снимка после задержки не повторяет тревогу")
	app.close_menu()
	return true


func pacing():
	app.running = true
	app.net.mode = app.net.SOLO
	app.close_menu()
	app.paused = false
	app.last_attack = -1
	app.battle_until = 0.
	app.set_option("music", app.DEFAULTS.music)
	# Get past any earlier scene irrespective of the randomly chosen intro.
	step(mix.REST + 120.)
	if not mix.music.playing:
		step(mix.REST + 120.)
	var heard: String = mix.last_track
	check(mix.music.playing, "Карта получает музыку после паузы")
	app.set_option("music", 0)
	step(mix.REST + 60.)
	check(mix.music.stream_paused and mix.last_track == heard, "Без звука композиция ждёт")
	app.set_option("music", app.DEFAULTS.music)
	step(.1)
	check(not mix.music.stream_paused and mix.last_track == heard, "Возвращаемся к тому же фрагменту")
	mix.music.stop()
	step(.1)
	app.running = false
	app.open_menu("title")
	step(2.)
	check(not mix.music.playing, "Возврат в меню не начинает музыку заново")
	app.running = true
	app.close_menu()
	app.paused = false
	app.game.s.t = 90 if heard == "night" else 10
	step(71.)
	check(not mix.music.playing, "До 75 секунд звучит сам мир")
	step(330.)
	check(not mix.music.playing, "Раннего повтора нет и через 400 секунд")
	app.set_option("spaced_music", false)
	step(.1)
	check(mix.music.playing, "Укороченные паузы применяются во время игры")
	app.set_option("spaced_music", true)
	mix.music.stop()
	step(.1)
	return true


func matches():
	# Recreate the local view of three matches without starting a transport.
	for mode in [app.net.SOLO, app.net.HOST, app.net.CLIENT]:
		app.set_option("music", 0)
		app.running = false
		step(.1)
		app.reset()
		app.net.mode = mode
		app.running = true
		app.me = int(mode == app.net.CLIENT)
		app.close_menu()
		app.game.s.t = 90 if mode == app.net.HOST else 10
		app.paused = false
		app.last_attack = -1
		app.battle_until = 0.
		app.sea.detail = .17
		step(.1)
		step(mix.REST + 1.)
		if mode == app.net.CLIENT:
			app.set_option("effects", 0)
			attack()
			check(voices().is_empty() and app.last_attack >= 0, "У гостя отключены только эффекты")
			app.set_option("effects", app.DEFAULTS.effects)
		check(not mix.music.playing, "При нуле музыки партия начинается без неё")
		app.set_option("music", app.DEFAULTS.music)
		step(.1)
		step(.5)
		var key: String = ["coast", "night", "march"][mode]
		await song(key)
		var normal: float = mix.music.volume_db
		app.sea.detail = 2.5
		step(1.)
		check(is_equal_approx(mix.music.volume_db, normal - 3.), "Вблизи музыка тише / " + key)
		app.open_menu("pause")
		step(1.)
		check(
			app.paused == (mode == app.net.SOLO) and is_equal_approx(mix.music.volume_db, normal - 6.),
			"Меню приглушает музыку, пауза только в соло / " + key
		)
		app.close_menu()
		step(1.)
		if mode != app.net.CLIENT:
			mix.music.stop()
			step(2.)
			check(not mix.music.playing, "Промежуток между композициями")
	return true


func overlap():
	var s: Dictionary = app.game.s
	s.jobs.clear()
	app.observe()
	s.beacon = true
	s.who[Game.BEACON] = app.me
	var normal: float = mix.music.volume_db
	meter.clear_buffer()
	app.tap("news", Vector2.ZERO)
	attack()
	var warning: float = mix.duck_to - app.time
	s.deal += 1
	app.game.draw(app.me)
	app.observe()
	var combined: float = mix.duck_to - app.time
	var simultaneous := voices()
	var streams := simultaneous.map(func(player): return player.stream)
	check(
		streams == [mix.sounds.tap, mix.sounds.bell, mix.sounds.signal, mix.sounds.deal],
		"Гость слышит нажатие, атаку, Маяк и раздачу по одному разу"
	)
	for key in ["tap", "bell", "signal", "deal"]:
		app.play_fx(key)
	check(voices() == simultaneous, "Повторные сигналы отфильтрованы отдельно для каждой группы")
	step(.4)
	check(is_equal_approx(mix.music.volume_db, normal - 7.), "Музыка уступает тревоге 7 дБ")
	await measure("Одновременные оповещения и музыка")
	step(1.6)
	check(
		is_equal_approx(mix.music.volume_db, normal - 7.),
		"Раздача не прерывает приглушение (тревога %.1f с, вместе %.1f с)" % [warning, combined]
	)
	step(1.5)
	check(is_equal_approx(mix.music.volume_db, normal), "Музыка вернулась после тревоги")
	await clear_fx()
	var levels := ["volume", "music", "effects"]
	for channel in levels:
		app.set_option(channel, 100)
	step(1.)
	meter.clear_buffer()
	for key in ["tap", "wood", "coin", "bell", "signal", "deal"]:
		app.play_fx(key)
	step(.4)
	check(voices().size() == 6, "Шесть разных групп эффектов при максимальной громкости")
	await measure("Эффекты и музыка при 100%")
	await clear_fx()
	for channel in levels:
		app.set_option(channel, app.DEFAULTS[channel])
	return true


func silence():
	app.set_option("ambience", app.DEFAULTS.ambience)
	app.sea.focus = Vector2(129, 237)
	app.sea.zoom = 4.
	app.sea.change()
	step(25.)
	meter.clear_buffer()
	app.play_fx("bell")
	check(
		mix.music.playing and not voices().is_empty() and not voices("ambience").is_empty(),
		"Перед выключением звучат все три канала"
	)
	await measure("Перед выключением")
	app.open_menu("settings")
	app.tap("settings_audio", Vector2.ZERO)
	app.tap("toggle_sound", Vector2.ZERO)
	step(.1)
	meter.clear_buffer()
	var before := voices().size()
	app.play_fx("coin")
	check(not app.audible and persisted() and mix.music.stream_paused, "Выключатель сохранён, музыка остановлена")
	check(voices().size() == before, "При выключенном звуке новый эффект не создаётся")
	await measure("Общий выключатель во время тревоги", true)
	# Start from an enabled in-memory setting without overwriting the saved mute.
	app.options.sound = true
	app.apply_options()
	app.load_options()
	app.close_menu()
	step(30.)
	meter.clear_buffer()
	app.play_fx("signal")
	await measure("Тишина после перезагрузки настроек", true)
	app.set_option("sound", true)
	step(1.)
	app.play_fx("bell")
	app.set_option("volume", 0)
	step(2.)
	meter.clear_buffer()
	app.play_fx("tap")
	await measure("Общая громкость 0%", true)
	app.set_option("volume", app.DEFAULTS.volume)
	step(.5)
	check(mix.music.playing and not mix.music.stream_paused, "Возврат громкости возобновляет музыку")
	return true


func run():
	if (
		DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy"
		or "--silent" in OS.get_cmdline_user_args()
		or ProjectSettings.get_setting("audio/driver/enable_input", false)
	):
		printerr("Use --headless --audio-driver Dummy, no --silent and no input")
		quit(1)
		return
	if not isolate_profile():
		quit(1)
		return
	# Keep integrations off even on a developer machine configured for online play.
	for key in ["TIDE_DIRECTORY", "TIDE_DIRECTORY_CA", "TIDE_STEAM_APP_ID", "TIDE_DISCORD_ID"]:
		OS.unset_environment(key)
	ProjectSettings.set_setting("tide/directory/url", "")
	ProjectSettings.set_setting("tide/steam/application_id", 0)
	Engine.max_fps = 120
	app = load("res://main.tscn").instantiate()
	if not app.get_script() or not app.get_script().can_instantiate() or (
		ProjectSettings.globalize_path(app.PREFS) != profile.path_join("interface.cfg")
	):
		printerr("Cannot load main.gd with isolated preferences")
		app.free()
		failed += 1
		return finish()
	root.add_child(app)
	app.set_process(false)
	app.hide()
	mix = app.soundscape
	meter.buffer_length = 1.
	var slot := AudioServer.get_bus_effect_count(0)
	AudioServer.add_bus_effect(0, meter)
	for probe in [title, camera, orders, volleys, arrivals, alerts, pacing, matches, overlap, silence]:
		if not await probe.call():
			check(false, "Не завершён сценарий " + str(probe))
			break
	app.net.mode = app.net.SOLO
	await clear_fx()
	mix.music.stream_paused = false
	mix.music.stop()
	AudioServer.remove_bus_effect(0, slot)
	app.queue_free()
	await create_timer(.15).timeout
	finish()
