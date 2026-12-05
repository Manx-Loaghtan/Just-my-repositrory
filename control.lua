os.loadAPI("textutils_custom")
local STATE_FILE = "system_state"
local LEVER_SIDE = "bottom"
local RELAY_NAME = "redstone_relay_0"
local RELAY_SIDE = "top"

local TANK_CAPACITIES = {
    ["createpropulsion:platinum_fluid_vessel_block_entity_3"] = 320000,
    ["createpropulsion:platinum_fluid_vessel_block_entity_2"] = 80000,
}

local function getState()
    if fs.exists(STATE_FILE) then
        local f = fs.open(STATE_FILE, "r")
        local state = f.readLine()
        f.close()
        return state or "STOPPED"
    end
    return "STOPPED"
end

local function setState(state)
    local f = fs.open(STATE_FILE, "w")
    f.write(state)
    f.close()
end

local function getRelay()
    return peripheral.wrap(RELAY_NAME)
end

-- Включить тормоз (подать сигнал)
local function engageBrake()
    local relay = getRelay()
    if relay then
        relay.setOutput(RELAY_SIDE, true)
        print("  [Реле] Тормоз ВКЛ (сигнал подан)")
    end
end

-- Снять тормоз (убрать сигнал)
local function releaseBrake()
    local relay = getRelay()
    if relay then
        relay.setOutput(RELAY_SIDE, false)
        print("  [Реле] Тормоз ВЫКЛ (сигнал снят)")
    end
end

local function getEngines()
    local engines = {}
    peripheral.find("createdieselgenerators:large_diesel_engine_tile_entity", function(name, engine)
        local tanks = engine.tanks()
        local fuel = 0
        local capacity = 1000
        if type(tanks) == "table" and #tanks > 0 then
            fuel = tanks[1].amount or 0
        end
        local percent = math.floor(fuel / capacity * 100)
        table.insert(engines, {
            name = name,
            fuel = fuel,
            capacity = capacity,
            percent = percent
        })
    end)
    return engines
end

local function getTanks()
    local tanks = {}
    peripheral.find("createpropulsion:platinum_fluid_vessel_block_entity", function(name, tank)
        local tankData = tank.tanks()
        local fuel = 0
        local capacity = 1000
        local fuelName = "неизвестно"
        if type(tankData) == "table" and #tankData > 0 then
            fuel = tankData[1].amount or 0
            fuelName = tankData[1].name or "неизвестно"
            if type(fuelName) == "string" then
                fuelName = fuelName:match(":(.+)$") or fuelName
            end
        end
        if TANK_CAPACITIES[name] then
            capacity = TANK_CAPACITIES[name]
        end
        local percent = math.floor(fuel / capacity * 100)
        table.insert(tanks, {
            name = name,
            fuel = fuel,
            capacity = capacity,
            percent = percent,
            fuelName = fuelName
        })
    end)
    
    -- Сортировка: больший бак первый
    table.sort(tanks, function(a, b)
        return a.capacity > b.capacity
    end)
    
    return tanks
end

