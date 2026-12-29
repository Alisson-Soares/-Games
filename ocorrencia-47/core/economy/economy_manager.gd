class_name EconomyManager
extends Node
## Fonte única de verdade financeira: saldo, reputação com piso anti-espiral da morte e pagamento de contratos.

signal balance_changed(new_balance: int)
signal reputation_changed(new_reputation: float)
signal transaction_completed(amount: int, reason: String)
signal transaction_failed(reason_key: String)

@export var starting_balance: int = 250
@export var starting_reputation: float = 50.0
@export var min_reputation: float = 0.0
@export var max_reputation: float = 100.0
@export var default_cable_fee: int = 30

var balance: int = 250
var reputation: float = 50.0


func _ready() -> void:
	balance = maxi(starting_balance, 0)
	reputation = clampf(starting_reputation, min_reputation, max_reputation)
	balance_changed.emit(balance)
	reputation_changed.emit(reputation)


func can_afford(cost: int) -> bool:
	return balance >= maxi(cost, 0)


func spend(cost: int, reason: String = "") -> bool:
	var clean_cost: int = maxi(cost, 0)
	if not can_afford(clean_cost):
		transaction_failed.emit("economy.insufficient_funds")
		return false
	balance = maxi(balance - clean_cost, 0)
	balance_changed.emit(balance)
	transaction_completed.emit(-clean_cost, reason)
	return true


func earn(amount: int, reason: String = "") -> void:
	var clean_amount: int = maxi(amount, 0)
	if clean_amount <= 0:
		return
	balance = maxi(balance + clean_amount, 0)
	balance_changed.emit(balance)
	transaction_completed.emit(clean_amount, reason)


func apply_mission_payout(tier: StringName, mission: MissionData) -> int:
	var gross: int = 0
	var fee: int = default_cable_fee
	var minimum: int = default_cable_fee
	var rep_delta: float = 0.0

	if mission != null:
		fee = maxi(mission.cable_fee, 0)
		minimum = maxi(mission.reward_minimum, fee)
		match tier:
			&"bonus":
				gross = maxi(mission.reward_bonus, minimum)
				rep_delta = 10.0
			&"reduced":
				gross = maxi(mission.reward_reduced, minimum)
				rep_delta = 2.0
			&"minimum", &"fail":
				gross = minimum
				rep_delta = -4.0
			_:
				gross = maxi(mission.reward_normal, minimum)
				rep_delta = 6.0
	else:
		gross = maxi(100, default_cable_fee)
		rep_delta = 5.0

	# Garante que o jogador nunca saia no negativo e que reward_minimum cubra cable_fee.
	var net_payout: int = maxi(gross - fee, 0)
	earn(net_payout, "mission_payout:%s" % String(tier))
	adjust_reputation(rep_delta)
	return net_payout


func set_balance_debug(value: int) -> void:
	var clamped: int = maxi(value, 0)
	if balance != clamped:
		balance = clamped
		balance_changed.emit(balance)


func adjust_reputation(delta: float) -> void:
	var next_rep: float = clampf(reputation + delta, min_reputation, max_reputation)
	if not is_equal_approx(next_rep, reputation):
		reputation = next_rep
		reputation_changed.emit(reputation)


func get_debug_snapshot() -> Dictionary:
	return {
		"balance": balance,
		"reputation": reputation,
		"default_cable_fee": default_cable_fee,
	}
