extends GutTest

# Never read or replace the autoload's user://progress.cfg.
class IsolatedStore extends "res://scripts/LevelManager.gd":
	var path: String

	func _progress_path() -> String:
		return path


var profile: IsolatedStore


func before_each() -> void:
	profile = IsolatedStore.new()
	profile.path = "user://gut_profile_%s_%s.cfg" % [OS.get_process_id(), profile.get_instance_id()]
	profile._ensure_golden_pass_arrays()


func after_each() -> void:
	if FileAccess.file_exists(profile.path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(profile.path))
	profile.free()


func _reload() -> void:
	var path := profile.path
	profile.free()
	profile = IsolatedStore.new()
	profile.path = path
	profile._load_progress()


func test_negative_transfers_cannot_change_balance() -> void:
	var start := profile.get_coins()
	assert_false(profile.spend_coins(-10))
	assert_eq(profile.get_coins(), start)
	profile.add_coins(-10)
	assert_eq(profile.get_coins(), start)
	assert_false(FileAccess.file_exists(profile.path))


func test_locked_and_invalid_pass_slots_are_not_claimable() -> void:
	assert_false(profile.can_claim_golden_pass_premium(0))
	profile.golden_pass_purchased = true
	for index in [-1, 1, LevelManager.GOLDEN_PASS_TIER_COUNT]:
		assert_false(profile.can_claim_golden_pass_free(index))
		assert_false(profile.can_claim_golden_pass_premium(index))
	assert_false(FileAccess.file_exists(profile.path))


func test_free_reward_already_claimed_when_balance_listener_runs() -> void:
	var start := profile.get_coins()
	var calls := []
	profile.coins_changed.connect(func(_amount):
		if calls.is_empty():
			calls.append(true)
			assert_false(profile.claim_golden_pass_free(0))
	)
	assert_true(profile.claim_golden_pass_free(0))
	assert_eq(calls.size(), 1)
	_reload()
	assert_eq(profile.get_coins(), start + 40)
	assert_eq(profile.claim_all_golden_pass_rewards(), 0)


func test_premium_booster_cannot_be_claimed_twice_by_listener() -> void:
	profile.golden_pass_unlocked_tiers = 2
	profile.golden_pass_purchased = true
	var hammer := LevelManager.BoosterType.HAMMER
	var start := profile.get_booster_count(hammer)
	var calls := []
	profile.boosters_changed.connect(func():
		if calls.is_empty():
			calls.append(true)
			assert_false(profile.claim_golden_pass_premium(1))
	)
	assert_true(profile.claim_golden_pass_premium(1))
	assert_eq(calls.size(), 1)
	_reload()
	assert_eq(profile.get_booster_count(hammer), start + 2)
	assert_false(profile.claim_golden_pass_premium(1))


func test_pass_purchase_is_idempotent_even_inside_balance_listener() -> void:
	var cost := LevelManager.GOLDEN_PASS_PREMIUM_PRICE_COINS
	profile.player_coins = cost * 2
	var calls := []
	profile.coins_changed.connect(func(_amount):
		if calls.is_empty():
			calls.append(true)
			assert_true(profile.purchase_golden_pass_with_coins())
	)
	assert_true(profile.purchase_golden_pass_with_coins())
	assert_eq(calls.size(), 1)
	_reload()
	assert_true(profile.is_golden_pass_purchased())
	assert_eq(profile.get_coins(), cost)


func test_store_purchases_persist_item_and_debit_before_notification() -> void:
	profile.current_level = 6
	var hammer := LevelManager.BoosterType.HAMMER
	var saved := []
	profile.coins_changed.connect(func(amount):
		var cfg := ConfigFile.new()
		assert_eq(cfg.load(profile.path), OK)
		assert_eq(cfg.get_value("progress", "player_coins"), amount)
		assert_eq(cfg.get_value("boosters", "hammer"), profile.get_booster_count(hammer))
		assert_eq(cfg.get_value("prelevel_boosts", "bomb"), profile.get_prelevel_boost_count("bomb"))
		saved.append([amount, profile.get_booster_count(hammer), profile.get_prelevel_boost_count("bomb")])
	)
	assert_true(profile.buy_booster(hammer))
	assert_true(profile.purchase_prelevel_boosts("bomb"))
	assert_eq(saved.size(), 2)
	if saved.size() == 2:
		assert_eq(saved[0], [350, 7, 3])
		assert_eq(saved[1], [250, 7, 6])


func test_one_time_grants_survive_restart() -> void:
	profile.current_level = 14
	profile.ensure_ingame_booster_unlock_bonus_rewards()
	profile.purchase_starter_pack()
	var start := profile.get_coins()
	var counts := profile.booster_counts.duplicate()
	_reload()
	assert_eq(profile.current_level, 14)
	assert_true(profile.is_starter_pack_purchased())
	profile.ensure_ingame_booster_unlock_bonus_rewards()
	profile.purchase_starter_pack()
	assert_eq(profile.get_coins(), start)
	assert_eq(profile.booster_counts, counts)


func test_victory_notifies_only_after_saving_reward_and_next_level() -> void:
	profile.current_level = 3
	var expected := profile.get_coins() + 60
	var notifications := []
	profile.coins_changed.connect(func(balance):
		var cfg := ConfigFile.new()
		assert_eq(cfg.load(profile.path), OK)
		assert_eq(cfg.get_value("progress", "player_coins"), balance)
		assert_eq(cfg.get_value("progress", "current_level"), 4)
		assert_eq(cfg.get_value("progress", "max_unlocked_level"), 4)
		notifications.append(balance)
	)
	profile.level_completed.connect(func(level): notifications.append(level))
	profile.mark_level_completed(60)
	assert_eq(notifications, [expected, 3])
	_reload()
	assert_eq(profile.current_level, 4)
	assert_eq(profile.get_coins(), expected)
