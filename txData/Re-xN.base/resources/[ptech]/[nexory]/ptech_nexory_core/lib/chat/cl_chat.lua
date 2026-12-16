local isRDR = not TerraingridActivate and true or false

local chatInputActive = false
local chatInputActivating = false
local chatLoaded = false
local currentResourceName = GetCurrentResourceName()
local chatOverride = 'ptech_nexory_chat'
local ownerKey = 'nexory:chatProvider'
local owner = GlobalState[ownerKey]
local extensionStarted = GetResourceState(chatOverride) == 'started'

local function extensionReady()
  return owner == chatOverride and extensionStarted
end

local function closeChatInput()
  if not chatInputActive then return end
  chatInputActive = false
  chatInputActivating = false
  SetNuiFocus(false, false)
  SendNUIMessage({ type = 'ON_NEXORY_CHAT_CLOSE' })
end

local function syncChatMode()
  if not chatLoaded then return end
  SendNUIMessage({ type = 'ON_NEXORY_CHAT_MODE', commandOnly = owner == chatOverride })
  if extensionReady() then TriggerEvent(currentResourceName .. ':chatReady') end
end

local function inputAvailable()
  return owner == 'chat' or extensionReady()
end

AddStateBagChangeHandler(ownerKey, 'global', function(_, _, selected)
  if owner == selected then return end
  if owner == 'chat' then closeChatInput() end
  owner = selected
  syncChatMode()
end)

exports('SetChatCompletion', function(kind, values)
  if GetInvokingResource() ~= chatOverride or not chatLoaded or not extensionReady() then return false end
  if kind == 'players' then
    SendNUIMessage({ type = 'ON_PTECH_GIVEITEM_TARGETS', players = values })
  elseif kind == 'items' then
    SendNUIMessage({ type = 'ON_PTECH_GIVEITEM_ITEMS', items = values })
  else
    return false
  end
  return true
end)

RegisterNetEvent('chatMessage')
RegisterNetEvent('chat:addTemplate')
RegisterNetEvent('chat:addMessage')
RegisterNetEvent('chat:addSuggestion')
RegisterNetEvent('chat:addSuggestions')
RegisterNetEvent('chat:addMode')
RegisterNetEvent('chat:removeMode')
RegisterNetEvent('chat:removeSuggestion')
RegisterNetEvent('chat:clear')

-- internal events
RegisterNetEvent('__cfx_internal:serverPrint')

--deprecated, use chat:addMessage
AddEventHandler('chatMessage', function(author, color, text)
  local args = { text }
  if author ~= "" then
    table.insert(args, 1, author)
  end
  SendNUIMessage({
    type = 'ON_MESSAGE',
    message = {
      color = color,
      multiline = true,
      args = args
    }
  })
end)

AddEventHandler('__cfx_internal:serverPrint', function(msg)
  print(msg)

  SendNUIMessage({
    type = 'ON_MESSAGE',
    message = {
      templateId = 'print',
      multiline = true,
      args = { msg },
      mode = '_global'
    }
  })
end)

-- addMessage
local addMessage = function(message)
  if type(message) == 'string' then
    message = {
      args = { message }
    }
  end

  SendNUIMessage({
    type = 'ON_MESSAGE',
    message = message
  })
end

PTechChatExport('addMessage', function(_, message) return addMessage(message) end)
AddEventHandler('chat:addMessage', addMessage)

-- addSuggestion
local addSuggestion = function(name, help, params)
  SendNUIMessage({
    type = 'ON_SUGGESTION_ADD',
    suggestion = {
      name = name,
      help = help,
      params = params or nil
    }
  })
end

PTechChatExport('addSuggestion', function(_, ...) return addSuggestion(...) end)
AddEventHandler('chat:addSuggestion', addSuggestion)

AddEventHandler('chat:addSuggestions', function(suggestions)
  SendNUIMessage({
    type = 'ON_SUGGESTION_ADD',
    suggestion = suggestions
  })
end)

