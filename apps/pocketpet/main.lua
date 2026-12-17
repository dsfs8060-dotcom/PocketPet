local SAVE_FILE = "hero.dat"
local LANG_FILE = "language.dat"
local LANG = "ru"

local MENU = {
  {ru="Герой", uk="Герой", id="Hero"},
  {ru="Кормить", uk="Годувати", id="Feed"},
  {ru="Отдых", uk="Відпочинок", id="Rest"},
  {ru="Тренировка", uk="Тренування", id="Train"},
  {ru="Приключение", uk="Пригода", id="Adventure"},
  {ru="Язык: RU", uk="Мова: UK", id="Language"}
}

local hero = {
  name = "Wisp",
  class = "Wanderer",
  level = 1,
  hp = 100,
  hunger = 75,
  energy = 80,
  mood = 75,
  xp = 0
}

local screen = "home"
local menu_index = 1
local message = "Путешествие начинается!"

local function tr(ru, uk)
  if LANG == "uk" then return uk end
  return ru
end

local function clamp(value, low, high)
  if value < low then return low end
  if value > high then return high end
  return value
end

local function save()
  local raw = table.concat({
    hero.name, hero.class, hero.level, hero.hp,
    hero.hunger, hero.energy, hero.mood, hero.xp
  }, "|")
  unidex.data.write(SAVE_FILE, raw)
  unidex.data.write(LANG_FILE, LANG)
end

