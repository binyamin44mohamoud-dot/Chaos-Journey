extends Node

const DOMAIN = "https://6els1c8g.api.lootlocker.com"
const IDS = [39575,39576,39577,39578,39574]
const NAMES = ["Forest","Frozen Mountains","Grassland","Desert","Full Game"]
# Paste the client Game API key here locally before exporting. Never use a Server API key.
const GAME_KEY = "dev_05af2be0a8bd4000859708b3a95d6920"
var last_failed := false
var token := ""
var player_id := ""
var map_ms := 0
var total_ms := 0
var full_run := false
var next_stage := 0

func format_time(ms: int) -> String:
	return "%02d:%02d.%03d" % [int(ms/60000),int(ms/1000)%60,ms%1000]

func request_api(path: String, method: int, data: Dictionary = {}) -> Dictionary:
	last_failed = false
	var http := HTTPRequest.new()
	add_child(http)
	http.timeout = 12.0
	var headers := PackedStringArray(["Content-Type: application/json"])
	if not token.is_empty(): headers.append("x-session-token: "+token)
	var err := http.request(DOMAIN+path,headers,method,JSON.stringify(data) if method != HTTPClient.METHOD_GET else "")
	if err != OK:
		last_failed = true
		http.queue_free()
		return {}
	var result: Array = await http.request_completed
	http.queue_free()
	if result[0] != HTTPRequest.RESULT_SUCCESS or result[1] < 200 or result[1] >= 300:
		last_failed = true
		if result[1] == 401: token = ""
		return {}
	var parsed = JSON.parse_string(result[3].get_string_from_utf8())
	return parsed if parsed is Dictionary else {}

func login() -> bool:
	if not token.is_empty(): return true
	if GAME_KEY.is_empty():
		last_failed = true
		return false
	var cfg := ConfigFile.new()
	cfg.load("user://leaderboard.cfg")
	var identifier := str(cfg.get_value("guest","identifier",""))
	var body := {"game_key":GAME_KEY,"game_version":"1.0.0"}
	if not identifier.is_empty(): body["player_identifier"] = identifier
	var result := await request_api("/game/v2/session/guest",HTTPClient.METHOD_POST,body)
	token = str(result.get("session_token",""))
	player_id = str(result.get("player_id",""))
	if token.is_empty(): return false
	cfg.set_value("guest","identifier",result.get("player_identifier",identifier))
	cfg.save("user://leaderboard.cfg")
	return true

func submit(stage: int, ms: int, nickname: String) -> bool:
	if ms <= 0 or nickname.strip_edges().is_empty(): return false
	if not await login(): return false
	await request_api("/game/player/name",HTTPClient.METHOD_PATCH,{"name":nickname.left(24)})
	if last_failed:
		if not token.is_empty(): return false
		if not await login(): return false
		await request_api("/game/player/name",HTTPClient.METHOD_PATCH,{"name":nickname.left(24)})
		if last_failed: return false
	var result := await request_api("/game/leaderboards/%d/submit" % IDS[stage],HTTPClient.METHOD_POST,{"score":ms,"member_id":player_id})
	if last_failed and token.is_empty():
		if not await login(): return false
		result = await request_api("/game/leaderboards/%d/submit" % IDS[stage],HTTPClient.METHOD_POST,{"score":ms,"member_id":player_id})
	return not last_failed and not result.is_empty()

func rankings(stage: int) -> Array:
	if not await login(): return []
	var result := await request_api("/game/leaderboards/%d/list?count=100" % IDS[stage],HTTPClient.METHOD_GET)
	if last_failed and token.is_empty():
		if not await login(): return []
		result = await request_api("/game/leaderboards/%d/list?count=100" % IDS[stage],HTTPClient.METHOD_GET)
	var items = result.get("items", [])
	return items if items is Array else []

func record(stage: int, ms: int):
	var cfg := ConfigFile.new()
	cfg.load("user://leaderboard.cfg")
	var old := int(cfg.get_value("best",str(stage),0))
	if old == 0 or ms < old:
		cfg.set_value("best",str(stage),ms)
		cfg.save("user://leaderboard.cfg")

func submission_panel(parent: Node, stage: int, ms: int, full_ms: int):
	var center := CenterContainer.new()
	parent.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var stack := VBoxContainer.new()
	stack.custom_minimum_size.x = 360
	center.add_child(stack)
	var heading := Label.new()
	heading.text = "WORLD CLEARED!\n"+NAMES[stage]+" — "+format_time(ms)
	if full_ms > 0: heading.text += "\nFull game — "+format_time(full_ms)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size",28)
	stack.add_child(heading)
	var name_input := LineEdit.new()
	name_input.placeholder_text = "Nickname (not your real name)"
	name_input.max_length = 24
	stack.add_child(name_input)
	var status := Label.new()
	stack.add_child(status)
	var send := Button.new()
	send.text = "SUBMIT SCORE"
	stack.add_child(send)
	var skip := Button.new()
	skip.text = "CONTINUE / SKIP"
	stack.add_child(skip)
	send.pressed.connect(func():
		if name_input.text.strip_edges().is_empty():
			status.text = "Enter a nickname first."
			return
		send.disabled = true
		name_input.editable = false
		var nickname := name_input.text.strip_edges()
		status.text = "Submitting..."
		var ok := await submit(stage,ms,nickname)
		if not is_instance_valid(center) or center.is_queued_for_deletion(): return
		if full_ms > 0:
			var full_ok := await submit(4,full_ms,nickname)
			ok = ok and full_ok
		if not is_instance_valid(center) or center.is_queued_for_deletion(): return
		status.text = "Score submitted!" if ok else "Unavailable. Local best saved."
		send.disabled = ok
		name_input.editable = not ok)
	await skip.pressed
	center.queue_free()

func personal_best(stage: int) -> String:
	var cfg := ConfigFile.new()
	cfg.load("user://leaderboard.cfg")
	var ms := int(cfg.get_value("best",str(stage),0))
	return format_time(ms) if ms > 0 else "Not completed"
