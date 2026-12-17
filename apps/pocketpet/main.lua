local SAVE_FILE = "hero.dat"
local MENU = {"Hero", "Feed", "Rest", "Train", "Adventure"}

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
local message = "A new journey begins."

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
end

local function load()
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

local function bar(x, y, label, value)
  unidex.text(x, y, label, "small")
  unidex.rect(x + 48, y + 1, 82, 7)
  if value > 0 then
    unidex.fill(x + 49, y + 2, math.floor(80 * value / 100), 5)
  end
  unidex.text(x + 136, y, tostring(value) .. "%", "small")
end

local function draw_home()
  unidex.header("PocketPet", "Lv." .. tostring(hero.level))
  unidex.centered(48, hero.name, "medium")
  unidex.centered(68, "THE WANDERER", "small")
  unidex.rect(76, 78, 48, 48)
  unidex.line(88, 97, 100, 85)
  unidex.line(100, 85, 112, 97)
  unidex.line(88, 97, 100, 111)
  unidex.line(100, 111, 112, 97)
  unidex.centered(140, "A small soul, a vast world.", "small")
  unidex.hints("Menu", "Hero", "Status")
end

local function draw_hero()
  unidex.header("Hero", "Lv." .. tostring(hero.level))
  unidex.text(12, 31, hero.name .. " / " .. hero.class, "small")
  bar(12, 52, "HP", hero.hp)
  bar(12, 72, "Hunger", hero.hunger)
  bar(12, 92, "Energy", hero.energy)
  bar(12, 112, "Mood", hero.mood)
  unidex.text(12, 139, "XP: " .. tostring(hero.xp) .. "/100", "small")
  unidex.hints("Back", "Menu", "Status")
end

local function draw_menu()
  unidex.header("Actions", tostring(menu_index) .. "/" .. tostring(#MENU))
  for i, item in ipairs(MENU) do
    local y = 38 + (i - 1) * 23
    if i == menu_index then
      unidex.fill(12, y - 3, 176, 19)
      unidex.text(18, y, "> " .. item, "small", "white")
    else
      unidex.text(18, y, item, "small")
    end
  end
  unidex.hints("Next", "Choose", "Back")
end

local function draw_message()
  unidex.header("PocketPet")
  unidex.wrap(18, 54, 164, message, 5, "small")
  unidex.hints("Home", "OK", "Home")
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
    local action = MENU[menu_index]
    if action == "Hero" then
      screen = "hero"
    elseif action == "Feed" then
      hero.hunger = clamp(hero.hunger + 20, 0, 100)
      hero.mood = clamp(hero.mood + 3, 0, 100)
      show_message(hero.name .. " enjoyed a small meal.")
    elseif action == "Rest" then
      hero.energy = clamp(hero.energy + 25, 0, 100)
      hero.hp = clamp(hero.hp + 5, 0, 100)
      show_message(hero.name .. " feels refreshed.")
    elseif action == "Train" then
      hero.energy = clamp(hero.energy - 10, 0, 100)
      hero.xp = hero.xp + 10
      if hero.xp >= 100 then
        hero.xp = hero.xp - 100
        hero.level = hero.level + 1
        hero.hp = 100
        show_message("Level up! " .. hero.name .. " reached level " .. tostring(hero.level) .. ".")
      else
        show_message("Training complete. +" .. "10 XP.")
      end
    else
      show_message("Adventure mode is coming soon.")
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
