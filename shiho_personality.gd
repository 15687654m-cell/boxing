extends RefCounted
## Local reactive personality layer for Shiho. Lines are selected from fight context;
## no network connection or external language model is required.
var game
var dominance := 0.52
var aggression := 0.78
var cooldown := 0.0
var quiet_time := 0.0
var recent_lines: Array[String] = []

const OPENING = [
	"Ну что, мешок шерсти? Сейчас я объясню, кто здесь главный.",
	"Не жди пощады, Рокки. Я сегодня не в настроении.",
	"Смотри на меня, зверюга. Это будет твой самый унизительный раунд.",
	"Давай, показывай, на что способен. Я уже начинаю скучать."
]
const ROUND_START = [
	"Новый раунд. И нет, легче тебе не станет.",
	"Передышка закончилась. А вот твои проблемы — только начинаются.",
	"Вставай в стойку, косолапый. Я ещё даже не разогрелась."
]
const HIT = [
	"Вот так! Запомни, кто здесь задаёт темп.",
	"Лови, мешок шерсти. И не скули.",
	"Хорошо слышно? Это твоя уверенность трещит.",
	"Я попала — ты отступил. Привыкай."
]
const HEAVY_HIT = [
	"На! Вот теперь почувствовал?",
	"Чёрт возьми, красиво вышло. Давай, попробуй ответить!",
	"Так и знала. Ты гораздо мягче, чем выглядишь.",
	"Слышишь звон? Это твоя гордость падает на настил."
]
const DOMINANT_HIT = [
	"На колени, пушистый. Хотя тебе и так там привычно.",
	"Не дёргайся. Я ещё не закончила с тобой.",
	"Ты здесь не соперник. Ты моя разминка.",
	"Смотри на меня, когда проигрываешь."
]
const HURT = [
	"Сука… больно. Ладно. Теперь я действительно злая.",
	"Хороший удар, Рокки. Последний такой, который ты успеешь нанести.",
	"Вот же чёрт… Думаешь, это меня остановит?",
	"О, теперь ты меня разозлил. Зря ты это сделал."
]
const BLOCK = [
	"Слишком предсказуемо. Я видела этот удар заранее.",
	"Вот и стой за лапами. Больше тебе ничего не остаётся.",
	"Пф. Это всё, на что ты способен?",
	"Даже не почувствовала. Попробуй ещё раз, герой."
]
const STRIKE_BLOCKED = [
	"Чёрт, прикрылся. В следующий раз не успеешь.",
	"Прячься за лапами, пока можешь.",
	"Хорошо защищаешься. Посмотрим, как долго выдержишь."
]
const DODGE = [
	"Мимо! Ты дерёшься или воздух обнимаешь?",
	"Слишком медленный. Даже смешно.",
	"Не успел. Попробуй хотя бы смотреть, куда бьёшь."
]
const MISS = [
	"Чёрт, ушёл. В следующий раз не отвертишься.",
	"Промахнулась… бесит. Стой смирно, косолапый!",
	"Не радуйся раньше времени. Я тебя достану."
]
const ROCKY_DOWN = [
	"На полу тебе самое место. Вставай — я ещё не закончила.",
	"Вот и всё? Я ожидала хоть какого-то сопротивления.",
	"Поднимайся, зверюга. Не заставляй меня ждать.",
	"Запомни настил получше. Скоро увидишь его снова."
]
const SHIHO_DOWN = [
	"Чёрт… Встать. Я не позволю этой зверюге меня сломать.",
	"Больно? Отлично. Значит, я ещё в игре.",
	"Не смей считать меня побеждённой. Поднимайся, Шихо!",
	"Вот дерьмо… Я вернусь и заставлю тебя пожалеть."
]
const CONTROL = [
	"Эй, Рокки! Не отвлекайся. Я всё ещё прямо перед тобой.",
	"Что случилось? Уже выдохся, пушистый?",
	"Давай быстрее. Я не собираюсь весь день тебя ждать.",
	"Ты выглядишь так, будто сам не веришь в свою победу."
]
const WIN = [
	"Вот и всё. Я же сказала, кто здесь главный.",
	"Запомни этот бой, Рокки. В следующий раз будет ещё хуже.",
	"Победа. А ты даже не заставил меня улыбнуться.",
	"Ну что, зверюга? Есть что возразить? Нет? Так я и думала."
]
const LOSE = [
	"Это ещё не конец. В следующий раз я тебя достану.",
	"Чёрт. Наслаждайся победой, пока можешь.",
	"Я запомнила каждый удар. Реванш будет совсем другим.",
	"Не зазнавайся, Рокки. Сегодня тебе просто повезло."
]
const DIALOGUE_ENABLED := false

