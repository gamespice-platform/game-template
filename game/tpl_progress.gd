extends "res://addons/gs_stats/runtime/gs_stats_player_progress.gd"

## What this game keeps for each player: two stats, two achievements and one leaderboard.
## Change these to your game's. GameSpice Stats does the counting and the reporting; see the
## class it extends for the rest (ranks, head-to-head, hit zones).

const COINS := &"tpl.coins"
const BEST := &"tpl.best_score"

## The board id is what the site shows the entries under.
const BOARD := &"tpl_coins"

var boards: GSLeaderboardManager = null


func _label() -> String:
	return "tpl"


func _make_schema() -> GSStatsSchema:
	var out := GSStatsSchema.new()
	add_def(out, COINS, GSStatsDef.Kind.COUNTER, "Coins collected", "coins", true)
	add_def(out, BEST, GSStatsDef.Kind.BEST, "Best score", "coins", true)
	return out


func _make_catalogue() -> Object:
	var out := GSAchievementCatalogue.new()
	out.achievements.append(_achievement(&"tpl.first_coin", "First coin", "Collect a coin.", 5,
		GSAchievementRule.make(COINS, 1.0, GSAchievementRule.Op.AT_LEAST, GSAchievementRule.Merge.SUM)))
	out.achievements.append(_achievement(&"tpl.hoarder", "Hoarder", "Collect 100 coins.", 25,
		GSAchievementRule.make(COINS, 100.0, GSAchievementRule.Op.AT_LEAST, GSAchievementRule.Merge.SUM)))
	return out


static func _achievement(id: StringName, title: String, about: String, points: int,
		rule: GSAchievementRule) -> GSAchievement:
	var out := GSAchievement.make(id, title, [rule] as Array[GSAchievementRule])
	out.description = about
	out.points = points
	return out


func setup(directory: String, report: bool) -> GSResult:
	boards = GSLeaderboardManager.new()
	boards.name = "Leaderboards"
	add_child(boards)
	var board := GSLeaderboardDef.make(BOARD, GSLeaderboardDef.Kind.SCORE)
	board.publish = true
	var defined := boards.define(board)
	if not defined.ok:
		return defined
	return super(directory, report)


## One pickup: [param amount] just collected, [param score] the round's total.
func collected(player_id: StringName, amount: int, score: int) -> void:
	var body := _body(player_id)
	if body == null or bool(body.get("is_bot")):
		return
	record(player_id, COINS, float(amount))
	record(player_id, BEST, float(score))
	_submit(_key(player_id), str(body.get("display_name")), score)


func _submit(key: StringName, player_name: String, score: int) -> void:
	var filed: GSResult = await boards.submit_async(BOARD, {}, key, player_name, float(score))
	if not filed.ok:
		GSLog.debug("tpl.progress", "a score was not filed", {"why": filed.error.message})


func _body(player_id: StringName) -> Object:
	return players.get(String(player_id).to_int())


## `stats_report`: the leaderboard reports exactly when the stats can.
func set_reporting(on: bool) -> GSResult:
	boards.reporter.client = GSRegistry.get_service(&"gs_backbone_client")
	boards.report_to_backbone = on and boards.reporter.is_available()
	return super(on)