local function updateMonitor(state)
    local mon = peripheral.wrap("monitor_9")
    if not mon then
        print("⚠ monitor не найден!")
        return
    end
    mon.clear()
    mon.setTextScale(0.5)
    local w, h = mon.getSize()
    
    mon.setTextColor(colors.yellow)
    mon.setCursorPos(3, 1)
    mon.write("СОСТОЯНИЕ")
    
    local statusText, statusColor
    if state == "STOPPED" then
        statusText = "ОСТАНОВЛЕНА"
        statusColor = colors.red
    else
        statusText = "РАБОТАЕТ"
        statusColor = colors.green
    end
    
    mon.setTextColor(statusColor)
    mon.setCursorPos(1, 3)
    mon.write("Статус: ")
    mon.setCursorPos(1, 4)
    mon.write(statusText)
    
    mon.setTextColor(colors.white)
    mon.setCursorPos(1, 6)
    mon.write("ДВИГАТЕЛИ:")
    
    local engines = getEngines()
    local y = 8
    for i, engine in ipairs(engines) do
        local color = colors.green
        if engine.percent < 5 then
            color = colors.red
        elseif engine.percent < 20 then
            color = colors.orange
        end
        mon.setTextColor(color)
        mon.setCursorPos(1, y)
        mon.write("Дв. #" .. i .. ": " .. engine.percent .. "%")
        y = y + 1
    end
    
    mon.setTextColor(colors.white)
    mon.setCursorPos(1, y + 1)
    mon.write("ОСНОВНЫЕ БАКИ:")
    y = y + 2
    
    local tanks = getTanks()
    for i, tank in ipairs(tanks) do
        local color = colors.green
        if tank.percent < 10 then
            color = colors.red
        elseif tank.percent < 30 then
            color = colors.orange
        end
        local fuelBuckets = math.floor(tank.fuel / 1000)
        local capacityBuckets = math.floor(tank.capacity / 1000)
        mon.setTextColor(color)
        mon.setCursorPos(1, y)
        mon.write("Бак #" .. i .. ": " .. tank.percent .. "%")
        mon.setCursorPos(1, y + 1)
        mon.write("  " .. fuelBuckets .. "/" .. capacityBuckets .. " вёдер")
        y = y + 2
    end
    
    mon.setTextColor(colors.gray)
    local hintText
    if state == "STOPPED" then
        hintText = "Нажмите рычаг для запуска"
    else
        hintText = "Двигатели работают"
    end
    
    if #hintText > w then
        local lines = textutils_custom.wrap(hintText, w)
        for i, line in ipairs(lines) do
            if h - i >= 0 then
                mon.setCursorPos(1, h - #lines + i)
                mon.write(line)
            end
        end
    else
        mon.setCursorPos(1, h)
        mon.write(hintText)
    end
end

local function clearAllMonitors()
    local monitors = {}
    peripheral.find("monitor", function(name, mon)
        table.insert(monitors, mon)
    end)
    for _, mon in ipairs(monitors) do
        mon.clear()
        mon.setCursorPos(1, 1)
    end
end

local function shutdown()
    print("⚠ Завершение работы...")
    clearAllMonitors()
    engageBrake()
    setState("STOPPED")
    print("✓ Мониторы очищены, тормоз активирован")
end

-- === Основная программа ===
print("=== КОНТРОЛЛЕР СИСТЕМЫ ===")
print()

local relay = getRelay()
if not relay then
    error("Редстоуновое реле '" .. RELAY_NAME .. "' не найдено!")
end
print("✓ Реле найдено: " .. RELAY_NAME)

local state = getState()
print("Загружено состояние: " .. state)

print("→ Синхронизация при запуске...")
engageBrake()
state = "STOPPED"
setState(state)
print("✓ Двигатели остановлены (тормоз активирован)")
print()

updateMonitor(state)

local lastLeverState = false
local lastCheckTime = os.clock()
local CHECK_INTERVAL = 5

local ok, err = pcall(function()
    while true do
        local event = os.pullEvent()
        
        if event == "computer_shutdown" then
            -- Компьютер выключается
            shutdown()
            return  -- выходим из pcall
        end
        
        local currentTime = os.clock()
        
        -- Проверяем рычаг каждые 5 секунд
        if currentTime - lastCheckTime >= CHECK_INTERVAL then
            local leverState = redstone.getInput(LEVER_SIDE)
            
            if leverState and state == "STOPPED" then
                -- Рычаг ВКЛ + система остановлена → запуск
                print("[" .. os.clock() .. "] Рычаг ВКЛ → Запуск")
                releaseBrake()
                state = "RUNNING"
                setState(state)
                print("✓ Двигатели запущены")
                updateMonitor(state)
                
            elseif not leverState and state == "RUNNING" then
                -- Рычаг ВЫКЛ + система работает → остановка
                print("[" .. os.clock() .. "] Рычаг ВЫКЛ → Остановка")
                engageBrake()
                state = "STOPPED"
                setState(state)
                print("✓ Двигатели остановлены")
                updateMonitor(state)
            end
            
            lastCheckTime = currentTime
        end
    end
end)

-- Если программа завершилась с ошибкой, всё равно вызываем shutdown
if not ok then
    print("Ошибка: " .. tostring(err))
    shutdown()
end