const DRAW = [
	"Ничья? Меня такой результат не устраивает.",
	"Даже не думай праздновать. Мы ещё не закончили.",
	"В следующий раз я не оставлю вопросов."
]

func setup(owner) -> void:
	game = owner

func reset() -> void:
	dominance = 0.52
	aggression = 0.78
	cooldown = 0.0
	quiet_time = 0.0
	recent_lines.clear()
	if game != null and is_instance_valid(game.hud):
		game.hud.clear_shiho_line()

func tick(dt: float) -> void:
	cooldown = maxf(0.0, cooldown - dt)
	if game == null or game.phase != "live" or game.demo or game.practice:
		return
	quiet_time += dt
	if quiet_time >= 17.0 and cooldown <= 0.0:
		quiet_time = 0.0
		_say(CONTROL, 4.0)

func on_round_start(round_number: int) -> void:
	cooldown = 0.0
	quiet_time = 0.0
	if round_number <= 1:
		_say(OPENING, 4.4, true)
	else:
		_say(ROUND_START, 3.8, true)

func on_her_hit(power: float, kind: String) -> void:
	dominance = clampf(dominance + 0.105, 0.0, 1.0)
	aggression = clampf(aggression + 0.018, 0.0, 1.0)
	quiet_time = 0.0
	if dominance >= 0.78:
		_say(DOMINANT_HIT, 3.5)
	elif power >= 5.4 or kind in ["up", "hook"]:
		_say(HEAVY_HIT, 3.5)
	else:
		_say(HIT, 3.4)

func on_her_hurt(power: float, _kind: String) -> void:
	dominance = clampf(dominance - 0.19, 0.0, 1.0)
	aggression = clampf(aggression + 0.14, 0.0, 1.0)
	quiet_time = 0.0
	_say(HURT, 3.9, power >= 5.8)

func on_her_block() -> void:
	dominance = clampf(dominance + 0.045, 0.0, 1.0)
	quiet_time = 0.0
	_say(BLOCK, 3.5)

func on_her_strike_blocked() -> void:
	dominance = clampf(dominance - 0.035, 0.0, 1.0)
	quiet_time = 0.0
	_say(STRIKE_BLOCKED, 3.5)

func on_her_dodge() -> void:
	dominance = clampf(dominance + 0.075, 0.0, 1.0)
	quiet_time = 0.0
	_say(DODGE, 3.4)

func on_her_miss() -> void:
	dominance = clampf(dominance - 0.055, 0.0, 1.0)
	aggression = clampf(aggression + 0.075, 0.0, 1.0)
	quiet_time = 0.0
	_say(MISS, 3.5)

func on_rocky_falls() -> void:
	cooldown = 0.0
	dominance = clampf(dominance + 0.24, 0.0, 1.0)
	quiet_time = 0.0
	_say(ROCKY_DOWN, 4.2, true)

func on_shiho_falls() -> void:
	cooldown = 0.0
	dominance = clampf(dominance - 0.25, 0.0, 1.0)
	quiet_time = 0.0
	_say(SHIHO_DOWN, 4.2, true)

func on_match_end(winner: int) -> void:
	cooldown = 0.0
	if winner == 0:
		dominance = clampf(dominance + 0.2, 0.0, 1.0)
		_say(WIN, 5.0, true)
	elif winner == 1:
		dominance = clampf(dominance - 0.2, 0.0, 1.0)
		_say(LOSE, 5.0, true)
	else:
		_say(DRAW, 4.5, true)

func _say(options: Array, gap: float = 3.5, interrupt: bool = false) -> void:
	if not DIALOGUE_ENABLED:
		return
	if game == null or not is_instance_valid(game.hud):
		return
	if cooldown > 0.0 and (not interrupt or cooldown > 1.0):
		return
	var available: Array[String] = []
	for line in options:
		if not recent_lines.has(line):
			available.append(line)
	if available.is_empty():
		for line in options:
			available.append(line)
	var rng: RandomNumberGenerator = game.rng
	var chosen: String = available[rng.randi_range(0, available.size() - 1)]
	recent_lines.append(chosen)
	if recent_lines.size() > 7:
		recent_lines.pop_front()
	cooldown = maxf(2.3, gap-aggression*0.78)
	quiet_time = 0.0
	game.hud.show_shiho_line(chosen, 4.1)