AddEventHandler('chat:removeSuggestion', function(name)
  SendNUIMessage({
    type = 'ON_SUGGESTION_REMOVE',
    name = name
  })
end)

AddEventHandler('chat:addMode', function(mode)
  SendNUIMessage({
    type = 'ON_MODE_ADD',
    mode = mode
  })
end)

AddEventHandler('chat:removeMode', function(name)
  SendNUIMessage({
    type = 'ON_MODE_REMOVE',
    name = name
  })
end)

AddEventHandler('chat:addTemplate', function(id, html)
  SendNUIMessage({
    type = 'ON_TEMPLATE_ADD',
    template = {
      id = id,
      html = html
    }
  })
end)

AddEventHandler('chat:clear', function(name)
  SendNUIMessage({
    type = 'ON_CLEAR'
  })
end)

RegisterNuiCallback('chatResult', function(data, cb)
  if not chatInputActive or type(data) ~= 'table' or (not data.canceled and type(data.message) ~= 'string') then
    cb({ ok = false })
    return
  end

  chatInputActive = false
  chatInputActivating = false
  SetNuiFocus(false, false)

  if not data.canceled and inputAvailable() then
    if data.message:match('^/[%w_.+%-]+%f[%s%z]') then
      ExecuteCommand(data.message:sub(2))
    elseif owner == 'chat' and data.message:sub(1, 1) ~= '/' then
      TriggerServerEvent('_chat:messageEntered', GetPlayerName(PlayerId()), { 0, 0x99, 255 }, data.message, data.mode)
    end
  end

  cb({ ok = true })
end)

local function refreshCommands()
  if GetRegisteredCommands then
    local registeredCommands = GetRegisteredCommands()

    local suggestions = {}

    for _, command in ipairs(registeredCommands) do
        if IsAceAllowed(('command.%s'):format(command.name)) and command.name ~= 'toggleChat' then
            table.insert(suggestions, {
                name = '/' .. command.name,
                help = ''
            })
        end
    end

    TriggerEvent('chat:addSuggestions', suggestions)
  end
end

local function refreshThemes()
  local themes = {}
  local selectedTheme = GetConvar('nexory_chat:theme', '')

  for resIdx = 0, GetNumResources() - 1 do
    local resource = GetResourceByFindIndex(resIdx)

    if GetResourceState(resource) == 'started' then
      local numThemes = GetNumResourceMetadata(resource, 'chat_theme')

      for index = 0, numThemes - 1 do
        local themeName = GetResourceMetadata(resource, 'chat_theme', index)
        if themeName and (selectedTheme == '' or themeName == selectedTheme) then
          local themeData = json.decode(GetResourceMetadata(resource, 'chat_theme_extra', index) or 'null')
          if type(themeData) == 'table' then
            themeData.baseUrl = 'https://cfx-nui-' .. resource .. '/'
            themes[themeName] = themeData
          end
        end
      end
    end
  end

  SendNUIMessage({
    type = 'ON_UPDATE_THEMES',
    themes = themes
  })
end

AddEventHandler('onClientResourceStart', function(resName)
  if resName == chatOverride then
    extensionStarted = true
    if owner == chatOverride then syncChatMode() end
  end
  Wait(500)

  refreshCommands()
  if chatLoaded and GetNumResourceMetadata(resName, 'chat_theme') > 0 then refreshThemes() end
end)

AddEventHandler('onClientResourceStop', function(resName)
  if resName == currentResourceName then
    if chatInputActive then SetNuiFocus(false, false) end
    return
  end
  if resName == chatOverride then
    extensionStarted = false
    if owner == chatOverride then
      closeChatInput()
      syncChatMode()
    end
  end
  Wait(500)

  refreshCommands()
  if chatLoaded and GetNumResourceMetadata(resName, 'chat_theme') > 0 then refreshThemes() end
end)

