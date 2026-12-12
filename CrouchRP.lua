script_name('CrouchRP')
script_author('you')
script_version('1.0')

local bit = require 'bit'
local sampev = require 'lib.samp.events'

local WINDOW = 0.7
local JUMP_WINDOW = 0.5
local RUN_SPEED = 2.0
local DMG_ANTIFLOOD = 3.5
local PUNCH_ANTIFLOOD = 3.5
local JUMP_ANTIFLOOD = 3.5
local BULLET_WAIT = 0.15
local USE_SWING_DETECT = true

local crouch_down_phrases = {
    "/me плавно присел на корточки, опираясь руками на колени",
    "/me опустился на корточки, внимательно глядя перед собой",
    "/me присел на корты, скрестив руки на коленях"
}

local crouch_up_phrases = {
    "/me поднялся с корточек и отряхнул штаны",
    "/me плавно встал с корточек в полный рост",
    "/me поднялся на ноги, расправив плечи"
}

local damage_phrases = {
    "/me отряхнулся, чтобы приглушить боль и снизить болевой порог",
    "/me встряхнулся всем телом, стараясь перебороть боль",
    "/me стиснул зубы и встряхнулся, притупляя болевые ощущения",
    "/me резко встряхнул плечами, пытаясь унять боль от удара",
    "/me мотнул головой и отряхнулся, заставляя себя не чувствовать боль",
    "/me шумно выдохнул и встряхнулся, снижая болевой порог"
}

local bullet_phrases = {
    "/me схватился за место пулевого ранения, стиснув зубы от боли",
    "/me поморщился от пулевого ранения и прижал рану рукой",
    "/me вздрогнул от попадания пули, пытаясь перебороть жгучую боль",
    "/me зажал пулевое ранение ладонью, стараясь не потерять самообладание",
    "/me резко выдохнул, почувствовав жжение от пулевого ранения",
    "/me прижал руку к месту попадания пули, превозмогая боль"
}

local punch_phrases = {
    "/me сжал кулак и резко ударил противника",
    "/me сделал короткий замах и нанёс удар кулаком",
    "/me перенёс вес на ногу и мощно ударил кулаком",
    "/me стиснул зубы и выбросил кулак вперёд",
    "/me развернул корпус и нанёс резкий удар рукой",
    "/me выдохнул и со всей силы ударил кулаком"
}

local jump_phrases = {
    "/me резко оттолкнулся ногами и подпрыгнул",
    "/me присел на мгновение и мощно прыгнул вверх",
    "/me оттолкнулся от земли и прыгнул вперёд",
    "/me собрался и сделал резкий прыжок",
    "/me пружинисто подпрыгнул, оттолкнувшись от земли"
}

local runjump_phrases = {
    "/me разбежался и мощно прыгнул вперёд",
    "/me набрал скорость и сделал длинный прыжок с разбега",
    "/me на бегу сильно оттолкнулся от земли и прыгнул",
    "/me разогнался и оттолкнулся ногой, взлетая в прыжке",
    "/me с разбега оттолкнулся от земли и прыгнул вперёд"
}

local punch_anims = {
    "FIGHTA_1", "FIGHTA_2", "FIGHTA_3", "FIGHTA_M", "FIGHTA_G",
    "FIGHTB_1", "FIGHTB_2", "FIGHTB_3", "FIGHTB_G",
    "FIGHTC_1", "FIGHTC_2", "FIGHTC_3", "FIGHTC_M",
    "FIGHTD_1", "FIGHTD_2", "FIGHTD_3", "FIGHTD_G"
}

local lastDown, lastUp, lastDmg, lastBul, lastPunch, lastJump, lastRunJump = 0, 0, 0, 0, 0, 0, 0
local cPressedAt = nil
local spacePressedAt = nil
local spaceWithShift = false
local shiftDown = false
local lastDmgSend = 0
local lastPunchSend = 0
local lastJumpSend = 0
local hitAt = nil
local bulletAt = nil
local punchFlag = false