local function load()
  local saved_lang = unidex.data.read(LANG_FILE)
  if saved_lang == "ru" or saved_lang == "uk" then LANG = saved_lang end

  local raw = unidex.data.read(SAVE_FILE)
  if not raw or raw == "" then
    save()
    return
  end

  local fields = {}
  for value in string.gmatch(raw, "([^|]+)") do
    fields[#fields + 1] = value
  end

  if #fields >= 8 then
    hero.name = fields[1]
    hero.class = fields[2]
    hero.level = tonumber(fields[3]) or 1
    hero.hp = tonumber(fields[4]) or 100
    hero.hunger = tonumber(fields[5]) or 75
    hero.energy = tonumber(fields[6]) or 80
    hero.mood = tonumber(fields[7]) or 75
    hero.xp = tonumber(fields[8]) or 0
  end
end

local function draw_bar(x, y, label, value)
  unidex.text(x, y, label, "small")
  unidex.rect(x + 55, y - 7, 91, 9)
  local width = math.floor(87 * clamp(value, 0, 100) / 100)
  if width > 0 then unidex.fill(x + 57, y - 5, width, 5) end
  unidex.text(x + 151, y, tostring(value), "tiny")
end

local function draw_wisp(cx, top)
  -- Original monochrome pixel creature, designed for the 200x200 panel.
  unidex.fill(cx - 13, top + 8, 26, 7)
  unidex.fill(cx - 19, top + 15, 38, 20)
  unidex.fill(cx - 15, top + 35, 30, 9)
  unidex.fill(cx - 9, top + 44, 18, 5)
  -- Eyes and a small glowing core are left white.
  unidex.fill(cx - 10, top + 21, 6, 7, "white")
  unidex.fill(cx + 4, top + 21, 6, 7, "white")
  unidex.fill(cx - 7, top + 23, 2, 3)
  unidex.fill(cx + 7, top + 23, 2, 3)
  unidex.fill(cx - 3, top + 33, 6, 3, "white")
  -- Floating sparks.
  unidex.fill(cx - 27, top + 12, 3, 3)
  unidex.fill(cx + 24, top + 29, 3, 3)
  unidex.fill(cx + 17, top + 4, 2, 2)
end

local function draw_home()
  unidex.header("POCKETPET", "Lv." .. tostring(hero.level))
  unidex.centered(39, hero.name, "large")
  draw_wisp(100, 48)
  unidex.centered(111, tr("ДУХ-СТРАННИК", "ДУХ-МАНДРІВНИК"), "tiny")
  unidex.rect(12, 121, 176, 25)
  unidex.text(18, 138, "HP", "tiny")
  unidex.fill(39, 130, math.floor(44 * hero.hp / 100), 5)
  unidex.rect(38, 129, 46, 7)
  unidex.text(94, 138, tr("СЫТ", "СИТ"), "tiny")
  unidex.fill(121, 130, math.floor(44 * hero.hunger / 100), 5)
  unidex.rect(120, 129, 46, 7)
  unidex.hints(tr("Меню", "Меню"), tr("Герой", "Герой"), tr("Статус", "Стан"))
end

local function draw_hero()
  unidex.header(tr("ГЕРОЙ", "ГЕРОЙ"), "Lv." .. tostring(hero.level))
  unidex.text(12, 39, hero.name .. " / " .. tr("Странник", "Мандрівник"), "small")
  draw_bar(12, 59, "HP", hero.hp)
  draw_bar(12, 80, tr("Сыт", "Ситість"), hero.hunger)
  draw_bar(12, 101, tr("Энерг.", "Енергія"), hero.energy)
  draw_bar(12, 122, tr("Настр.", "Настрій"), hero.mood)
  unidex.text(12, 151, "XP " .. tostring(hero.xp) .. "/100", "small")
  unidex.hints(tr("Назад", "Назад"), tr("Меню", "Меню"), tr("Статус", "Стан"))
end

local function draw_menu()
  unidex.header(tr("ДЕЙСТВИЯ", "ДІЇ"), tostring(menu_index) .. "/" .. tostring(#MENU))
  for i, item in ipairs(MENU) do
    local y = 35 + (i - 1) * 20
    if i == menu_index then
      unidex.rect(10, y - 13, 180, 18)
      unidex.text(17, y, ">", "small")
      unidex.text(31, y, item[LANG], "small")
    else
      unidex.text(31, y, item[LANG], "small")
    end
  end
  unidex.hints(tr("Далее", "Далі"), tr("Выбрать", "Обрати"), tr("Назад", "Назад"))
end

local function draw_message()
  unidex.header("POCKETPET")
  unidex.wrap(16, 54, 168, message, 5, "small")
  unidex.hints(tr("Домой", "Додому"), tr("OK", "OK"), tr("Домой", "Додому"))
end

function onEnter()
  load()
  screen = "home"
  return "full"
end

function draw()
  if screen == "home" then
    draw_home()
  elseif screen == "hero" then
    draw_hero()
  elseif screen == "menu" then
    draw_menu()
  else
    draw_message()
  end
end

local function show_message(text)
  message = text
  screen = "message"
  save()
end

function onA()
  if screen == "home" then
    screen = "menu"
  elseif screen == "menu" then
    menu_index = menu_index % #MENU + 1
  elseif screen == "hero" then
    screen = "home"
  else
    screen = "home"
  end
  return "full"
end

function onB()
  if screen == "home" then
    screen = "hero"
  elseif screen == "hero" then
    screen = "menu"
  elseif screen == "menu" then
    local action = MENU[menu_index].id
    if action == "Hero" then
      screen = "hero"
    elseif action == "Feed" then
      hero.hunger = clamp(hero.hunger + 20, 0, 100)
      hero.mood = clamp(hero.mood + 3, 0, 100)
      show_message(tr("Wisp с удовольствием поел.", "Wisp із задоволенням поїв."))
    elseif action == "Rest" then
      hero.energy = clamp(hero.energy + 25, 0, 100)
      hero.hp = clamp(hero.hp + 5, 0, 100)
      show_message(tr("Wisp восстановил силы.", "Wisp відновив сили."))
    elseif action == "Train" then
      hero.energy = clamp(hero.energy - 10, 0, 100)
      hero.xp = hero.xp + 10
      if hero.xp >= 100 then
        hero.xp = hero.xp - 100
        hero.level = hero.level + 1
        hero.hp = 100
        show_message(tr("Новый уровень! Wisp достиг уровня ", "Новий рівень! Wisp досяг рівня ") .. tostring(hero.level) .. ".")
      else
        show_message(tr("Тренировка завершена. +10 XP.", "Тренування завершено. +10 XP."))
      end
    elseif action == "Adventure" then
      show_message(tr("Приключения скоро откроются.", "Пригоди скоро відкриються."))
    else
      if LANG == "ru" then LANG = "uk" else LANG = "ru" end
      save()
      show_message(tr("Язык изменён на русский.", "Мову змінено на українську."))
    end
  else
    screen = "home"
  end
  save()
  return "full"
end

function onBHold()
  screen = "home"
  return "full"
end

function onBack()
  if screen ~= "home" then
    screen = "home"
    return "full"
  end
  return "exit"
end

function status()
  return hero.name .. " Lv." .. tostring(hero.level) .. " | HP " .. tostring(hero.hp)
end

function tick()
  return nil
end