RegisterNuiCallback('loaded', function(data, cb)
  TriggerServerEvent('chat:init')

  refreshCommands()
  refreshThemes()

  chatLoaded = true
  syncChatMode()
  addSuggestion('/toggleChat', 'set Chat state', {
    { name = "state", help = "whenactive hidden visible" },
  })
  cb('ok')
end)

local CHAT_HIDE_STATES = {
  SHOW_WHEN_ACTIVE = 0,
  ALWAYS_SHOW = 1,
  ALWAYS_HIDE = 2
}

local kvpEntry = GetResourceKvpString('hideState')
if not kvpEntry and type(GetExternalKvpString) == 'function' then
  kvpEntry = GetExternalKvpString('ptech_chat', 'hideState') or GetExternalKvpString('chat', 'hideState')
end
local chatHideState = kvpEntry and tonumber(kvpEntry) or CHAT_HIDE_STATES.SHOW_WHEN_ACTIVE
local isFirstHide = true
if RegisterKeyMapping then
	RegisterKeyMapping('toggleChat', 'Toggle chat', 'keyboard', 'l')
end

RegisterCommand('toggleChat', function(source, args, rawCommand)
  if not args[1] then
    if chatHideState == CHAT_HIDE_STATES.SHOW_WHEN_ACTIVE then
      chatHideState = CHAT_HIDE_STATES.ALWAYS_SHOW
    elseif chatHideState == CHAT_HIDE_STATES.ALWAYS_SHOW then
      chatHideState = CHAT_HIDE_STATES.ALWAYS_HIDE
    elseif chatHideState == CHAT_HIDE_STATES.ALWAYS_HIDE then
      chatHideState = CHAT_HIDE_STATES.SHOW_WHEN_ACTIVE
    end
  else
    if args[1] == "visible" then
      chatHideState = CHAT_HIDE_STATES.ALWAYS_SHOW
    elseif args[1] == "hidden" then
      chatHideState = CHAT_HIDE_STATES.ALWAYS_HIDE
    elseif args[1] == "whenactive" then
      chatHideState = CHAT_HIDE_STATES.SHOW_WHEN_ACTIVE
    end
  end
  isFirstHide = false
  SetResourceKvp('hideState', tostring(chatHideState))
end, false)

Citizen.CreateThread(function()
  SetTextChatEnabled(false)

  local lastChatHideState = -1
  local origChatHideState = -1
  local input = isRDR and `INPUT_MP_TEXT_CHAT_ALL` or 245

  while true do
    Wait(0)

    if not chatInputActive then
      if chatLoaded and not IsNuiFocused() and not IsPauseMenuActive() and IsControlPressed(0, input) then
        if inputAvailable() then
          chatInputActive = true
          chatInputActivating = true
          SendNUIMessage({ type = 'ON_OPEN' })
          if extensionReady() then TriggerEvent(currentResourceName .. ':openChat') end
        elseif IsControlJustPressed(0, input) then
          lib.notify({
            title = 'CAUTION',
            description = '機能の読み込み中です...\n数秒後に再実行してください',
            type = 'warning'
          })
        end
      end
    end

    if chatInputActivating then
      if not IsControlPressed(0, input) then
        SetNuiFocus(true, false)

        chatInputActivating = false
      end
    end

    if chatLoaded then
      local forceHide = IsScreenFadedOut() or IsPauseMenuActive()
      local wasForceHide = false

      if chatHideState ~= CHAT_HIDE_STATES.ALWAYS_HIDE then
        if forceHide then
          origChatHideState = chatHideState
          chatHideState = CHAT_HIDE_STATES.ALWAYS_HIDE
        end
      elseif not forceHide and origChatHideState ~= -1 then
        chatHideState = origChatHideState
        origChatHideState = -1
        wasForceHide = true
      end

      if chatHideState ~= lastChatHideState then
        lastChatHideState = chatHideState

        SendNUIMessage({
          type = 'ON_SCREEN_STATE_CHANGE',
          hideState = chatHideState,
          fromUserInteraction = not forceHide and not isFirstHide and not wasForceHide
        })

        isFirstHide = false
      end
    end
  end
end)