local function pickPhrase(list, last)
    if #list == 1 then return 1 end
    local i
    repeat i = math.random(#list) until i ~= last
    return i
end

local function registerHit()
    if not hitAt then hitAt = os.clock() end
end

local function isPunching()
    for i = 1, #punch_anims do
        if isCharPlayingAnim(PLAYER_PED, punch_anims[i]) then
            return true
        end
    end
    return false
end

addEventHandler('onWindowMessage', function(msg, wparam, lparam)
    local isShift = (wparam == 0x10 or wparam == 0xA0 or wparam == 0xA1)

    if msg == 0x100 then
        if isShift then
            shiftDown = true
        elseif bit.band(lparam, 0x40000000) == 0 then
            if wparam == 0x43 then
                cPressedAt = os.clock()
            elseif wparam == 0x20 then
                spacePressedAt = os.clock()
                spaceWithShift = shiftDown
                    and (getCharSpeed(PLAYER_PED) or 0) >= RUN_SPEED
            end
        end
    elseif msg == 0x101 then
        if isShift then shiftDown = false end
    end
end)

function sampev.onSendTakeDamage(playerId, damage, weapon, bodypart)
    registerHit()
    if weapon and weapon >= 22 and weapon <= 38 then
        bulletAt = os.clock()
    end
end

function sampev.onBulletSync(playerId, data)
    if data.targetType == 1 then
        local ok, myId = sampGetPlayerIdByCharHandle(PLAYER_PED)
        if ok and data.targetId == myId then
            bulletAt = os.clock()
            registerHit()
        end
    end
end

function sampev.onSendGiveDamage(playerId, damage, weapon, bodypart)
    if weapon == 0 then
        punchFlag = true
    end
end

function main()
    while not isSampAvailable() do wait(100) end
    math.randomseed(os.time())

    sampAddChatMessage("{66CCFF}[CrouchRP]{FFFFFF} Скрипт загружен. Корточки на {FFD700}C{FFFFFF}, отыгровка урона, ударов и прыжков включена.", -1)

    local lastState = isCharDucking(PLAYER_PED)
    local lastHP = getCharHealth(PLAYER_PED)
    local wasPunching = false
    local wasInAir = false

    while true do
        wait(0)

        local hp = getCharHealth(PLAYER_PED)

        if hp < lastHP and hp > 0 then
            registerHit()
        end
        lastHP = hp

        if hitAt and (os.clock() - hitAt) >= BULLET_WAIT then
            local isBullet = bulletAt and bulletAt >= hitAt - 0.5
            hitAt = nil
            bulletAt = nil

            if hp > 0
                and not isCharInAnyCar(PLAYER_PED)
                and (os.clock() - lastDmgSend) >= DMG_ANTIFLOOD then
                if isBullet then
                    lastBul = pickPhrase(bullet_phrases, lastBul)
                    sampSendChat(bullet_phrases[lastBul])
                else
                    lastDmg = pickPhrase(damage_phrases, lastDmg)
                    sampSendChat(damage_phrases[lastDmg])
                end
                lastDmgSend = os.clock()
            end
        end

        if USE_SWING_DETECT then
            local punching = (hp > 0)
                and not isCharInAnyCar(PLAYER_PED)
                and getCurrentCharWeapon(PLAYER_PED) == 0
                and isPunching()

            if punching and not wasPunching then
                punchFlag = true
            end
            wasPunching = punching
        end

        if punchFlag then
            punchFlag = false
            if hp > 0
                and not isCharInAnyCar(PLAYER_PED)
                and not sampIsChatInputActive()
                and not sampIsDialogActive()
                and (os.clock() - lastPunchSend) >= PUNCH_ANTIFLOOD then
                lastPunch = pickPhrase(punch_phrases, lastPunch)
                sampSendChat(punch_phrases[lastPunch])
                lastPunchSend = os.clock()
            end
        end

        if isCharInAnyCar(PLAYER_PED) or hp <= 0 then
            spacePressedAt = nil
            wasInAir = false
        else
            local inAir = isCharInAir(PLAYER_PED)
            local launching = isCharPlayingAnim(PLAYER_PED, "JUMP_LAUNCH")
            local takeoff = launching or (inAir and not wasInAir)
            wasInAir = inAir

            if spacePressedAt then
                if (os.clock() - spacePressedAt) > JUMP_WINDOW then
                    spacePressedAt = nil
                elseif takeoff then
                    spacePressedAt = nil

                    if not sampIsChatInputActive()
                        and not sampIsDialogActive()
                        and not isCharInWater(PLAYER_PED)
                        and (os.clock() - lastJumpSend) >= JUMP_ANTIFLOOD then
                        if spaceWithShift then
                            lastRunJump = pickPhrase(runjump_phrases, lastRunJump)
                            sampSendChat(runjump_phrases[lastRunJump])
                        else
                            lastJump = pickPhrase(jump_phrases, lastJump)
                            sampSendChat(jump_phrases[lastJump])
                        end
                        lastJumpSend = os.clock()
                    end
                end
            end
        end

        if isCharInAnyCar(PLAYER_PED) then
            lastState = false
            cPressedAt = nil
        else
            local ducking = isCharDucking(PLAYER_PED)

            if ducking ~= lastState then
                lastState = ducking

                if cPressedAt and (os.clock() - cPressedAt) <= WINDOW then
                    cPressedAt = nil

                    if ducking then
                        lastDown = pickPhrase(crouch_down_phrases, lastDown)
                        sampSendChat(crouch_down_phrases[lastDown])
                    else
                        lastUp = pickPhrase(crouch_up_phrases, lastUp)
                        sampSendChat(crouch_up_phrases[lastUp])
                    end
                end
            end
        end
    end
end