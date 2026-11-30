



--[[
     __    __     __     __         __  __    ______   ______     ______    
/\ "-./  \   /\ \   /\ \       /\ \/ /    /\__  _\ /\  ___\   /\  __ \   
\ \ \-./\ \  \ \ \  \ \ \____  \ \  _"-.  \/_/\ \/ \ \  __\   \ \  __ \  
 \ \_\ \ \_\  \ \_\  \ \_____\  \ \_\ \_\    \ \_\  \ \_____\  \ \_\ \_\ 
  \/_/  \/_/   \/_/   \/_____/   \/_/\/_/     \/_/   \/_____/   \/_/\/_/ 
                                                                         
    ADMIN PANEL FLY DAN TELEPORT (DENGAN NOCLIP)
]]

-- Panel Fajar | LocalScript di StarterPlayer > StarterPlayerScripts
-- V21.7: Whole-avatar visual model, isolated anchored parts and root diagnostics.
-- V20: Animation Bundle di Catalog; V19 dashboard, sidebar, tema graphite/pink, Dynamic Island, telemetry live.
-- V18 feature modules retained; UI revision only, plus panel navigation.
-- Kontrol panel: Right Ctrl, ;hide, ;unhide, ;help.
-- Favorit V19.1: Auto Save/Load jika runtime menyediakan file lokal; fallback RAM + ekspor/impor JSON.
-- Emote Marketplace di-LOCK saat berjalan + LOOP sampai tombol Stop ditekan.
-- Noclip otomatis aktif bersama Fly, seperti versi awal.
-- Kamera V16: target zoom/fokus mengikuti tengah badan (Torso R6 / antara UpperTorso-LowerTorso R15); fitur V15 tetap.
-- Gendong = mengikuti transform pemain secara LOKAL, bukan weld/attachment server.

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local TweenService = game:GetService("TweenService")
local AvatarEditorService = game:GetService("AvatarEditorService")
local HttpService = game:GetService("HttpService")

local player = Players.LocalPlayer

-- V9 singleton: bila LocalScript V9 di-run lagi pada klien sama, matikan V9 sebelumnya.
local panelRegistry = (type(shared) == "table") and shared or _G
local previousPanel = panelRegistry.__PanelFajarV9
if type(previousPanel) == "table" and type(previousPanel.cleanup) == "function" then
    pcall(previousPanel.cleanup)
    -- Script V14 hanya menghapus GUI saat diganti, jadi hapus juga ikatan kamera/input lama.
    pcall(function() RunService:UnbindFromRenderStep("FajarPhotoCamera") end)
    pcall(function() game:GetService("ContextActionService"):UnbindAction("FajarPhotoInput") end)
    local previousCamera = Workspace.CurrentCamera
    if previousCamera and previousCamera.CameraType == Enum.CameraType.Scriptable then
        previousCamera.CameraType = Enum.CameraType.Custom
        local char = player.Character
        local human = char and char:FindFirstChildOfClass("Humanoid")
        if human then previousCamera.CameraSubject = human end
    end
end
local sessionHandle = {}
panelRegistry.__PanelFajarV9 = sessionHandle
local camera = Workspace.CurrentCamera
while not camera do
    Workspace:GetPropertyChangedSignal("CurrentCamera"):Wait()
    camera = Workspace.CurrentCamera
end

--==================================================
-- SETTINGS
--==================================================

local flyKey = Enum.KeyCode.LeftShift
local flySpeed = 50
-- Walk Speed mengubah kecepatan jalan/lari normal; tidak mengubah Fly/Noclip.
local walkSpeedValue = 32
local walkSpeedEnabled = false
local walkSpeedInput
local setWalkSpeedValue, setWalkSpeedEnabled, stopWalkSpeed
local flyMode = "Hold" -- Always hold; original behavior
local flyBoostMultiplier = 2
local flyTouchUp = false
local flyTouchDown = false
local lastTeleportCFrame
local teleportOnClick = false
local keybinds = {
    Fly = Enum.KeyCode.LeftShift,
    Photo = Enum.KeyCode.P,
    Return = Enum.KeyCode.R,
    Panel = Enum.KeyCode.RightControl,
}
local stopCarry
local stopEmotePlayback
local stopFollow
local carryTarget
local followTarget
local refreshPlayerActions
local inspectedPlayer
local rememberTeleport, doReturnTeleport
local startFollow, startCarry
local waypoints = {}
local toggleHud, telemetry, waypointHud, refreshOverlayUpdates
local openPhoto, cameraFeedback, cameraPathInfo
local addPhotoPoint, clearPhotoPoints, playPhotoPath, stopPhotoPath
local savePhotoPreset, loadPhotoPreset, erasePhotoPreset
local flyStartButton, flyModeButton, speedInput, boostInput
local flyMobileDock
local enterPhoto, exitPhoto
local catalogFavorites, renderCatalog
-- Cleanup fitur tambahan saat panel dimuat ulang.
local cleanupESP
local stopWalkOnWater
-- Camera V11: hanya modul kamera, tab Gerak dan semua sistem lain tetap.
-- Semua kamera ada dalam satu pemilih; Orbit adalah mode normal, bukan toggle terpisah.
local cameraShotModes = { "Orbit", "Follow", "Dolly", "Crane", "Tracking", "Reveal", "Bird Eye", "Drone" }
local cameraShotModeIndex = 1
local cameraMotionDirection = { Dolly = "Maju", Crane = "Naik", Tracking = "Kiri" }
local cameraModeDescriptions = {
    Orbit = "Kamera memutari fokus dengan halus, terus berjalan sampai dihentikan.",
    Follow = "Kamera mengikuti gerakan pemain dari belakang; avatar tetap bisa jalan.",
    Dolly = "Maju ATAU mundur terus; saat ujung, langsung ulang dari posisi awal tanpa balik arah.",
    Crane = "Naik ATAU turun terus; saat ujung, langsung ulang dari titik awal tanpa jeda.",
    Tracking = "Geser kiri ATAU kanan; saat ujung, langsung ulang dari awal, bukan balik arah.",
    Reveal = "Mundur dan naik berulang satu arah; selesai langsung mulai lagi dari awal.",
    ["Bird Eye"] = "Kamera terus mengikuti fokus dari atas tanpa berhenti.",
    Drone = "Drone terus terbang maju; setelah batas lintasan langsung ulang dari awal.",
}
local cameraAnglePresets = {
    "Low Hero", "Eye Level", "Three Quarter", "Wide Aerial", "Over Shoulder", "Top Down",
}
local cameraAngleIndex = 3
local cameraShotSpeed = 9           -- mengatur panjang maksimum lintasan gerakan
local cameraShotDuration = 5        -- waktu satu kali gerakan sebelum langsung reset ke awal
local cameraFollowDistance = 18
local cameraDroneAltitude = 38
local cameraOptions = { control = "Karakter", focus = "Pemain", scenePoint = nil, holdPose = nil, manual = false }
local cameraControlButton, cameraFocusButton, cameraTargetButton, cameraTargetRow, cameraDirectionButton, cameraDirectionRow, cameraModeDescription
local setCameraControlMode, setCameraFocusMode, bindCameraInput, captureSceneFocus
local cameraShotState
local cameraAngleTween
local startCameraShot, stopCameraShot, cycleCameraShotMode, applyCameraAngle, refreshCameraShotUI
local shotModeText, shotAngleText, shotStartButton, shotStopButton
local photoOrbitTarget = player
local photoPath = {}
local photoPresets = {}
local photoPresetCursor = 0
local photoPlaying = false
local photoPlaybackTime = 0
local photoPathSeconds = 4
local photoCleanMode = false
local restorePhotoUi
local enterPhotoCleanMode
local isBinding = false
local flyKeyboardHeld = false
local heldFlyKey = nil
local suppressedFlyUntilRelease = nil
local keyboardBeganConnection
local keyboardEndedConnection
local focusLostConnection

local isFlying = false
local photoActive = false
local isSpectating = false
local spectateTarget = nil

local bv
local bg
local flyingLoop
local noclipLoop
local oldCollision = {}

-- Seperti script awal: Noclip berjalan otomatis saat Fly aktif.
-- Gendong/follow TIDAK pernah menyalakan noclip. Noclip hanya saat Fly aktif.
local function refreshNoclip()
    local needed = isFlying
    if not needed then
        if noclipLoop then
            noclipLoop:Disconnect()
            noclipLoop = nil
        end
        for part, collision in pairs(oldCollision) do
            if part and part.Parent then
                part.CanCollide = collision
            end
        end
        table.clear(oldCollision)
        return
    end
    if noclipLoop then return end
    local flyCharacter = player.Character
    noclipLoop = RunService.Stepped:Connect(function()
        if not isFlying or player.Character ~= flyCharacter or not flyCharacter then
            return
        end
        local char = flyCharacter
        if not char.Parent then return end
        for _, part in ipairs(char:GetDescendants()) do
            if part:IsA("BasePart") then
                if oldCollision[part] == nil then
                    oldCollision[part] = part.CanCollide
                end
                part.CanCollide = false
            end
        end
    end)
end

-- UI references that are updated by gameplay functions
local Title
local FlyStatusText
local flyStatusDot
local updatePlayerList
local TextChatService = game:GetService("TextChatService")
local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")

local COLORS = {
    Background = Color3.fromRGB(11, 11, 14),
    Surface = Color3.fromRGB(25, 25, 31),
    Surface2 = Color3.fromRGB(36, 36, 44),
    Stroke = Color3.fromRGB(43, 43, 52),
    Text = Color3.fromRGB(240, 240, 245),
    Muted = Color3.fromRGB(147, 147, 160),
    Accent = Color3.fromRGB(243, 48, 112),
    AccentDark = Color3.fromRGB(116, 28, 62),
    Green = Color3.fromRGB(147, 218, 178),
    Yellow = Color3.fromRGB(247, 208, 128),
}

local updateFlyDock
local function setFlyStatus(text, color)
    if updateFlyDock then updateFlyDock() end
    if FlyStatusText then
        FlyStatusText.Text = text == "FLYING" and "FLYING" or "READY"
        FlyStatusText.TextColor3 = text == "FLYING" and COLORS.Green or COLORS.Muted
        if flyStatusDot then
            flyStatusDot.BackgroundColor3 = text == "FLYING" and COLORS.Green or COLORS.Muted
        end
    end
end

--==================================================
-- FLY + NOCLIP
--==================================================

local function startFly()
    if isFlying or isSpectating then
        return
    end

    local char = player.Character
    if not char then
        return
    end

    local humanoid = char:FindFirstChildOfClass("Humanoid")
    local hrp = char:FindFirstChild("HumanoidRootPart")

    if not humanoid or not hrp then
        return
    end

    if stopCarry then stopCarry() end
    if stopFollow then stopFollow() end
    isFlying = true
    humanoid.PlatformStand = true

    bg = Instance.new("BodyGyro")
    bg.P = 9e4
    bg.MaxTorque = Vector3.new(9e9, 9e9, 9e9)
    bg.CFrame = hrp.CFrame
    bg.Parent = hrp

    bv = Instance.new("BodyVelocity")
    bv.Velocity = Vector3.zero
    bv.MaxForce = Vector3.new(9e9, 9e9, 9e9)
    bv.Parent = hrp

    refreshNoclip()

    flyingLoop = RunService.RenderStepped:Connect(function()
        if not isFlying or not char.Parent then
            return
        end

        if not hrp.Parent then
            return
        end

        local moveDir = Vector3.zero

        if UserInputService:IsKeyDown(Enum.KeyCode.W) then
            moveDir += Vector3.new(0, 0, -1)
        end
        if UserInputService:IsKeyDown(Enum.KeyCode.S) then
            moveDir += Vector3.new(0, 0, 1)
        end
        if UserInputService:IsKeyDown(Enum.KeyCode.A) then
            moveDir += Vector3.new(-1, 0, 0)
        end
        if UserInputService:IsKeyDown(Enum.KeyCode.D) then
            moveDir += Vector3.new(1, 0, 0)
        end

        bg.CFrame = CFrame.new(
            hrp.Position,
            hrp.Position + camera.CFrame.LookVector
        )

        -- Mode awal: shortcut HANYA mengaktifkan Fly; arah terbang dari WASD + kamera.
        -- Q/R/E/angka yang di-bind tidak pernah dianggap sebagai tombol turun.
        local world = Vector3.zero
        if moveDir.Magnitude > 0 then
            world = camera.CFrame:VectorToWorldSpace(moveDir).Unit
        elseif UserInputService.PreferredInput == Enum.PreferredInput.Touch
            or UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
            world = humanoid.MoveDirection
        end
        -- Dua tombol touchscreen tetap bekerja untuk naik/turun pada mobile.
        if flyTouchUp then world += Vector3.new(0, 1, 0) end
        if flyTouchDown then world += Vector3.new(0, -1, 0) end
        if world.Magnitude > 1 then world = world.Unit end
        bv.Velocity = world * flySpeed
    end)

    setFlyStatus("FLYING", COLORS.Green)
end

local function stopFly()
    if not isFlying then
        return
    end

    isFlying = false

    local char = player.Character
    if char then
        local humanoid = char:FindFirstChildOfClass("Humanoid")
        if humanoid then
            humanoid.PlatformStand = false
        end
    end

    if bg then
        bg:Destroy()
        bg = nil
    end

    if bv then
        bv:Destroy()
        bv = nil
    end

    if flyingLoop then
        flyingLoop:Disconnect()
        flyingLoop = nil
    end

    flyTouchUp = false
    flyTouchDown = false
    refreshNoclip()

    setFlyStatus("READY", COLORS.Muted)
end

--==================================================
-- SPECTATE
--==================================================

local function stopSpectating()
    isSpectating = false
    spectateTarget = nil

    if not photoActive then
        camera.CameraType = Enum.CameraType.Custom
        local char = player.Character
        if char then
            local humanoid = char:FindFirstChildOfClass("Humanoid")
            if humanoid then
                camera.CameraSubject = humanoid
            end
        end
    end

    if Title and Title:GetAttribute("CurrentTab") == "Pemain" then
        Title.Text = "Players"
    end

    if updatePlayerList then
        updatePlayerList()
    end
end

local function startSpectating(targetPlayer)
    if targetPlayer == player then
        return
    end

    local targetCharacter = targetPlayer.Character
    if not targetCharacter then
        return
    end

    local targetHumanoid = targetCharacter:FindFirstChildOfClass("Humanoid")
    if not targetHumanoid then
        return
    end

    if isFlying then
        stopFly()
    end

    isSpectating = true
    spectateTarget = targetPlayer

    camera.CameraType = Enum.CameraType.Custom
    camera.CameraSubject = targetHumanoid

    if Title and Title:GetAttribute("CurrentTab") == "Pemain" then
        Title.Text = "Pantau @" .. targetPlayer.Name
    end

    if updatePlayerList then
        updatePlayerList()
    end
end

Players.PlayerRemoving:Connect(function(leavingPlayer)
    if isSpectating and leavingPlayer == spectateTarget then
        stopSpectating()
    end
end)

player.CharacterAdded:Connect(function()
    if isFlying then
        stopFly()
    end

    if isSpectating then
        stopSpectating()
    end
    if stopFollow then stopFollow() end
    if stopCarry then stopCarry() end
    lastTeleportCFrame = nil
end)

--==================================================
-- KEY INPUT
--==================================================

-- Keyboard Fly ditangani satu kali bersama shortcut lain di bagian akhir script.
-- Ini mencegah satu tombol menjalankan Fly dan Teleport Balik sekaligus.



-- UI foundation
local playerGui = player:WaitForChild("PlayerGui")

local function ui(className, parent, properties)
    local instance = Instance.new(className)
    for property, value in pairs(properties) do
        instance[property] = value
    end
    instance.Parent = parent
    return instance
end

local function round(instance, radius)
    ui("UICorner", instance, { CornerRadius = UDim.new(0, radius) })
end

local function border(instance)
    ui("UIStroke", instance, {
        Color = COLORS.Stroke,
        Thickness = 1,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
    })
end

local function frame(parent, size, position, color)
    return ui("Frame", parent, {
        Size = size,
        Position = position or UDim2.fromOffset(0, 0),
        BackgroundColor3 = color or COLORS.Background,
        BackgroundTransparency = color and 0 or 1,
        BorderSizePixel = 0,
    })
end

local function label(parent, text, textSize, bold)
    return ui("TextLabel", parent, {
        Text = text,
        TextSize = textSize,
        Font = bold and Enum.Font.BuilderSansBold or Enum.Font.BuilderSans,
        TextColor3 = COLORS.Text,
        TextXAlignment = Enum.TextXAlignment.Left,
        BackgroundTransparency = 1,
        TextTruncate = Enum.TextTruncate.AtEnd,
        Size = UDim2.fromScale(1, 1),
    })
end

local function button(parent, text, size, color)
    local control = ui("TextButton", parent, {
        Name = "Action",
        Text = text,
        TextSize = 15,
        Font = Enum.Font.BuilderSansBold,
        TextColor3 = COLORS.Text,
        Size = size,
        BackgroundColor3 = color or COLORS.Surface2,
        BorderSizePixel = 0,
        AutoButtonColor = true,
    })
    round(control, 9)
    return control
end

local function textBox(parent, placeholder, size)
    local control = ui("TextBox", parent, {
        Name = "Input",
        Text = "",
        TextSize = 16,
        Font = Enum.Font.BuilderSans,
        TextColor3 = COLORS.Text,
        PlaceholderText = placeholder,
        PlaceholderColor3 = COLORS.Muted,
        TextXAlignment = Enum.TextXAlignment.Left,
        ClearTextOnFocus = false,
        BackgroundColor3 = COLORS.Surface2,
        BorderSizePixel = 0,
        Size = size,
    })
    ui("UIPadding", control, { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 8) })
    round(control, 8)
    return control
end

local function alignRight(instance, right, y, centerY)
    instance.AnchorPoint = Vector2.new(1, centerY and 0.5 or 0)
    instance.Position = UDim2.new(1, -right, centerY and 0.5 or 0, y)
end

local function scroller(parent, size, y)
    local list = ui("ScrollingFrame", parent, {
        Size = size,
        Position = UDim2.fromOffset(0, y or 0),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarImageColor3 = COLORS.Muted,
        ScrollBarThickness = 3,
        ScrollingDirection = Enum.ScrollingDirection.Y,
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        CanvasSize = UDim2.fromOffset(0, 0),
    })
    ui("UIListLayout", list, { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8) })
    return list
end

local function listRow(parent, height, order)
    local row = frame(parent, UDim2.new(1, -6, 0, height), nil, COLORS.Surface)
    row.LayoutOrder = order
    round(row, 11)
    border(row)
    return row
end

local function rowText(parent, text, rightInset)
    local title = label(parent, text, 16, true)
    title.Position = UDim2.fromOffset(12, 0)
    title.Size = UDim2.new(1, -rightInset, 1, 0)
    return title
end

local screen = ui("ScreenGui", playerGui, {
    Name = "FajarPanel",
    ResetOnSpawn = false,
    DisplayOrder = 20,
    ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
})
sessionHandle.cleanup = function()
    if photoActive and exitPhoto then pcall(exitPhoto) end
    if isFlying then pcall(stopFly) end
    if stopWalkSpeed then pcall(stopWalkSpeed) end
    if stopWalkOnWater then pcall(stopWalkOnWater) end
    if cleanupESP then pcall(cleanupESP) end
    pcall(function() RunService:UnbindFromRenderStep("FajarPhotoCamera") end)
    pcall(function() game:GetService("ContextActionService"):UnbindAction("FajarPhotoInput") end)
    if screen and screen.Parent then screen:Destroy() end
end
-- Anti-AFK: always enabled for the lifetime of this panel, no GUI changes.
do
    local ok, virtualUser = pcall(function()
        return game:GetService("VirtualUser")
    end)
    if ok and virtualUser then
        local warned = false
        local idleConnection = player.Idled:Connect(function()
            if panelRegistry.__PanelFajarV9 ~= sessionHandle or not screen.Parent then return end
            local success, err = pcall(function()
                virtualUser:CaptureController()
                virtualUser:ClickButton2(Vector2.new(0, 0))
            end)
            if not success and not warned then
                warned = true
                warn("[Panel Fajar] Anti-AFK unavailable in this runtime: " .. tostring(err))
            end
        end)
        screen.Destroying:Connect(function()
            idleConnection:Disconnect()
        end)
    else
        warn("[Panel Fajar] VirtualUser unavailable; Anti-AFK could not start.")
    end
end

local viewport = frame(screen, UDim2.fromScale(1, 1))
viewport.Name = "SafeArea"

local modern = { flags = {}, labels = { Home = "Home", Gerak = "Movement", Pemain = "Players",
    ESP = "ESP", Alat = "Tools", Kamera = "Camera", Katalog = "Catalog", Pengaturan = "Settings", Bantuan = "Help" },
    glyphs = { Home = "⌂", Gerak = "↗", Pemain = "♙", ESP = "◎", Alat = "◇", Kamera = "▣", Katalog = "♫", Pengaturan = "⚙", Bantuan = "?" },
    sessionStart = os.clock(), gameName = "Roblox", expanded = false }
-- Favorite storage (isolated scope: no additional top-level local registers).
;(function()
    local account = tostring(player.UserId)
    local filename = "PanelFajar_Favorites_" .. account .. ".json"
    local read = type(readfile) == "function" and readfile or nil
    local write = type(writefile) == "function" and writefile or nil
    local exists = type(isfile) == "function" and isfile or nil
    local cache = panelRegistry.__PanelFajarFavorites
    if type(cache) ~= "table" then
        cache = {}
        panelRegistry.__PanelFajarFavorites = cache
    end
    local state = cache[account]
    if type(state) ~= "table" then
        state = {Players = {}, Emote = {}}
        cache[account] = state
    end
    if type(state.Bundle) ~= "table" then state.Bundle = {} end
    if type(state.Char) ~= "table" then state.Char = {} end
    local store = {Players = state.Players, Emote = state.Emote, Bundle = state.Bundle, Char = state.Char, supported = read ~= nil and write ~= nil}
    modern.favoriteStore = store
    local function validId(value)
        local id = tonumber(value)
        if id and id >= 1 and id <= 9007199254740991 and id % 1 == 0 then return id end
        return nil
    end
    function store.status(message, failed)
        store.message = message
        store.failed = failed == true
        if store.onStatus then store.onStatus(message, store.failed) end
    end
    function store.snapshot()
        local result = {version = 1, account = account, Players = {}, Emote = {}, Bundle = {}, Char = {}}
        for _, record in pairs(store.Char) do
            table.insert(result.Char, {Id = record.Id, Name = record.Name})
        end
        table.sort(result.Char, function(a,b) return a.Id < b.Id end)
        for name, enabled in pairs(store.Bundle) do
            if enabled then table.insert(result.Bundle, name) end
        end
        table.sort(result.Bundle)
        for id, selected in pairs(store.Players) do
            if selected == true then table.insert(result.Players, id) end
        end
        for _, item in pairs(store.Emote) do
            table.insert(result.Emote, {Id = item.Id, Name = item.Name, Price = item.Price})
        end
        table.sort(result.Players)
        table.sort(result.Emote, function(a, b) return a.Id < b.Id end)
        return result
    end
    function store.merge(data)
        if type(data) ~= "table" then return end
        if type(data.Char) == "table" then
            for _, record in ipairs(data.Char) do
                local id = type(record) == "table" and validId(record.Id)
                if id and type(record.Name) == "string" and #record.Name <= 20 and record.Name:match("^[%w_]+$") then
                    store.Char[id] = {Id = id, Name = record.Name}
                end
            end
        end
        if type(data.Bundle) == "table" then
            for _, name in ipairs(data.Bundle) do
                if type(name) == "string" and #name <= 100 then store.Bundle[name] = true end
            end
        end
        if type(data.Players) == "table" then
            for _, value in ipairs(data.Players) do
                local id = validId(value)
                if id then store.Players[id] = true end
            end
        end
        if type(data.Emote) == "table" then
            for _, item in ipairs(data.Emote) do
                local id = type(item) == "table" and validId(item.Id)
                if id then
                    store.Emote[id] = {
                        Id = id, Name = type(item.Name) == "string" and item.Name or ("Item " .. id),
                        Price = tonumber(item.Price),
                    }
                end
            end
        end
    end
    local function loadFile(path)
        if exists then
            local ok, present = pcall(exists, path)
            if ok and not present then return nil, "missing" end
        end
        local ok, raw = pcall(read, path)
        if not ok or type(raw) ~= "string" then return nil, "unreadable" end
        local decoded, data = pcall(function() return HttpService:JSONDecode(raw) end)
        if not decoded or type(data) ~= "table" or data.version ~= 1 or data.account ~= account
            or type(data.Players) ~= "table" or type(data.Emote) ~= "table" then
            return nil, "invalid"
        end
        return data
    end
    function store.save()
        if not store.supported then
            store.status("Auto Save tidak tersedia di runtime ini. Favorit hanya RAM; gunakan Ekspor.", true)
            return false
        end
        local ok, raw = pcall(function() return HttpService:JSONEncode(store.snapshot()) end)
        if not ok then
            store.status("Auto Save gagal membuat JSON. Gunakan Ekspor.", true)
            return false
        end
        local saved = pcall(write, filename, raw)
        local checked, contents = pcall(read, filename)
        if not saved or not checked or contents ~= raw then
            store.status("Auto Save gagal diverifikasi. Favorit masih di RAM; gunakan Ekspor.", true)
            return false
        end
        -- Keep a recovery copy only after the primary file is verified.
        pcall(write, filename .. ".bak", raw)
        store.status("Auto Save aktif: favorit player, emote, bundle & char tersimpan di perangkat.", false)
        return true
    end
    if store.supported then
        local data, reason = loadFile(filename)
        if not data then data = loadFile(filename .. ".bak") end
        if data then
            -- The disk snapshot is authoritative, including removed favorites.
            table.clear(store.Players)
            table.clear(store.Emote)
            table.clear(store.Bundle)
            table.clear(store.Char)
            store.merge(data)
            store.status("Auto Load berhasil: favorit player, emote, bundle & char dipulihkan.", false)
        elseif reason == "invalid" then
            store.status("File favorit tidak valid. Data RAM tetap dipakai; gunakan Ekspor untuk cadangan.", true)
        else
            store.status("Auto Save tersedia. Favorit akan disimpan saat bintang diubah.", false)
        end
    else
        store.status("Auto Save tidak tersedia di LocalScript standar. Gunakan Ekspor/Impor.", true)
    end
end)()

local main = frame(viewport, UDim2.fromOffset(830, 575), UDim2.fromScale(0.5, 0.5), COLORS.Background)
main.Name = "Panel"
main.AnchorPoint = Vector2.new(0.5, 0.5)
main.Active = true
main.Visible = false
main.ZIndex = 3
round(main, 12)
border(main)
modern.mainScale = ui("UIScale", main, { Scale = 1 })

local launcher = button(viewport, "", UDim2.fromOffset(210, 40), COLORS.Background)
launcher.Name = "DynamicIsland"
launcher.AnchorPoint = Vector2.new(0.5, 0)
launcher.Position = UDim2.new(0.5, 0, 0, 8)
launcher.Visible = false
launcher.ZIndex = 5
launcher.AutoButtonColor = false
launcher.ClipsDescendants = true
launcher:FindFirstChildOfClass("UICorner").CornerRadius = UDim.new(0, 40)
modern.islandScale = ui("UIScale", launcher, { Scale = 1 })

local header, dragHandle, minimize, close, tabBar, content, footer
;(function()
    local sidebar = frame(main, UDim2.new(0, 200, 1, 0), nil, Color3.fromRGB(21, 21, 25))
    round(sidebar, 12)
    frame(sidebar, UDim2.new(0, 12, 1, 0), UDim2.new(1, -12, 0, 0), sidebar.BackgroundColor3)
    frame(sidebar, UDim2.new(0, 1, 1, 0), UDim2.new(1, -1, 0, 0), COLORS.Stroke)
    local logo = label(sidebar, "◈", 32, true)
    logo.Position = UDim2.fromOffset(17, 16); logo.Size = UDim2.fromOffset(35, 35)
    logo.TextColor3 = COLORS.Accent
    local brand = label(sidebar, "Panel Fajar", 14, true)
    brand.Position = UDim2.fromOffset(59, 15); brand.Size = UDim2.fromOffset(132, 24)
    local sub = label(sidebar, "Movement & utilities", 11)
    sub.Position = UDim2.fromOffset(59, 37); sub.Size = UDim2.fromOffset(134, 17); sub.TextColor3 = COLORS.Muted
    tabBar = ui("ScrollingFrame", sidebar, {
        Size = UDim2.new(1, -16, 1, -151), Position = UDim2.fromOffset(8, 69),
        BackgroundTransparency = 1, BorderSizePixel = 0, AutomaticCanvasSize = Enum.AutomaticSize.Y,
        CanvasSize = UDim2.fromOffset(0, 0), ScrollingDirection = Enum.ScrollingDirection.Y,
        ScrollBarThickness = 2, ScrollBarImageColor3 = COLORS.Stroke,
    })
    ui("UIListLayout", tabBar, { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 3) })
    frame(sidebar, UDim2.new(1, -20, 0, 1), UDim2.new(0, 10, 1, -69), COLORS.Stroke)
    local profile = frame(sidebar, UDim2.new(1, -16, 0, 53), UDim2.new(0, 8, 1, -61), COLORS.Surface)
    round(profile, 10); border(profile)
    local head = ui("ImageLabel", profile, { Size = UDim2.fromOffset(36, 36), Position = UDim2.fromOffset(8, 8),
        BackgroundColor3 = COLORS.Surface2, BorderSizePixel = 0,
        Image = "rbxthumb://type=AvatarHeadShot&id=" .. player.UserId .. "&w=150&h=150" })
    round(head, 18)
    local dot = frame(profile, UDim2.fromOffset(10, 10), UDim2.fromOffset(35, 35), COLORS.Green); round(dot, 5)
    local name = label(profile, player.DisplayName, 12, true)
    name.Position = UDim2.fromOffset(51, 8); name.Size = UDim2.new(1, -61, 0, 18)
    modern.sidebarGame = label(profile, modern.gameName, 11)
    modern.sidebarGame.Position = UDim2.fromOffset(51, 27); modern.sidebarGame.Size = UDim2.new(1, -61, 0, 16)
    modern.sidebarGame.TextColor3 = COLORS.Muted

    header = frame(main, UDim2.new(1, -200, 0, 64), UDim2.fromOffset(200, 0))
    dragHandle = frame(header, UDim2.new(1, -270, 1, 0)); dragHandle.Active = true
    modern.pageIcon = label(dragHandle, "⌂", 25, true)
    modern.pageIcon.Position = UDim2.fromOffset(26, 0); modern.pageIcon.Size = UDim2.fromOffset(30, 64)
    modern.pageIcon.TextColor3 = COLORS.Accent
    Title = label(dragHandle, "Home", 21, true)
    Title.Position = UDim2.fromOffset(58, 0); Title.Size = UDim2.new(1, -60, 1, 0)
    modern.search = textBox(header, "Search features", UDim2.fromOffset(188, 32))
    modern.search.Position = UDim2.new(1, -254, 0, 17); modern.search.TextSize = 13; border(modern.search)
    modern.search.BackgroundColor3 = COLORS.Background
    minimize = button(header, "↘", UDim2.fromOffset(28, 32), COLORS.Background)
    minimize.Name = "Minimalkan"; minimize.TextSize = 20; minimize.TextColor3 = COLORS.Muted
    minimize.Position = UDim2.new(1, -62, 0, 17)
    close = button(header, "×", UDim2.fromOffset(28, 32), COLORS.Background)
    close.Name = "Sembunyikan"; close.TextSize = 22; close.TextColor3 = COLORS.Muted
    close.Position = UDim2.new(1, -32, 0, 17)
    content = frame(main, UDim2.new(1, -250, 1, -80), UDim2.fromOffset(226, 64)); content.ClipsDescendants = true
    footer = label(main, "", 11); footer.Visible = false
end)()

local pages = {}
local tabs = {}
local indicators = {}
local selectedTab = "Home"
local panelEnabled = true
local isMinimized = false
local introActive = true
local hudEnabled = false
local activeWaypoint
local bindButton
isBinding = false
local refreshVisibility

local activeBinding = "Fly"
local bindingButtons = {}
local function cancelBinding()
    isBinding = false
    for action, control in pairs(bindingButtons) do
        control.Text = keybinds[action].Name
        control.TextColor3 = COLORS.Text
    end
    -- Tombol Fly ada di dua halaman; selalu sinkronkan keduanya.
    if bindButton then
        bindButton.Text = keybinds.Fly.Name
        bindButton.TextColor3 = COLORS.Text
    end
end
local function startBinding(action)
    -- Menekan tombol di GUI saat Fly aktif tidak boleh meninggalkan Noclip berjalan.
    if isFlying then stopFly() end
    flyKeyboardHeld = false
    heldFlyKey = nil
    cancelBinding()
    isBinding = true
    activeBinding = action
    if bindingButtons[action] then
        bindingButtons[action].Text = "Tekan tombol…"
        bindingButtons[action].TextColor3 = COLORS.Yellow
    end
    if action == "Fly" and bindButton then
        bindButton.Text = "Tekan tombol…"
        bindButton.TextColor3 = COLORS.Yellow
    end
end

local function selectTab(name)
    if not pages[name] then return end
    if name ~= "Gerak" then cancelBinding() end
    selectedTab = name
    Title:SetAttribute("CurrentTab", name)
    Title.Text = name == "Pemain" and spectateTarget and ("Pantau @" .. spectateTarget.Name) or modern.labels[name] or name
    modern.pageIcon.Text = modern.glyphs[name] or "·"
    for tabName, page in pairs(pages) do
        local active = tabName == name
        page.Visible = active
        tabs[tabName].BackgroundColor3 = active and COLORS.Surface2 or COLORS.Background
        tabs[tabName].BackgroundTransparency = active and 0 or 1
        modern.navText[tabName].TextColor3 = active and COLORS.Text or COLORS.Muted
        indicators[tabName].TextColor3 = active and COLORS.Accent or COLORS.Muted
    end
end

modern.navText = {}
local tabNames = { "Home", "Gerak", "Pemain", "ESP", "Alat", "Kamera", "Katalog", "Pengaturan", "Bantuan" }
for index, name in ipairs(tabNames) do
    local tab = button(tabBar, "", UDim2.new(1, -2, 0, 35), COLORS.Background)
    tab.Name = name; tab.LayoutOrder = index; tab.AutoButtonColor = false
    local navLabel = label(tab, modern.labels[name], 13)
    navLabel.Position = UDim2.fromOffset(40,0); navLabel.Size = UDim2.new(1,-44,1,0)
    modern.navText[name] = navLabel
    local indicator = label(tab, modern.glyphs[name], 20, true)
    indicator.Position = UDim2.fromOffset(12, 0); indicator.Size = UDim2.fromOffset(24, 35)
    indicator.TextXAlignment = Enum.TextXAlignment.Center
    tab.Activated:Connect(function() selectTab(name) end)
    tab.MouseEnter:Connect(function()
        if selectedTab ~= name then tab.BackgroundColor3 = COLORS.Surface; tab.BackgroundTransparency = 0 end
    end)
    tab.MouseLeave:Connect(function()
        if selectedTab ~= name then tab.BackgroundTransparency = 1 end
    end)
    indicators[name] = indicator; tabs[name] = tab
    pages[name] = frame(content, UDim2.fromScale(1, 1)); pages[name].Name = name
end
;(function()
    local aliases = { Home = "dashboard fps ping session", Gerak = "fly noclip speed water movement jalan air",
        Pemain = "player teleport spectate follow carry gendong", ESP = "highlight esp player", Alat = "tools waypoint hud teleport char avatar saved",
        Kamera = "camera freecam cinematic orbit dolly", Katalog = "catalog marketplace emote animation bundle", Pengaturan = "settings keybind profile commands",
        Bantuan = "help shortcuts panduan" }
    local function filter()
        local query = modern.search.Text:lower():match("^%s*(.-)%s*$")
        local first
        for _, name in ipairs(tabNames) do
            local match = query == "" or (name .. " " .. modern.labels[name] .. " " .. aliases[name]):lower():find(query, 1, true) ~= nil
            tabs[name].Visible = match
            if match and not first then first = name end
        end
        return first
    end
    modern.search:GetPropertyChangedSignal("Text"):Connect(filter)
    modern.search.FocusLost:Connect(function(enter)
        local first = filter()
        if enter and first then selectTab(first); modern.search.Text = "" end
    end)
end)()

local function setPosition(instance, position)
    local bounds = viewport.AbsoluteSize
    if bounds.X <= 0 or bounds.Y <= 0 then
        return
    end
    local half = instance.AbsoluteSize / 2
    local marginX = math.min(half.X + 6, bounds.X / 2)
    local marginY = math.min(half.Y + 6, bounds.Y / 2)
    instance.Position = UDim2.fromScale(
        math.clamp(position.X, marginX, bounds.X - marginX) / bounds.X,
        math.clamp(position.Y, marginY, bounds.Y - marginY) / bounds.Y
    )
end

local function anchorPosition(instance)
    local position = instance.Position
    local bounds = viewport.AbsoluteSize
    return Vector2.new(
        position.X.Scale * bounds.X + position.X.Offset,
        position.Y.Scale * bounds.Y + position.Y.Offset
    )
end

local function drag(instance, handle, onTap)
    local pointer
    local origin
    local position
    local moved
    local wasTouch
    local pointerEnded

    local function finish()
        if pointerEnded then
            pointerEnded:Disconnect()
            pointerEnded = nil
        end
        if onTap and not moved and instance.Visible and pointer.UserInputState == Enum.UserInputState.End then
            onTap()
        end
        pointer = nil
    end

    handle.InputBegan:Connect(function(input)
        if pointer then
            return
        end
        local kind = input.UserInputType
        if kind ~= Enum.UserInputType.MouseButton1 and kind ~= Enum.UserInputType.Touch then
            return
        end
        pointer = input
        wasTouch = kind == Enum.UserInputType.Touch
        origin = Vector2.new(input.Position.X, input.Position.Y)
        position = anchorPosition(instance)
        moved = false
        pointerEnded = input:GetPropertyChangedSignal("UserInputState"):Connect(function()
            if input.UserInputState == Enum.UserInputState.End or input.UserInputState == Enum.UserInputState.Cancel then
                finish()
            end
        end)
    end)

    UserInputService.InputChanged:Connect(function(input)
        if not pointer or not instance.Visible then
            return
        end
        if wasTouch then
            if input ~= pointer then
                return
            end
        elseif input.UserInputType ~= Enum.UserInputType.MouseMovement then
            return
        end
        local delta = Vector2.new(input.Position.X, input.Position.Y) - origin
        if moved or delta.Magnitude >= 7 then
            moved = true
            setPosition(instance, position + delta)
        end
    end)
end

local function fitPanel()
    local bounds = viewport.AbsoluteSize
    if bounds.X <= 0 or bounds.Y <= 0 then
        return
    end
    modern.mainScale.Scale = math.min(1, (bounds.X - 20) / 830, (bounds.Y - 20) / 575)
    modern.mainScale.Scale = math.max(0.05, modern.mainScale.Scale)
    modern.islandScale.Scale = math.max(0.05, math.min(1, (bounds.X - 16) / 425, (bounds.Y - 16) / 263))
    task.defer(function()
        if main.Parent then setPosition(main, anchorPosition(main)) end
    end)
end
viewport:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitPanel)
fitPanel()

local function showPanel(expand)
    panelEnabled = true
    if expand then
        isMinimized = false
    end
    refreshVisibility()
end

local function hidePanel()
    cancelBinding()
    panelEnabled = false
    refreshVisibility()
end

local function restorePanel()
    showPanel(true)
end

minimize.Activated:Connect(function()
    cancelBinding()
    isMinimized = true
    refreshVisibility()
end)
close.Activated:Connect(hidePanel)
drag(main, dragHandle)
-- Dynamic Island handles its own mouse/touch interactions below.
;(function() -- V19 visual layer: dashboard and Dynamic Island
    local red = Color3.fromRGB(237, 105, 114)
    local muted = COLORS.Muted
    local function text(parent, value, x, y, w, h, size, bold, color)
        local node = label(parent, value, size, bold)
        node.Position = UDim2.fromOffset(x, y)
        node.Size = UDim2.fromOffset(w, h)
        node.TextColor3 = color or COLORS.Text
        return node
    end
    local function card(parent, x, y, w, h)
        local node = frame(parent, UDim2.fromOffset(w,h), UDim2.fromOffset(x,y), COLORS.Surface)
        round(node, 12); border(node)
        return node
    end
    local function image(parent, source, x,y,w,h, radius, transparent)
        local node = ui("ImageLabel", parent, {
            Position=UDim2.fromOffset(x,y), Size=UDim2.fromOffset(w,h), Image=source,
            BackgroundColor3=COLORS.Surface2, BackgroundTransparency=transparent and 1 or 0,
            BorderSizePixel=0, ScaleType=Enum.ScaleType.Fit,
        })
        if radius then round(node,radius) end
        return node
    end
    local headUrl = "rbxthumb://type=AvatarHeadShot&id="..player.UserId.."&w=150&h=150"
    local avatarUrl = "rbxthumb://type=Avatar&id="..player.UserId.."&w=420&h=420"
    local home = pages.Home
    local hero = card(home, 0,0,580,151); hero.ClipsDescendants = true
    text(hero,"WELCOME BACK,",24,19,320,20,11,false,muted)
    local heroName = text(hero,player.DisplayName,24,40,374,30,23,true)
    local heroUser = text(hero,"@"..player.Name,24,72,360,18,13,false,muted)
    local heroAvatar = image(hero,avatarUrl,397,4,174,165,nil,true)
    local version = text(hero,"  ◈  v1.19",24,106,80,28,12,true,COLORS.Accent)
    version.BackgroundTransparency=0; version.BackgroundColor3=COLORS.Surface2; round(version,7)
    local nameToggle = button(hero,"Name",UDim2.fromOffset(72,28)); nameToggle.Position=UDim2.fromOffset(112,106); nameToggle.TextSize=12
    local avatarToggle = button(hero,"Avatar",UDim2.fromOffset(72,28)); avatarToggle.Position=UDim2.fromOffset(192,106); avatarToggle.TextSize=12
    local nameHidden, avatarHidden = false, false
    nameToggle.Activated:Connect(function()
        nameHidden = not nameHidden
        heroName.Text = nameHidden and "Player" or player.DisplayName
        heroUser.Text = nameHidden and "@hidden" or "@"..player.Name
        nameToggle.TextColor3 = nameHidden and COLORS.Accent or COLORS.Text
    end)
    avatarToggle.Activated:Connect(function()
        avatarHidden = not avatarHidden; heroAvatar.Visible = not avatarHidden
        avatarToggle.TextColor3 = avatarHidden and COLORS.Accent or COLORS.Text
    end)

    local stats = card(home,0,157,580,165)
    text(stats,"FPS",18,10,100,22,11,false,muted)
    text(stats,"Ping",304,10,100,22,11,false,muted)
    local fpsSummary = text(stats,"min —   avg —   max —",133,10,144,22,10,false,muted)
    fpsSummary.TextXAlignment=Enum.TextXAlignment.Right
    local pingSummary = text(stats,"min —   avg —   max —",417,10,145,22,10,false,muted)
    pingSummary.TextXAlignment=Enum.TextXAlignment.Right
    local fpsValue = text(stats,"— fps",18,31,260,26,21,true)
    local pingValue = text(stats,"— ms",304,31,258,26,21,true)
    local function graph(x,color)
        local area = frame(stats, UDim2.fromOffset(258,30), UDim2.fromOffset(x,65))
        local bars = {}
        for i=1,51 do
            local bar=frame(area,UDim2.fromOffset(4,1),UDim2.fromOffset((i-1)*5,30),color)
            bar.AnchorPoint=Vector2.new(0,1); bar.BackgroundTransparency=0.7; bar.Visible=false
            bars[i]=bar
        end
        return bars
    end
    local fpsBars, pingBars = graph(18,COLORS.Green),graph(304,red)
    frame(stats,UDim2.fromOffset(544,1),UDim2.fromOffset(18,99),COLORS.Stroke)
    local playerValue=text(stats,"—",18,108,125,21,14,true)
    local sessionValue=text(stats,"0s",154,108,125,21,14,true)
    local gameValue=text(stats,modern.gameName,290,108,135,21,14,true)
    local modeValue=text(stats,"LocalScript",426,108,135,21,14,true)
    text(stats,"Players",18,130,125,17,11,false,muted)
    text(stats,"Session",154,130,125,17,11,false,muted)
    text(stats,"Game",290,130,135,17,11,false,muted)
    text(stats,"Runtime",426,130,135,17,11,false,muted)

    local gameCard=card(home,0,328,285,167)
    local gameIcon=image(gameCard,"rbxthumb://type=GameIcon&id="..game.GameId.."&w=150&h=150",17,15,48,48,11,false)
    local gameTitle=text(gameCard,modern.gameName,77,15,194,23,14,true)
    local gameInfo=text(gameCard,"Roblox experience",77,39,194,18,11,false,muted)
    local function tile(x,glyph,caption,target)
        local b=button(gameCard,"",UDim2.fromOffset(59,58)); b.Position=UDim2.fromOffset(x,78); border(b)
        local ico=text(b,glyph,0,5,59,27,21,true); ico.TextXAlignment=Enum.TextXAlignment.Center
        local cap=text(b,caption,0,34,59,18,11,false,muted); cap.TextXAlignment=Enum.TextXAlignment.Center
        b.Activated:Connect(function() selectTab(target) end)
    end
    tile(17,"↗","Move","Gerak"); tile(81,"♙","Players","Pemain"); tile(145,"▣","Camera","Kamera"); tile(209,"⚙","Settings","Pengaturan")
    local jobLabel=text(gameCard,"Place "..game.PlaceId,17,140,255,19,10,false,muted)
    local links=card(home,294,328,286,104)
    text(links,"LINKS",18,10,245,20,11,false,muted)
    local featureLink=button(links,"",UDim2.fromOffset(252,51),COLORS.Surface); featureLink.Position=UDim2.fromOffset(17,36)
    text(featureLink,"☷",0,5,30,41,24,true,COLORS.Accent)
    text(featureLink,"Feature list",30,5,172,23,13,true)
    text(featureLink,"8 feature sections",30,26,174,18,11,false,muted)
    local arrow=button(featureLink,"›",UDim2.fromOffset(34,34)); arrow.Position=UDim2.fromOffset(218,8); arrow.TextColor3=muted; arrow.TextSize=23
    featureLink.Activated:Connect(function() selectTab("Bantuan") end)
    arrow.Activated:Connect(function() selectTab("Bantuan") end)
    local activeCard=card(home,294,438,286,57)
    local activeValue=text(activeCard,"0 running",17,6,252,23,14,true)
    local activeNames=text(activeCard,"No active features",17,29,252,19,11,false,muted)

    -- Dynamic Island: compact view and an expanded status panel.
    local compact = frame(launcher, UDim2.fromOffset(210,40))
    local compactBadge = frame(compact,UDim2.fromOffset(28,28),UDim2.fromOffset(7,6),Color3.fromRGB(48,24,35)); round(compactBadge,14)
    local compactLogo=text(compactBadge,"◈",0,0,28,28,21,true,COLORS.Accent); compactLogo.TextXAlignment=Enum.TextXAlignment.Center
    local compactTitle=text(compact,modern.gameName,43,0,108,40,13,true)
    for i,h in ipairs({7,12,19,12,7}) do
        local wave=frame(compact,UDim2.fromOffset(3,h),UDim2.fromOffset(153+(i-1)*5,20),COLORS.Accent)
        wave.AnchorPoint=Vector2.new(0,0.5);round(wave,2)
    end
    local compactCount=text(compact,"0",181,0,22,40,13,true)
    local expanded=frame(launcher,UDim2.fromOffset(425,263)); expanded.Visible=false
    image(expanded,headUrl,20,18,60,60,16,false)
    text(expanded,player.DisplayName,95,23,225,25,15,true)
    local islandGame=text(expanded,modern.gameName,95,48,205,21,13,false,muted)
    local islandSession=text(expanded,"0s",306,22,99,28,21,true); islandSession.TextXAlignment=Enum.TextXAlignment.Right
    local sessionTag=text(expanded,"session",306,51,99,18,12,false,muted);sessionTag.TextXAlignment=Enum.TextXAlignment.Right
    local islandFPS=text(expanded,"— fps",20,87,115,27,21,true)
    local ft=text(expanded,"FRAME RATE",112,91,88,20,11,false,muted);ft.TextXAlignment=Enum.TextXAlignment.Right
    local islandPing=text(expanded,"— ms",225,87,113,27,21,true)
    local pt=text(expanded,"PING",347,91,58,20,11,false,muted);pt.TextXAlignment=Enum.TextXAlignment.Right
    local function meter(x,color)
        local track=frame(expanded,UDim2.fromOffset(180,4),UDim2.fromOffset(x,131),COLORS.Surface2); round(track,2)
        local fill=frame(track,UDim2.fromScale(0,1),nil,color);round(fill,2);return fill
    end
    local fpsMeter,pingMeter=meter(20,COLORS.Green),meter(225,red)
    local function pill(x,w,caption)
        local node=frame(expanded,UDim2.fromOffset(w,38),UDim2.fromOffset(x,150),COLORS.Surface);round(node,19)
        local t=text(node,caption,0,0,w,38,13,false);t.TextXAlignment=Enum.TextXAlignment.Center;return t
    end
    local islandPlayers=pill(20,113,"Players  —")
    local islandRunning=pill(143,115,"Running  0")
    local islandTab=pill(268,137,"Tab  Home")
    local islandStatus=text(expanded,"No active features",20,196,385,22,13,false,muted)
    local islandHint=text(expanded,"Click or press Right Ctrl to open",20,224,385,22,13,false,muted)
    local islandTween
    modern.setIslandExpanded=function(value, immediate)
        if modern.expanded==value and not immediate then return end
        modern.expanded=value
        if islandTween then islandTween:Cancel(); islandTween=nil end
        local goal=UDim2.fromOffset(value and 425 or 210,value and 263 or 40)
        compact.Visible=not value;expanded.Visible=value
        if immediate then launcher.Size=goal;return end
        islandTween=TweenService:Create(launcher,TweenInfo.new(0.28,Enum.EasingStyle.Quint,Enum.EasingDirection.Out),{Size=goal})
        islandTween:Play()
    end
    launcher.MouseEnter:Connect(function()
        if launcher.Visible and UserInputService.PreferredInput~=Enum.PreferredInput.Touch then modern.setIslandExpanded(true) end
    end)
    launcher.MouseLeave:Connect(function()
        if UserInputService.PreferredInput~=Enum.PreferredInput.Touch then modern.setIslandExpanded(false) end
    end)
    launcher.Activated:Connect(function()
        if not launcher.Visible then return end
        if UserInputService.PreferredInput==Enum.PreferredInput.Touch and not modern.expanded then
            modern.setIslandExpanded(true)
        else
            modern.setIslandExpanded(false,true);restorePanel()
        end
    end)
    local outside=UserInputService.InputBegan:Connect(function(input)
        if not launcher.Visible or not modern.expanded then return end
        if input.UserInputType~=Enum.UserInputType.Touch and input.UserInputType~=Enum.UserInputType.MouseButton1 then return end
        local p=Vector2.new(input.Position.X,input.Position.Y)
        local inset=GuiService:GetGuiInset();p-=inset
        local a,z=launcher.AbsolutePosition,launcher.AbsoluteSize
        if p.X<a.X or p.Y<a.Y or p.X>a.X+z.X or p.Y>a.Y+z.Y then modern.setIslandExpanded(false) end
    end)

    task.spawn(function()
        local ok, info=pcall(function() return game:GetService("MarketplaceService"):GetProductInfo(game.PlaceId,Enum.InfoType.Asset) end)
        if not screen.Parent then return end
        if ok and type(info)=="table" and type(info.Name)=="string" and info.Name~="" then modern.gameName=info.Name end
        gameTitle.Text=modern.gameName; gameValue.Text=modern.gameName; compactTitle.Text=modern.gameName
        islandGame.Text=modern.gameName; modern.sidebarGame.Text=modern.gameName
        local creator=ok and type(info)=="table" and type(info.Creator)=="table" and info.Creator.Name
        if creator then gameInfo.Text="by "..creator end
    end)
    local fpsHistory,pingHistory={},{}
    local function add(history,value)
        table.insert(history,value)
        if #history>51 then table.remove(history,1) end
    end
    local function summary(history)
        if #history==0 then return "min —   avg —   max —" end
        local mn,mx,total=math.huge,-math.huge,0
        for _,v in ipairs(history) do mn=math.min(mn,v);mx=math.max(mx,v);total+=v end
        return string.format("min %d   avg %d   max %d",mn,math.round(total/#history),mx)
    end
    local function draw(bars,history,ceiling)
        local start=51-#history
        for i,bar in ipairs(bars) do
            local value=history[i-start];bar.Visible=value~=nil
            if value then
                bar.Size=UDim2.fromOffset(4,math.max(2,math.round(math.clamp(value/ceiling,0,1)*30)))
                bar.BackgroundTransparency=(i==51) and 0 or (0.66-0.35*i/51)
            end
        end
    end
    local function sessionText()
        local seconds=math.floor(os.clock()-modern.sessionStart)
        local h,m,s=math.floor(seconds/3600),math.floor(seconds/60)%60,seconds%60
        if h>0 then return string.format("%dh %02dm",h,m) end
        if m>0 then return string.format("%dm %02ds",m,s) end
        return string.format("%ds",s)
    end
    local elapsed,frames=0,0
    local connection=RunService.RenderStepped:Connect(function(dt)
        elapsed+=dt;frames+=1
        if elapsed<0.35 then return end
        local fps=math.round(frames/elapsed);elapsed=0;frames=0
        local ok,ping=pcall(function() return player:GetNetworkPing()*1000 end)
        ping=ok and math.max(0,math.round(ping)) or nil
        add(fpsHistory,fps);if ping then add(pingHistory,ping) end
        local currentPlayers=tostring(#Players:GetPlayers()).."/"..tostring(Players.MaxPlayers)
        local session=sessionText()
        local running={}
        local function check(flag,name) if flag then table.insert(running,name) end end
        check(isFlying,"Fly");check(walkSpeedEnabled,"Walk Speed");check(modern.flags.Water,"Walk on Water")
        check(modern.flags.ESP,"ESP");check(isSpectating,"Spectate");check(followTarget,"Follow");check(carryTarget,"Carry")
        check(modern.flags.Emote,"Emote");check(teleportOnClick,"Click Teleport");check(hudEnabled,"HUD")
        check(photoActive,"Camera");check(activeWaypoint,"Waypoint")
        local n=#running;local names=n>0 and table.concat(running," · ") or "No active features"
        if main.Visible and selectedTab=="Home" then
            fpsValue.Text=fps.." fps";pingValue.Text=ping and ping.." ms" or "— ms"
            fpsSummary.Text=summary(fpsHistory);pingSummary.Text=summary(pingHistory)
            local maxFps=60;for _,v in ipairs(fpsHistory) do maxFps=math.max(maxFps,v) end
            local maxPing=300;for _,v in ipairs(pingHistory) do maxPing=math.max(maxPing,v) end
            draw(fpsBars,fpsHistory,maxFps);draw(pingBars,pingHistory,maxPing)
            playerValue.Text=currentPlayers;sessionValue.Text=session;activeValue.Text=n.." running";activeNames.Text=names
        end
        if launcher.Visible then
            compactCount.Text=tostring(n);islandSession.Text=session
            islandFPS.Text=fps.." fps";islandPing.Text=ping and ping.." ms" or "— ms"
            fpsMeter.Size=UDim2.fromScale(math.clamp(fps/60,0,1),1)
            pingMeter.Size=UDim2.fromScale(ping and math.clamp(ping/300,0,1) or 0,1)
            islandPlayers.Text="Players  "..currentPlayers;islandRunning.Text="Running  "..n
            islandTab.Text="Tab  "..(modern.labels[selectedTab] or selectedTab);islandStatus.Text=names
            islandHint.Text=UserInputService.PreferredInput==Enum.PreferredInput.Touch and "Tap to open panel" or "Click or press "..keybinds.Panel.Name.." to open"
        end
    end)
    screen.Destroying:Connect(function()
        connection:Disconnect();outside:Disconnect()
        if islandTween then islandTween:Cancel() end
    end)
end)()


;(function() -- restored Movement tab
-- Tetap menggunakan GUI original dengan tambahan Walk Speed dan Walk on Water.
-- Tab lain, kontrol Fly, dan Noclip asli tidak diubah.
local movement = scroller(pages.Gerak, UDim2.fromScale(1, 1))
local movementColors = {
    -- Same colors as the original Panel Fajar V6, no imported blue theme.
    Card = COLORS.Surface,
    Outline = COLORS.Stroke,
    Control = COLORS.Surface2,
}
local function originalMovementCard(height, order)
    local card = listRow(movement, height, order)
    card.BackgroundColor3 = movementColors.Card
    local existingCorner = card:FindFirstChildOfClass("UICorner")
    if existingCorner then
        existingCorner.CornerRadius = UDim.new(0, 11)
    end
    local outline = card:FindFirstChildOfClass("UIStroke")
    if outline then outline.Transparency = 0.15 end
    return card
end

local movementIntro = originalMovementCard(78, 1)
local movementTitle = label(movementIntro, "Fly Movement", 16, true)
movementTitle.Position = UDim2.fromOffset(15, 13)
movementTitle.Size = UDim2.new(1, -134, 0, 25)
local movementDescription = label(movementIntro, "Hold the shortcut + use WASD to move", 12)
movementDescription.Position = UDim2.fromOffset(15, 38)
movementDescription.Size = UDim2.new(1, -135, 0, 27)
movementDescription.TextColor3 = COLORS.Muted
movementDescription.TextWrapped = true
movementDescription.TextTruncate = Enum.TextTruncate.None

local movementStatus = frame(movementIntro, UDim2.fromOffset(104, 31), UDim2.fromOffset(0, 0), movementColors.Control)
movementStatus.AnchorPoint = Vector2.new(1, 0.5)
movementStatus.Position = UDim2.new(1, -12, 0.5, 0)
round(movementStatus, 16)
flyStatusDot = frame(movementStatus, UDim2.fromOffset(9, 9), UDim2.fromOffset(11, 11), COLORS.Green)
round(flyStatusDot, 5)
FlyStatusText = label(movementStatus, "READY", 11, true)
FlyStatusText.Position = UDim2.fromOffset(26, 0)
FlyStatusText.Size = UDim2.new(1, -30, 1, 0)
FlyStatusText.TextColor3 = COLORS.Muted

local movementSettings = originalMovementCard(148, 2)
local settingsTitle = label(movementSettings, "Settings", 15, true)
settingsTitle.Position = UDim2.fromOffset(15, 8)
settingsTitle.Size = UDim2.new(1, -30, 0, 23)

local shortcutLabel = label(movementSettings, "Shortcut key", 14)
shortcutLabel.TextColor3 = COLORS.Muted
shortcutLabel.Position = UDim2.fromOffset(15, 40)
shortcutLabel.Size = UDim2.new(1, -172, 0, 39)

bindButton = button(movementSettings, flyKey.Name, UDim2.fromOffset(142, 36), movementColors.Control)
bindButton.AnchorPoint = Vector2.new(1, 0)
bindButton.Position = UDim2.new(1, -13, 0, 40)
bindButton.TextSize = 13
border(bindButton)
bindingButtons.Fly = bindButton
bindButton.Activated:Connect(function()
    startBinding("Fly")
end)

local settingsDivider = frame(movementSettings, UDim2.new(1, -28, 0, 1), UDim2.fromOffset(14, 84), movementColors.Outline)
settingsDivider.BackgroundTransparency = 0.3

local speedLabel = label(movementSettings, "Fly speed", 14)
speedLabel.TextColor3 = COLORS.Muted
speedLabel.Position = UDim2.fromOffset(15, 95)
speedLabel.Size = UDim2.new(1, -172, 0, 39)

speedInput = textBox(movementSettings, "50", UDim2.fromOffset(142, 36))
speedInput.Text = tostring(flySpeed)
speedInput.Position = UDim2.new(1, -155, 0, 95)
speedInput.BackgroundColor3 = movementColors.Control
speedInput.TextXAlignment = Enum.TextXAlignment.Center
border(speedInput)
speedInput.FocusLost:Connect(function()
    local value = tonumber(speedInput.Text)
    if value and value == value and value < math.huge and value > -math.huge then
        flySpeed = math.max(1, value)
    end
    speedInput.Text = tostring(flySpeed)
end)

-- Keep the existing mobile Fly controls from V6. They are not a Movement-menu option.
flyMobileDock = frame(viewport, UDim2.fromOffset(148, 110),
    UDim2.new(1, -156, 0.60, 0))
flyMobileDock.Name = "FlyMobileControls"
flyMobileDock.Visible = false
local mobileRise = button(flyMobileDock, "Naik ▲", UDim2.fromOffset(148, 50), COLORS.AccentDark)
local mobileLower = button(flyMobileDock, "Turun ▼", UDim2.fromOffset(148, 50), COLORS.AccentDark)
mobileLower.Position = UDim2.fromOffset(0, 57)
local function mobileFlyHold(control, isUp)
    control.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
            if isUp then flyTouchUp = true else flyTouchDown = true end
        end
    end)
    control.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
            if isUp then flyTouchUp = false else flyTouchDown = false end
        end
    end)
end
mobileFlyHold(mobileRise, true)
mobileFlyHold(mobileLower, false)

-- V18: Walk Speed untuk berjalan/berlari biasa, terpisah dari kecepatan Fly.
-- OFF mengembalikan WalkSpeed Humanoid ke nilai sebelum fitur diaktifkan.
local walkSpeedRow = originalMovementCard(96, 3)
local walkSpeedTitle = label(walkSpeedRow, "Walk Speed", 16, true)
walkSpeedTitle.Position = UDim2.fromOffset(15, 7)
walkSpeedTitle.Size = UDim2.new(1, -30, 0, 24)
local walkSpeedHint = label(walkSpeedRow, "Kecepatan jalan/lari biasa (default Roblox: 16).", 12)
walkSpeedHint.Position = UDim2.fromOffset(15, 29)
walkSpeedHint.Size = UDim2.new(1, -30, 0, 19)
walkSpeedHint.TextColor3 = COLORS.Muted

walkSpeedInput = textBox(walkSpeedRow, "32", UDim2.fromOffset(104, 36))
walkSpeedInput.Name = "WalkSpeedInput"
walkSpeedInput.Position = UDim2.new(1, -232, 0, 52)
walkSpeedInput.Text = tostring(walkSpeedValue)
walkSpeedInput.TextXAlignment = Enum.TextXAlignment.Center
border(walkSpeedInput)

local walkSpeedToggle = button(walkSpeedRow, "OFF", UDim2.fromOffset(108, 36), movementColors.Control)
walkSpeedToggle.Name = "WalkSpeedToggle"
walkSpeedToggle.AnchorPoint = Vector2.new(1, 0)
walkSpeedToggle.Position = UDim2.new(1, -12, 0, 52)
border(walkSpeedToggle)

local activeWalkHumanoid
local originalWalkSpeed
local walkSpeedHeartbeat
local walkSpeedAccumulator = 0

local function updateWalkSpeedButton()
    if walkSpeedToggle and walkSpeedToggle.Parent then
        walkSpeedToggle.Text = walkSpeedEnabled and "ON" or "OFF"
        walkSpeedToggle.BackgroundColor3 = walkSpeedEnabled and COLORS.AccentDark or movementColors.Control
    end
end

local function applyWalkSpeed()
    if not walkSpeedEnabled then return end
    local char = player.Character
    local humanoid = char and char:FindFirstChildOfClass("Humanoid")
    if activeWalkHumanoid ~= humanoid then
        activeWalkHumanoid = humanoid
        originalWalkSpeed = humanoid and humanoid.WalkSpeed or nil
    end
    if humanoid and humanoid.Parent and humanoid.Health > 0 and humanoid.WalkSpeed ~= walkSpeedValue then
        humanoid.WalkSpeed = walkSpeedValue
    end
end

-- Periksa berkala juga agar tetap berlaku setelah karakter respawn / game me-reset WalkSpeed.
setWalkSpeedEnabled = function(enabled)
    enabled = enabled == true
    if walkSpeedEnabled == enabled then
        if enabled then applyWalkSpeed() end
        updateWalkSpeedButton()
        return
    end
    walkSpeedEnabled = enabled
    if enabled then
        walkSpeedAccumulator = 0
        applyWalkSpeed()
        if walkSpeedHeartbeat then walkSpeedHeartbeat:Disconnect() end
        walkSpeedHeartbeat = RunService.Heartbeat:Connect(function(dt)
            walkSpeedAccumulator += dt
            if walkSpeedAccumulator >= 0.2 then
                walkSpeedAccumulator = 0
                applyWalkSpeed()
            end
        end)
    else
        if walkSpeedHeartbeat then
            walkSpeedHeartbeat:Disconnect()
            walkSpeedHeartbeat = nil
        end
        if activeWalkHumanoid and activeWalkHumanoid.Parent and originalWalkSpeed ~= nil then
            activeWalkHumanoid.WalkSpeed = originalWalkSpeed
        end
        activeWalkHumanoid = nil
        originalWalkSpeed = nil
    end
    updateWalkSpeedButton()
end

setWalkSpeedValue = function(value)
    local number = tonumber(value)
    if number and number == number and number < math.huge and number > -math.huge then
        walkSpeedValue = math.clamp(math.floor(number + 0.5), 1, 500)
    end
    if walkSpeedInput and walkSpeedInput.Parent then
        walkSpeedInput.Text = tostring(walkSpeedValue)
    end
    if walkSpeedEnabled then applyWalkSpeed() end
end

stopWalkSpeed = function()
    setWalkSpeedEnabled(false)
end

walkSpeedInput.FocusLost:Connect(function()
    setWalkSpeedValue(walkSpeedInput.Text)
end)
walkSpeedToggle.Activated:Connect(function()
    -- Baca nilai di kotak meski belum keluar dari fokus saat tombol ditekan.
    setWalkSpeedValue(walkSpeedInput.Text)
    setWalkSpeedEnabled(not walkSpeedEnabled)
end)

-- V17: Walk on Water (platform lokal sementara di permukaan air).
-- Tidak menyentuh sistem Fly / Noclip asli.
local waterWalkEnabled = false
local waterWalkConnection
local waterWalkPart
local waterWalkWasSupported = false

local waterRow = originalMovementCard(82, 4)
local waterTitle = label(waterRow, "Walk on Water", 16, true)
waterTitle.Position = UDim2.fromOffset(15, 9)
waterTitle.Size = UDim2.new(1, -133, 0, 25)
local waterHint = label(waterRow, "Berjalan di atas air tanpa menyalakan Fly.", 12)
waterHint.Position = UDim2.fromOffset(15, 33)
waterHint.Size = UDim2.new(1, -133, 0, 38)
waterHint.TextWrapped = true
waterHint.TextTruncate = Enum.TextTruncate.None
waterHint.TextColor3 = COLORS.Muted
local waterToggle = button(waterRow, "OFF", UDim2.fromOffset(108, 40), movementColors.Control)
waterToggle.AnchorPoint = Vector2.new(1, 0.5)
waterToggle.Position = UDim2.new(1, -12, 0.5, 0)
border(waterToggle)

local function hideWaterPlatform()
    waterWalkWasSupported = false
    if waterWalkPart and waterWalkPart.Parent then
        waterWalkPart.CanCollide = false
        waterWalkPart.CFrame = CFrame.new(0, -100000, 0)
    end
end

local function isWaterSurface(hit)
    if not hit or not hit.Instance then return false end
    if hit.Material == Enum.Material.Water then return true end
    if hit.Instance:IsA("BasePart") then
        local name = hit.Instance.Name:lower()
        return name:find("water", 1, true) ~= nil
            or name:find("ocean", 1, true) ~= nil
            or name:find("river", 1, true) ~= nil
            or name:find("lake", 1, true) ~= nil
            or name:find("sea", 1, true) ~= nil
    end
    return false
end

local function updateWaterWalking()
    if not waterWalkEnabled or isFlying then
        hideWaterPlatform()
        return
    end
    local char = player.Character
    local human = char and char:FindFirstChildOfClass("Humanoid")
    local root = char and char:FindFirstChild("HumanoidRootPart")
    if not char or not human or human.Health <= 0 or not root or not waterWalkPart then
        hideWaterPlatform()
        return
    end

    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = {char, waterWalkPart}
    params.IgnoreWater = false
    params.RespectCanCollide = false
    local hit = Workspace:Raycast(
        root.Position + Vector3.new(0, 8, 0),
        Vector3.new(0, -26, 0),
        params
    )
    if not isWaterSurface(hit) or math.abs(root.Position.Y - hit.Position.Y) > 15 then
        hideWaterPlatform()
        return
    end

    -- Bagian atas platform tepat di sekitar permukaan air.
    local surfaceY = hit.Position.Y
    waterWalkPart.Size = Vector3.new(15, 0.6, 15)
    waterWalkPart.CFrame = CFrame.new(root.Position.X, surfaceY - 0.32, root.Position.Z)
    waterWalkPart.CanCollide = true

    -- Jika fitur diaktifkan ketika sedang berenang, angkat sekali ke permukaan.
    if not waterWalkWasSupported then
        local desiredY = surfaceY + math.max(2.7, human.HipHeight + root.Size.Y / 2 + 0.7)
        if root.Position.Y < desiredY - 0.7 and root.Position.Y > surfaceY - 8 then
            root.CFrame = CFrame.new(root.Position.X, desiredY, root.Position.Z) * root.CFrame.Rotation
            root.AssemblyLinearVelocity = Vector3.new(
                root.AssemblyLinearVelocity.X,
                math.max(0, root.AssemblyLinearVelocity.Y),
                root.AssemblyLinearVelocity.Z
            )
            human:ChangeState(Enum.HumanoidStateType.GettingUp)
        end
    end
    waterWalkWasSupported = true
end

stopWalkOnWater = function()
    waterWalkEnabled = false
    modern.flags.Water = false
    if waterWalkConnection then
        waterWalkConnection:Disconnect()
        waterWalkConnection = nil
    end
    if waterWalkPart then
        waterWalkPart:Destroy()
        waterWalkPart = nil
    end
    waterWalkWasSupported = false
    if waterToggle and waterToggle.Parent then
        waterToggle.Text = "OFF"
        waterToggle.BackgroundColor3 = movementColors.Control
    end
end

waterToggle.Activated:Connect(function()
    if waterWalkEnabled then
        stopWalkOnWater()
        return
    end
    waterWalkEnabled = true
    modern.flags.Water = true
    waterWalkWasSupported = false
    waterWalkPart = Instance.new("Part")
    waterWalkPart.Name = "FajarWaterWalk_Local"
    waterWalkPart.Anchored = true
    waterWalkPart.Transparency = 1
    waterWalkPart.CanCollide = false
    waterWalkPart.CanTouch = false
    waterWalkPart.CanQuery = false
    waterWalkPart.CastShadow = false
    waterWalkPart.Size = Vector3.new(15, 0.6, 15)
    waterWalkPart.CFrame = CFrame.new(0, -100000, 0)
    waterWalkPart.Parent = Workspace
    waterWalkConnection = RunService.Stepped:Connect(updateWaterWalking)
    waterToggle.Text = "ON"
    waterToggle.BackgroundColor3 = COLORS.AccentDark
    updateWaterWalking()
end)

end)() -- restored Movement tab

-- Player list. Rows stay mounted while searching so thumbnails are only requested once.
;(function()
local search = textBox(pages.Pemain, "Cari nama atau @username", UDim2.new(1, -6, 0, 44))
local playerList = scroller(pages.Pemain, UDim2.new(1, 0, 1, -154), 95)
local prevSpectate = button(pages.Pemain, "◀ Prev", UDim2.new(0.24, -2, 0, 38))
prevSpectate.Position = UDim2.fromOffset(0, 51)
local nextSpectate = button(pages.Pemain, "Next ▶", UDim2.new(0.24, -2, 0, 38))
nextSpectate.Position = UDim2.new(0.25, 0, 0, 51)
local stopSpectateButton = button(pages.Pemain, "Stop Pantau", UDim2.new(0.25, -2, 0, 38))
stopSpectateButton.Position = UDim2.new(0.50, 0, 0, 51)
local returnPlayerButton = button(pages.Pemain, "Balik", UDim2.new(0.24, -2, 0, 38))
returnPlayerButton.Position = UDim2.new(0.76, 0, 0, 51)
prevSpectate.Activated:Connect(function() cycleSpectate(-1) end)
nextSpectate.Activated:Connect(function() cycleSpectate(1) end)
stopSpectateButton.Activated:Connect(stopSpectating)
returnPlayerButton.Activated:Connect(function() doReturnTeleport() end)

local inspectorLabel = label(pages.Pemain, "Tekan Info pada pemain untuk melihat detail.", 13)
inspectorLabel.Position = UDim2.new(0, 5, 1, -53)
inspectorLabel.Size = UDim2.new(1, -155, 0, 51)
inspectorLabel.TextWrapped = true
inspectorLabel.TextTruncate = Enum.TextTruncate.None
inspectorLabel.TextColor3 = COLORS.Muted
-- Gaya gendong asli: tidak ada pose bayi atau animasi khusus.
local carryStyles = { "Punggung", "Bahu", "Depan" }
local carryStyleIndex = 1
local carryStyleButton = button(pages.Pemain, "Gendong: Punggung", UDim2.fromOffset(147, 42))
carryStyleButton.Position = UDim2.new(1, -149, 1, -47)
carryStyleButton.TextSize = 12
carryStyleButton.Activated:Connect(function()
    carryStyleIndex = (carryStyleIndex % #carryStyles) + 1
    carryStyleButton.Text = "Gendong: " .. carryStyles[carryStyleIndex]
end)
local inspectElapsed = 0
RunService.Heartbeat:Connect(function(dt)
    inspectElapsed += dt
    if inspectElapsed < 0.4 then return end
    inspectElapsed = 0
    if not inspectedPlayer or selectedTab ~= "Pemain" then return end
    if inspectedPlayer.Parent ~= Players then
        inspectorLabel.Text = "Pemain sudah keluar."
        return
    end
    local theirChar = inspectedPlayer.Character
    local hum = theirChar and theirChar:FindFirstChildOfClass("Humanoid")
    local root = theirChar and theirChar:FindFirstChild("HumanoidRootPart")
    local myChar = player.Character
    local myRoot = myChar and myChar:FindFirstChild("HumanoidRootPart")
    local distance = root and myRoot and math.floor((root.Position - myRoot.Position).Magnitude) or nil
    inspectorLabel.Text = string.format("@%s | HP: %s | Jarak: %s stud | %s",
        inspectedPlayer.Name, hum and math.floor(hum.Health) or "?",
        distance or "?", (hum and hum.Health > 0) and "Aktif" or "Tidak aktif")
end)
local emptyPlayers = label(playerList, "Belum ada pemain lain.", 15)
emptyPlayers.Size = UDim2.new(1, -16, 0, 48)
emptyPlayers.Position = UDim2.fromOffset(8, 0)
emptyPlayers.TextXAlignment = Enum.TextXAlignment.Center
emptyPlayers.TextColor3 = COLORS.Muted

local cycleSpectate
local playerRows = {}
local favorites = modern.favoriteStore.Players
local thumbnails = {}
local followCycle = 0
local carryLoop
local carryHumanoid
local carryOriginalPlatformStand
local carryOriginalAutoRotate
local followMessage

rememberTeleport = function()
    local character = player.Character
    local root = character and character:FindFirstChild("HumanoidRootPart")
    if root then lastTeleportCFrame = root.CFrame end
end

doReturnTeleport = function()
    local char = player.Character
    if not char or not char:FindFirstChild("HumanoidRootPart") or not lastTeleportCFrame then
        return false
    end
    if stopCarry then stopCarry() end
    if stopFollow then stopFollow() end
    local previous = char:GetPivot()
    char:PivotTo(lastTeleportCFrame)
    lastTeleportCFrame = previous
    return true
end

stopFollow = function()
    followTarget = nil
    followCycle += 1
    if refreshPlayerActions then refreshPlayerActions() end
end

startFollow = function(target)
    if target == player then return end
    if stopCarry then stopCarry() end
    if isFlying then stopFly() end
    stopFollow()
    followTarget = target
    followCycle += 1
    local cycle = followCycle
    task.spawn(function()
        while followTarget == target and followCycle == cycle do
            local char = player.Character
            local theirChar = target.Character
            local myHum = char and char:FindFirstChildOfClass("Humanoid")
            local myRoot = char and char:FindFirstChild("HumanoidRootPart")
            local theirRoot = theirChar and theirChar:FindFirstChild("HumanoidRootPart")
            if myHum and myRoot and theirRoot and myHum.Health > 0 then
                local desired = (theirRoot.CFrame * CFrame.new(0, 0, 4)).Position
                if (myRoot.Position - desired).Magnitude > 3 then
                    myHum:MoveTo(desired)
                else
                    myHum:MoveTo(myRoot.Position)
                end
            end
            task.wait(0.32)
        end
    end)
    if refreshPlayerActions then refreshPlayerActions() end
end

-- Gendong sederhana: hanya mengikuti posisi target, tanpa menggerakkan sendi
-- atau memainkan/memodifikasi animasi gendong.
stopCarry = function()
    if carryLoop then
        carryLoop:Disconnect()
        carryLoop = nil
    end
    carryTarget = nil
    if carryHumanoid and carryHumanoid.Parent then
        carryHumanoid.PlatformStand = carryOriginalPlatformStand or false
        if carryOriginalAutoRotate ~= nil then
            carryHumanoid.AutoRotate = carryOriginalAutoRotate
        end
    end
    carryHumanoid = nil
    carryOriginalPlatformStand = nil
    carryOriginalAutoRotate = nil
    refreshNoclip()
    if refreshPlayerActions then refreshPlayerActions() end
end

startCarry = function(target)
    if not target or target == player then return end
    stopFollow()
    if isFlying then stopFly() end
    if stopEmotePlayback then stopEmotePlayback() end
    stopCarry()

    local char = player.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local theirChar = target.Character
    local theirRoot = theirChar and theirChar:FindFirstChild("HumanoidRootPart")
    local theirHum = theirChar and theirChar:FindFirstChildOfClass("Humanoid")
    if not root or not hum or hum.Health <= 0
        or not theirRoot or not theirHum or theirHum.Health <= 0 then return end

    rememberTeleport()
    carryTarget = target
    carryHumanoid = hum
    carryOriginalPlatformStand = hum.PlatformStand
    carryOriginalAutoRotate = hum.AutoRotate
    hum.PlatformStand = true
    hum.AutoRotate = false
    refreshNoclip()

    carryLoop = RunService.RenderStepped:Connect(function()
        if carryTarget ~= target or player.Character ~= char or not char.Parent then
            stopCarry()
            return
        end
        local targetChar = target.Character
        local targetRoot = targetChar and targetChar:FindFirstChild("HumanoidRootPart")
        local targetHum = targetChar and targetChar:FindFirstChildOfClass("Humanoid")
        if targetChar ~= theirChar or not targetRoot or not targetHum
            or targetHum.Health <= 0 or hum.Health <= 0 then
            stopCarry()
            return
        end

        local offset
        if carryStyleIndex == 2 then
            offset = CFrame.new(0, 2.9, 0) -- Bahu
        elseif carryStyleIndex == 3 then
            offset = CFrame.new(0, 0.8, -1.2) * CFrame.Angles(0, math.pi, 0) -- Depan
        else
            offset = CFrame.new(0, 1.65, 0.9) -- Punggung
        end
        char:PivotTo(targetRoot.CFrame * offset)
        root.AssemblyLinearVelocity = Vector3.zero
        root.AssemblyAngularVelocity = Vector3.zero
    end)
    if refreshPlayerActions then refreshPlayerActions() end
end

cycleSpectate = function(step)
    local available = {}
    for _, target in ipairs(Players:GetPlayers()) do
        if target ~= player and target.Character and target.Character:FindFirstChildOfClass("Humanoid") then
            table.insert(available, target)
        end
    end
    table.sort(available, function(a,b) return a.Name:lower() < b.Name:lower() end)
    if #available == 0 then stopSpectating(); return end
    local index = table.find(available, spectateTarget) or (step > 0 and 0 or 1)
    startSpectating(available[((index - 1 + step) % #available) + 1])
end

local function layoutPlayerRow(entry)
    local narrow = content.AbsoluteSize.X / math.max(modern.mainScale.Scale, 0.05) < 393
    entry.row.Size = UDim2.new(1, -6, 0, narrow and 149 or 108)
    entry.actions.AnchorPoint = Vector2.new(1, 0)
    if narrow then
        entry.actions.Position = UDim2.new(1, -8, 0, 52)
        entry.actions.Size = UDim2.new(1, -16, 0, 44)
    else
        entry.actions.Position = UDim2.new(1, -8, 0, 9)
        entry.actions.Size = UDim2.fromOffset(184, 44)
    end
    entry.extras.AnchorPoint = Vector2.new(1, 0)
    entry.extras.Position = UDim2.new(1, -8, 0, narrow and 100 or 60)
    entry.extras.Size = narrow and UDim2.new(1, -16, 0, 43) or UDim2.fromOffset(274, 40)
    local textOffset = narrow and 64 or 254
    entry.displayName.Size = UDim2.new(1, -textOffset, 0, 21)
    entry.username.Size = UDim2.new(1, -textOffset, 0, 19)
end

content:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
    for _, entry in pairs(playerRows) do
        layoutPlayerRow(entry)
    end
end)

local function createPlayerRow(target)
    if target == player or playerRows[target] then
        return
    end

    local row = listRow(playerList, 62, 0)
    row.Name = target.Name
    local avatar = ui("ImageLabel", row, {
        Position = UDim2.fromOffset(9, 8),
        Size = UDim2.fromOffset(38, 38),
        BackgroundColor3 = COLORS.Surface2,
        BorderSizePixel = 0,
        Image = thumbnails[target.UserId] or "",
    })
    round(avatar, 19)
    if not thumbnails[target.UserId] then
        task.spawn(function()
            local ok, image, ready = pcall(function()
                return Players:GetUserThumbnailAsync(
                    target.UserId,
                    Enum.ThumbnailType.HeadShot,
                    Enum.ThumbnailSize.Size150x150
                )
            end)
            if ok then
                if ready then
                    thumbnails[target.UserId] = image
                end
                if avatar.Parent then
                    avatar.Image = image
                end
            end
        end)
    end

    local displayName = label(row, target.DisplayName, 16, true)
    displayName.Position = UDim2.fromOffset(55, 7)
    local username = label(row, "@" .. target.Name, 13)
    username.Position = UDim2.fromOffset(55, 27)
    username.TextColor3 = COLORS.Muted

    local actions = frame(row, UDim2.fromOffset(184, 44))
    local favorite = button(actions, "☆", UDim2.new(0.25, -3, 1, 0))
    favorite.Name = "Favorit"
    favorite.TextSize = 20
    local watch = button(actions, "Pantau", UDim2.new(0.45, -4, 1, 0))
    watch.Position = UDim2.fromScale(0.25, 0)
    local teleport = button(actions, "TP", UDim2.new(0.30, 0, 1, 0))
    teleport.Name = "Teleport"
    teleport.Position = UDim2.fromScale(0.70, 0)

    favorite.Activated:Connect(function()
        favorites[target.UserId] = not favorites[target.UserId] or nil
        modern.favoriteStore.save()
        updatePlayerList()
    end)
    watch.Activated:Connect(function()
        if isSpectating and spectateTarget == target then
            stopSpectating()
        else
            startSpectating(target)
        end
    end)
    teleport.Activated:Connect(function()
        local myCharacter = player.Character
        local targetCharacter = target.Character
        if not myCharacter or not targetCharacter then
            return
        end
        local myRoot = myCharacter:FindFirstChild("HumanoidRootPart")
        local targetRoot = targetCharacter:FindFirstChild("HumanoidRootPart")
        if myRoot and targetRoot then
            if stopCarry then stopCarry() end
            if stopFollow then stopFollow() end
            rememberTeleport()
            myCharacter:PivotTo(targetRoot.CFrame * CFrame.new(0, 0, 3))
        end
    end)

    local extras = frame(row, UDim2.fromOffset(274, 40))
    local followAction = button(extras, "Ikuti", UDim2.new(0.33, -3, 1, 0))
    local carryAction = button(extras, "Gendong", UDim2.new(0.34, -3, 1, 0))
    carryAction.Position = UDim2.fromScale(0.33, 0)
    local inspectAction = button(extras, "Info", UDim2.new(0.33, 0, 1, 0))
    inspectAction.Position = UDim2.fromScale(0.67, 0)
    followAction.Activated:Connect(function()
        if followTarget == target then stopFollow() else startFollow(target) end
    end)
    carryAction.Activated:Connect(function()
        if carryTarget == target then stopCarry() else startCarry(target) end
    end)
    inspectAction.Activated:Connect(function()
        inspectedPlayer = target
        selectTab("Pemain")
    end)

    local entry = {
        target = target,
        row = row,
        displayName = displayName,
        username = username,
        actions = actions,
        extras = extras,
        followAction = followAction,
        carryAction = carryAction,
        favorite = favorite,
        watch = watch,
        searchText = string.lower(target.DisplayName .. " @" .. target.Name),
    }
    playerRows[target] = entry
    layoutPlayerRow(entry)
end

updatePlayerList = function()
    local query = string.lower(search.Text):match("^%s*(.-)%s*$")
    local sorted = {}
    for _, entry in pairs(playerRows) do
        entry.row.Visible = query == "" or string.find(entry.searchText, query, 1, true) ~= nil
        if entry.row.Visible then
            table.insert(sorted, entry)
        end
    end
    table.sort(sorted, function(left, right)
        local leftFavorite = favorites[left.target.UserId] == true
        local rightFavorite = favorites[right.target.UserId] == true
        if leftFavorite ~= rightFavorite then
            return leftFavorite
        end
        return string.lower(left.target.Name) < string.lower(right.target.Name)
    end)
    for index, entry in ipairs(sorted) do
        local favorite = favorites[entry.target.UserId]
        local watching = isSpectating and spectateTarget == entry.target
        entry.row.LayoutOrder = index
        entry.favorite.Text = favorite and "★" or "☆"
        entry.favorite.TextColor3 = favorite and COLORS.Yellow or COLORS.Muted
        entry.watch.Text = watching and "Stop" or "Pantau"
        entry.watch.BackgroundColor3 = watching and COLORS.AccentDark or COLORS.Surface2
        entry.followAction.Text = followTarget == entry.target and "Stop Ikuti" or "Ikuti"
        entry.carryAction.Text = carryTarget == entry.target and "Lepas" or "Gendong"
        entry.followAction.BackgroundColor3 = followTarget == entry.target and COLORS.AccentDark or COLORS.Surface2
        entry.carryAction.BackgroundColor3 = carryTarget == entry.target and COLORS.AccentDark or COLORS.Surface2
    end
    emptyPlayers.Visible = #sorted == 0
    emptyPlayers.Text = query == "" and "Belum ada pemain lain." or "Pemain tidak ditemukan."
end
refreshPlayerActions = function()
    if updatePlayerList then updatePlayerList() end
end

search:GetPropertyChangedSignal("Text"):Connect(updatePlayerList)
Players.PlayerAdded:Connect(function(target)
    createPlayerRow(target)
    updatePlayerList()
end)
Players.PlayerRemoving:Connect(function(target)
    if followTarget == target then stopFollow() end
    if carryTarget == target then stopCarry() end
    if inspectedPlayer == target then inspectedPlayer = nil end
    local entry = playerRows[target]
    if entry then
        playerRows[target] = nil
        entry.row:Destroy()
        updatePlayerList()
    end
end)
for _, target in ipairs(Players:GetPlayers()) do
    createPlayerRow(target)
end
updatePlayerList()

-- Click to teleport (PC only), protected against GUI clicks and photo mode.
UserInputService.InputBegan:Connect(function(input, processed)
    if processed or not teleportOnClick or photoActive or isSpectating or isBinding then return end
    if input.UserInputType ~= Enum.UserInputType.MouseButton1 then return end
    if UserInputService:GetFocusedTextBox() then return end
    local mouse = UserInputService:GetMouseLocation()
    for _, guiObject in ipairs(playerGui:GetGuiObjectsAtPosition(mouse.X - GuiService:GetGuiInset().X, mouse.Y - GuiService:GetGuiInset().Y)) do
        if guiObject:IsDescendantOf(main) or guiObject:IsDescendantOf(launcher) then return end
    end
    local char = player.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    if not root or not camera then return end
    local ray = camera:ViewportPointToRay(mouse.X, mouse.Y)
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = {char}
    local hit = Workspace:Raycast(ray.Origin, ray.Direction * 1500, params)
    if hit then
        if stopCarry then stopCarry() end
        if stopFollow then stopFollow() end
        rememberTeleport()
        char:PivotTo(CFrame.new(hit.Position + Vector3.new(0, 3, 0)) * root.CFrame.Rotation)
    end
end)

end)() -- player UI / player actions / click teleport


--==================================================
-- V17: ESP PLAYER (lokal, dengan target dan varian independen)
--==================================================
;(function()
    local page = scroller(pages.ESP, UDim2.fromScale(1, 1))
    local espEnabled = false
    local espFilter = "Semua"
    local chosenPlayer = nil
    local espDistance = 2500
    local espPalette = {
        {name = "Biru", color = COLORS.Accent},
        {name = "Hijau", color = COLORS.Green},
        {name = "Putih", color = Color3.fromRGB(250, 250, 250)},
        {name = "Merah", color = Color3.fromRGB(255, 120, 120)},
        {name = "Ungu", color = Color3.fromRGB(191, 143, 255)},
        {name = "Kuning", color = COLORS.Yellow},
    }
    local paletteIndex = 1
    local espFlags = {
        Chams = false, Outline = true, Box = false, CornerBox = false,
        Tracer = false, Name = true, Distance = true, Health = false,
        Skeleton = false, HeadDot = false,
    }
    local espEntries = {}
    local espConnections = {}
    local espDead = false
    local espTick = 0

    local espGui = ui("ScreenGui", playerGui, {
        Name = "FajarESPOverlay",
        ResetOnSpawn = false,
        DisplayOrder = 19,
        ScreenInsets = Enum.ScreenInsets.None,
        ClipToDeviceSafeArea = false,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
        Enabled = false,
    })
    local espCanvas = frame(espGui, UDim2.fromScale(1, 1))
    espCanvas.Name = "Overlay2D"
    local function trackConnection(c)
        table.insert(espConnections, c)
        return c
    end

    -- 2D GUI dibuat memakai Instance Roblox biasa; tidak perlu Drawing API.
    local function newLine(targetEntry)
        local line = ui("Frame", espCanvas, {
            Name = "ESPLine", Size = UDim2.fromOffset(0, 2),
            AnchorPoint = Vector2.new(0.5, 0.5),
            BackgroundColor3 = espPalette[paletteIndex].color,
            BackgroundTransparency = 0,
            BorderSizePixel = 0, Visible = false, ZIndex = 3,
        })
        table.insert(targetEntry.drawables, line)
        return line
    end

    local function drawLine(obj, pointA, pointB, width, color)
        local delta = pointB - pointA
        local length = delta.Magnitude
        if length < 2 then
            obj.Visible = false
            return
        end
        obj.Position = UDim2.fromOffset((pointA.X + pointB.X) / 2, (pointA.Y + pointB.Y) / 2)
        obj.Size = UDim2.fromOffset(length, width)
        obj.Rotation = math.deg(math.atan2(delta.Y, delta.X))
        obj.BackgroundColor3 = color
        obj.Visible = true
    end

    local function makeEntry(target)
        local entry = {drawables = {}, player = target, character = nil, highlight = nil}
        entry.box = {}
        entry.corners = {}
        entry.skeleton = {}
        for i = 1, 4 do entry.box[i] = newLine(entry) end
        for i = 1, 8 do entry.corners[i] = newLine(entry) end
        entry.tracer = newLine(entry)
        for i = 1, 15 do entry.skeleton[i] = newLine(entry) end
        entry.tag = ui("TextLabel", espCanvas, {
            Name = "ESPTag", Size = UDim2.fromOffset(290, 22),
            AnchorPoint = Vector2.new(0.5, 0.5),
            Text = "", Font = Enum.Font.BuilderSansBold,
            TextSize = 13, TextColor3 = espPalette[paletteIndex].color,
            TextStrokeColor3 = Color3.new(0, 0, 0),
            TextStrokeTransparency = 0.2,
            BackgroundTransparency = 1, BorderSizePixel = 0,
            TextTruncate = Enum.TextTruncate.AtEnd,
            ZIndex = 5, Visible = false,
        })
        table.insert(entry.drawables, entry.tag)
        entry.healthBg = ui("Frame", espCanvas, {
            Name = "ESPHealthBG", Size = UDim2.fromOffset(5, 60),
            BackgroundColor3 = Color3.fromRGB(20, 20, 20),
            BorderSizePixel = 0, Visible = false, ZIndex = 3,
        })
        entry.healthFill = ui("Frame", entry.healthBg, {
            Name = "ESPHealthFill", Size = UDim2.fromScale(1, 1),
            BackgroundColor3 = COLORS.Green, BorderSizePixel = 0,
            ZIndex = 4,
        })
        table.insert(entry.drawables, entry.healthBg)
        entry.headDot = ui("Frame", espCanvas, {
            Name = "ESPHead", Size = UDim2.fromOffset(9, 9),
            AnchorPoint = Vector2.new(0.5, 0.5),
            BackgroundColor3 = espPalette[paletteIndex].color,
            BorderSizePixel = 0, Visible = false, ZIndex = 6,
        })
        round(entry.headDot, 8)
        table.insert(entry.drawables, entry.headDot)
        espEntries[target] = entry
        return entry
    end

    local function hideEntry(entry)
        if not entry then return end
        for _, obj in ipairs(entry.drawables) do
            if obj and obj.Parent then obj.Visible = false end
        end
        if entry.highlight and entry.highlight.Parent then
            entry.highlight.Enabled = false
        end
    end

    local function destroyEntry(target)
        local entry = espEntries[target]
        if not entry then return end
        hideEntry(entry)
        for _, obj in ipairs(entry.drawables) do obj:Destroy() end
        if entry.highlight then entry.highlight:Destroy() end
        espEntries[target] = nil
    end

    local function ensureHighlight(entry, char)
        if entry.character ~= char or not entry.highlight or not entry.highlight.Parent then
            if entry.highlight then entry.highlight:Destroy() end
            entry.character = char
            entry.highlight = Instance.new("Highlight")
            entry.highlight.Name = "FajarESP_Local"
            entry.highlight.Adornee = char
            entry.highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
            entry.highlight.FillTransparency = 0.73
            entry.highlight.OutlineTransparency = 0
            entry.highlight.Enabled = false
            entry.highlight.Parent = char
        end
        entry.highlight.FillColor = espPalette[paletteIndex].color
        entry.highlight.OutlineColor = espPalette[paletteIndex].color
        entry.highlight.FillTransparency = espFlags.Chams and 0.73 or 1
        entry.highlight.OutlineTransparency = espFlags.Outline and 0 or 1
        entry.highlight.Enabled = espFlags.Chams or espFlags.Outline
    end

    local bonesR15 = {
        {"Head", "UpperTorso"}, {"UpperTorso", "LowerTorso"},
        {"UpperTorso", "LeftUpperArm"}, {"LeftUpperArm", "LeftLowerArm"},
        {"LeftLowerArm", "LeftHand"},
        {"UpperTorso", "RightUpperArm"}, {"RightUpperArm", "RightLowerArm"},
        {"RightLowerArm", "RightHand"},
        {"LowerTorso", "LeftUpperLeg"}, {"LeftUpperLeg", "LeftLowerLeg"},
        {"LeftLowerLeg", "LeftFoot"},
        {"LowerTorso", "RightUpperLeg"}, {"RightUpperLeg", "RightLowerLeg"},
        {"RightLowerLeg", "RightFoot"},
    }
    local bonesR6 = {
        {"Head", "Torso"}, {"Torso", "Left Arm"}, {"Torso", "Right Arm"},
        {"Torso", "Left Leg"}, {"Torso", "Right Leg"},
    }

    local function findBoxOnScreen(char, cam)
        local ok, boundingFrame, boundingSize = pcall(function()
            return char:GetBoundingBox()
        end)
        if not ok then return nil end
        local half = Vector3.new(
            math.clamp(boundingSize.X / 2, 1.2, 4.5),
            math.clamp(boundingSize.Y / 2, 2.25, 6),
            math.clamp(boundingSize.Z / 2, 1, 4)
        )
        local left, top, right, bottom = math.huge, math.huge, -math.huge, -math.huge
        for ix = -1, 1, 2 do
            for iy = -1, 1, 2 do
                for iz = -1, 1, 2 do
                    local world = boundingFrame:PointToWorldSpace(Vector3.new(
                        ix * half.X, iy * half.Y, iz * half.Z
                    ))
                    local pt = cam:WorldToViewportPoint(world)
                    if pt.Z <= 0 then return nil end
                    left = math.min(left, pt.X)
                    right = math.max(right, pt.X)
                    top = math.min(top, pt.Y)
                    bottom = math.max(bottom, pt.Y)
                end
            end
        end
        if right - left < 2 or bottom - top < 4 then return nil end
        return left, top, right, bottom
    end

    local function updateOne(target, cam)
        local entry = espEntries[target]
        local char = target.Character
        local human = char and char:FindFirstChildOfClass("Humanoid")
        local root = char and char:FindFirstChild("HumanoidRootPart")
        if not char or not human or human.Health <= 0 or not root then
            hideEntry(entry)
            return false
        end
        local cameraDistance = (cam.CFrame.Position - root.Position).Magnitude
        if cameraDistance > espDistance then
            hideEntry(entry)
            return false
        end
        local center, centerVisible = cam:WorldToViewportPoint(root.Position)
        if center.Z <= 0 or not centerVisible then
            hideEntry(entry)
            return false
        end
        if not entry then entry = makeEntry(target) end
        ensureHighlight(entry, char)
        -- Semua elemen 2D disembunyikan lalu hanya varian pilihan yang dinyalakan.
        for _, obj in ipairs(entry.drawables) do obj.Visible = false end
        local x1, y1, x2, y2 = findBoxOnScreen(char, cam)
        if not x1 then return true end
        local tint = espPalette[paletteIndex].color
        local a = Vector2.new(x1, y1)
        local b = Vector2.new(x2, y1)
        local c = Vector2.new(x2, y2)
        local d = Vector2.new(x1, y2)
        if espFlags.Box then
            drawLine(entry.box[1], a, b, 2, tint)
            drawLine(entry.box[2], b, c, 2, tint)
            drawLine(entry.box[3], c, d, 2, tint)
            drawLine(entry.box[4], d, a, 2, tint)
        end
        if espFlags.CornerBox then
            local length = math.clamp(math.min(x2 - x1, y2 - y1) * 0.22, 5, 21)
            local pts = {
                {a, a + Vector2.new(length, 0)},
                {a, a + Vector2.new(0, length)},
                {b, b - Vector2.new(length, 0)},
                {b, b + Vector2.new(0, length)},
                {c, c - Vector2.new(length, 0)},
                {c, c - Vector2.new(0, length)},
                {d, d + Vector2.new(length, 0)},
                {d, d - Vector2.new(0, length)},
            }
            for index, segment in ipairs(pts) do
                drawLine(entry.corners[index], segment[1], segment[2], 2, tint)
            end
        end
        if espFlags.Tracer then
            local viewportSize = cam.ViewportSize
            drawLine(entry.tracer,
                Vector2.new(viewportSize.X / 2, viewportSize.Y - 6),
                Vector2.new((x1 + x2) / 2, y2), 1.5, tint)
        end
        if espFlags.Name or espFlags.Distance then
            local parts = {}
            if espFlags.Name then
                table.insert(parts, target.DisplayName .. " (@" .. target.Name .. ")")
            end
            if espFlags.Distance then
                table.insert(parts, tostring(math.floor(cameraDistance + 0.5)) .. " stud")
            end
            entry.tag.Text = table.concat(parts, "  |  ")
            entry.tag.TextColor3 = tint
            entry.tag.Position = UDim2.fromOffset((x1 + x2) / 2, y1 - 15)
            entry.tag.Visible = true
        end
        if espFlags.Health then
            local fraction = math.clamp(human.Health / math.max(1, human.MaxHealth), 0, 1)
            local h = math.max(8, y2 - y1)
            entry.healthBg.Position = UDim2.fromOffset(x1 - 9, y1)
            entry.healthBg.Size = UDim2.fromOffset(5, h)
            entry.healthFill.Position = UDim2.fromScale(0, 1 - fraction)
            entry.healthFill.Size = UDim2.fromScale(1, fraction)
            entry.healthFill.BackgroundColor3 = Color3.fromRGB(
                math.floor(245 * (1 - fraction)), math.floor(225 * fraction), 65
            )
            entry.healthBg.Visible = true
        end
        if espFlags.HeadDot then
            local head = char:FindFirstChild("Head")
            if head then
                local headPosition, onScreen = cam:WorldToViewportPoint(head.Position)
                if onScreen and headPosition.Z > 0 then
                    entry.headDot.Position = UDim2.fromOffset(headPosition.X, headPosition.Y)
                    entry.headDot.BackgroundColor3 = tint
                    entry.headDot.Visible = true
                end
            end
        end
        if espFlags.Skeleton then
            local bonePairs = (char:FindFirstChild("UpperTorso") and bonesR15) or bonesR6
            for index, bone in ipairs(bonePairs) do
                local partA = char:FindFirstChild(bone[1])
                local partB = char:FindFirstChild(bone[2])
                if partA and partB then
                    local startPt = cam:WorldToViewportPoint(partA.Position)
                    local endPt = cam:WorldToViewportPoint(partB.Position)
                    if startPt.Z > 0 and endPt.Z > 0 then
                        drawLine(entry.skeleton[index],
                            Vector2.new(startPt.X, startPt.Y),
                            Vector2.new(endPt.X, endPt.Y), 1.5, tint)
                    end
                end
            end
        end
        return true
    end

    local function shouldDisplay(target)
        return target ~= player and target.Parent == Players
            and (espFilter == "Semua" or target == chosenPlayer)
    end

    local espCurrentCount = 0
    local function updateEsp()
        if not espEnabled or espDead then return end
        local cam = Workspace.CurrentCamera
        if not cam then return end
        local count = 0
        for _, target in ipairs(Players:GetPlayers()) do
            if shouldDisplay(target) then
                if updateOne(target, cam) then count += 1 end
            else
                hideEntry(espEntries[target])
            end
        end
        espCurrentCount = count
    end

    -- Panel pengaturan. Konsisten dengan card/button/warna panel asli.
    local mainRow = listRow(page, 65, 1)
    local mainTitle = rowText(mainRow, "ESP Player", 128)
    mainTitle.Position = UDim2.fromOffset(12, 5)
    mainTitle.Size = UDim2.new(1, -135, 0, 27)
    local status = label(mainRow, "Nonaktif", 12)
    status.Position = UDim2.fromOffset(12, 31)
    status.Size = UDim2.new(1, -138, 0, 24)
    status.TextColor3 = COLORS.Muted
    local mainButton = button(mainRow, "OFF", UDim2.fromOffset(109, 40))
    alignRight(mainButton, 8, 0, true)

    local filterRow = listRow(page, 58, 2)
    rowText(filterRow, "Target ESP", 142)
    local filterButton = button(filterRow, "Semua", UDim2.fromOffset(132, 42))
    alignRight(filterButton, 8, 0, true)

    local selectRow = listRow(page, 108, 3)
    local selectTitle = label(selectRow, "Pilih pemain tertentu", 14, true)
    selectTitle.Position = UDim2.fromOffset(11, 7)
    selectTitle.Size = UDim2.new(1, -20, 0, 25)
    local searchTarget = textBox(selectRow, "Cari @username / display name", UDim2.new(1, -105, 0, 37))
    searchTarget.Position = UDim2.fromOffset(9, 35)
    local chooseButton = button(selectRow, "Pilih", UDim2.fromOffset(86, 37), COLORS.AccentDark)
    chooseButton.AnchorPoint = Vector2.new(1, 0)
    chooseButton.Position = UDim2.new(1, -8, 0, 35)
    local selectedLabel = label(selectRow, "Belum memilih pemain.", 12)
    selectedLabel.TextColor3 = COLORS.Muted
    selectedLabel.Position = UDim2.fromOffset(11, 76)
    selectedLabel.Size = UDim2.new(1, -22, 0, 25)

    local listHeader = listRow(page, 185, 4)
    local playerCaption = label(listHeader, "Daftar pemain (klik untuk memilih)", 13, true)
    playerCaption.Position = UDim2.fromOffset(10, 5)
    playerCaption.Size = UDim2.new(1, -20, 0, 21)
    local playerPicker = scroller(listHeader, UDim2.new(1, -15, 1, -34), 29)
    playerPicker.Position = UDim2.fromOffset(7, 29)
    local pickerRows = {}

    local variantsHeader = listRow(page, 45, 5)
    rowText(variantsHeader, "Varian ESP (boleh digabung)", 11)
    local variantNames = {
        {"Chams", "Chams (Highlight isi 3D)", "Tembus objek / dinding"},
        {"Outline", "Outline 3D", "Garis tepi karakter"},
        {"Box", "Full Box 2D", "Kotak penuh di layar"},
        {"CornerBox", "Corner Box 2D", "Kotak hanya bagian sudut"},
        {"Tracer", "Tracer / Snapline", "Garis dari bawah layar"},
        {"Name", "Name Tag", "Display name dan username"},
        {"Distance", "Distance", "Jarak target dalam stud"},
        {"Health", "Health Bar", "Batang HP di samping pemain"},
        {"Skeleton", "Skeleton", "Garis antarbagian tubuh"},
        {"HeadDot", "Head Dot", "Titik di kepala"},
    }
    local flagButtons = {}
    local function updateFlagButton(key)
        local btn = flagButtons[key]
        btn.Text = espFlags[key] and "ON" or "OFF"
        btn.BackgroundColor3 = espFlags[key] and COLORS.AccentDark or COLORS.Surface2
    end
    for index, info in ipairs(variantNames) do
        local row = listRow(page, 53, index + 5)
        local title = label(row, info[2], 14, true)
        title.Position = UDim2.fromOffset(11, 5)
        title.Size = UDim2.new(1, -100, 0, 23)
        local detail = label(row, info[3], 11)
        detail.Position = UDim2.fromOffset(11, 29)
        detail.Size = UDim2.new(1, -100, 0, 17)
        detail.TextColor3 = COLORS.Muted
        local btn = button(row, "OFF", UDim2.fromOffset(78, 36))
        alignRight(btn, 8, 0, true)
        flagButtons[info[1]] = btn
        local key = info[1]
        updateFlagButton(key)
        btn.Activated:Connect(function()
            espFlags[key] = not espFlags[key]
            updateFlagButton(key)
            updateEsp()
        end)
    end

    local colorRow = listRow(page, 58, 16)
    rowText(colorRow, "Warna ESP", 140)
    local colorButton = button(colorRow, "Biru  ▶", UDim2.fromOffset(132, 42))
    alignRight(colorButton, 8, 0, true)
    colorButton.Activated:Connect(function()
        paletteIndex = (paletteIndex % #espPalette) + 1
        colorButton.Text = espPalette[paletteIndex].name .. "  ▶"
        updateEsp()
    end)

    local rangeRow = listRow(page, 62, 17)
    rowText(rangeRow, "Jarak maks. (stud)", 154)
    local rangeBox = textBox(rangeRow, "2500", UDim2.fromOffset(130, 39))
    rangeBox.AnchorPoint = Vector2.new(1, 0.5)
    rangeBox.Position = UDim2.new(1, -8, 0.5, 0)
    rangeBox.Text = tostring(espDistance)
    rangeBox.TextXAlignment = Enum.TextXAlignment.Center
    rangeBox.FocusLost:Connect(function()
        espDistance = math.clamp(tonumber(rangeBox.Text) or espDistance, 25, 10000)
        rangeBox.Text = tostring(espDistance)
        updateEsp()
    end)

    local function updateHeader()
        mainButton.Text = espEnabled and "ON" or "OFF"
        mainButton.BackgroundColor3 = espEnabled and COLORS.AccentDark or COLORS.Surface2
        filterButton.Text = espFilter == "Semua" and "Semua" or "Tertentu"
        filterButton.BackgroundColor3 = espFilter == "Semua" and COLORS.Surface2 or COLORS.AccentDark
        if espFilter == "Tertentu" then
            if chosenPlayer and chosenPlayer.Parent == Players then
                selectedLabel.Text = "Target: @" .. chosenPlayer.Name
            else
                selectedLabel.Text = "Pilih pemain melalui daftar atau pencarian."
            end
        else
            selectedLabel.Text = chosenPlayer and ("Tersimpan: @" .. chosenPlayer.Name) or "Target: semua pemain lain."
        end
        status.Text = espEnabled
            and ((espFilter == "Semua" and "Semua pemain" or "Pemain tertentu") .. " | " .. tostring(espCurrentCount) .. " terlihat")
            or "Nonaktif"
        espGui.Enabled = espEnabled
    end

    local function setEnabled(value)
        espEnabled = value
        modern.flags.ESP = value
        if not value then
            for _, entry in pairs(espEntries) do hideEntry(entry) end
            espCurrentCount = 0
        else
            updateEsp()
        end
        updateHeader()
    end
    mainButton.Activated:Connect(function() setEnabled(not espEnabled) end)
    filterButton.Activated:Connect(function()
        espFilter = espFilter == "Semua" and "Tertentu" or "Semua"
        updateEsp()
        updateHeader()
    end)

    local function selectPlayer(target)
        if not target or target == player or target.Parent ~= Players then return end
        chosenPlayer = target
        espFilter = "Tertentu"
        searchTarget.Text = target.Name
        updateEsp()
        updateHeader()
    end

    local function rebuildPicker()
        for _, row in ipairs(pickerRows) do row:Destroy() end
        table.clear(pickerRows)
        local q = searchTarget.Text:lower():gsub("^%s+", ""):gsub("%s+$", ""):gsub("^@", "")
        local available = {}
        for _, target in ipairs(Players:GetPlayers()) do
            if target ~= player and (
                q == "" or target.Name:lower():find(q, 1, true)
                or target.DisplayName:lower():find(q, 1, true)
            ) then
                table.insert(available, target)
            end
        end
        table.sort(available, function(a, b) return a.Name:lower() < b.Name:lower() end)
        for index, target in ipairs(available) do
            local btn = button(playerPicker,
                target.DisplayName .. "  (@" .. target.Name .. ")",
                UDim2.new(1, -8, 0, 36), COLORS.Surface2)
            btn.Name = "Target_" .. target.UserId
            btn.LayoutOrder = index
            btn.TextSize = 12
            btn.TextXAlignment = Enum.TextXAlignment.Left
            btn.TextTruncate = Enum.TextTruncate.AtEnd
            ui("UIPadding", btn, {PaddingLeft = UDim.new(0, 9), PaddingRight = UDim.new(0, 5)})
            table.insert(pickerRows, btn)
            btn.Activated:Connect(function() selectPlayer(target) end)
        end
        if #available == 0 then
            local empty = label(playerPicker, "Tidak ada pemain yang cocok.", 12)
            empty.TextColor3 = COLORS.Muted
            empty.Size = UDim2.new(1, -10, 0, 35)
            empty.LayoutOrder = 1
            table.insert(pickerRows, empty)
        end
    end

    local function chooseByText()
        local query = searchTarget.Text:lower():gsub("^%s+", ""):gsub("%s+$", ""):gsub("^@", "")
        if query == "" then
            selectedLabel.Text = "Ketik nama atau pilih dari daftar."
            return
        end
        local matched, partial
        for _, target in ipairs(Players:GetPlayers()) do
            if target ~= player then
                if target.Name:lower() == query or target.DisplayName:lower() == query then
                    matched = target
                    break
                elseif not partial and (target.Name:lower():find(query, 1, true)
                    or target.DisplayName:lower():find(query, 1, true)) then
                    partial = target
                end
            end
        end
        if matched or partial then
            selectPlayer(matched or partial)
        else
            selectedLabel.Text = "Pemain tidak ditemukan."
        end
    end
    chooseButton.Activated:Connect(chooseByText)
    searchTarget.FocusLost:Connect(function(enterPressed)
        if enterPressed then chooseByText() end
    end)
    trackConnection(searchTarget:GetPropertyChangedSignal("Text"):Connect(rebuildPicker))
    trackConnection(Players.PlayerAdded:Connect(function()
        rebuildPicker()
        updateEsp()
        updateHeader()
    end))
    trackConnection(Players.PlayerRemoving:Connect(function(target)
        destroyEntry(target)
        if chosenPlayer == target then chosenPlayer = nil end
        task.defer(function()
            if espDead then return end
            rebuildPicker()
            updateEsp()
            updateHeader()
        end)
    end))
    trackConnection(RunService.RenderStepped:Connect(function(dt)
        if espDead or not espEnabled then return end
        espTick += dt
        if espTick < 0.05 then return end -- 20Hz; lebih ringan dari redraw 60fps
        espTick = 0
        updateEsp()
        updateHeader()
    end))

    cleanupESP = function()
        if espDead then return end
        espDead = true
        setEnabled(false)
        for _, connection in ipairs(espConnections) do connection:Disconnect() end
        table.clear(espConnections)
        for target in pairs(espEntries) do destroyEntry(target) end
        if espGui and espGui.Parent then espGui:Destroy() end
    end
    rebuildPicker()
    updateHeader()
end)()

-- Tools page and navigation HUD
;(function()
local toolsPage = scroller(pages.Alat, UDim2.fromScale(1, 1))
local hudRow = listRow(toolsPage, 54, 1)
rowText(hudRow, "HUD permainan", 117)
toggleHud = button(hudRow, "Mati", UDim2.fromOffset(98, 44))
alignRight(toggleHud, 7, 0, true)

-- V21.7: Char / saved avatars. Whole native model, physics isolated.
;(function()
    local saved = modern.favoriteStore.Char
    local selected, active, visual
    local serial, closed, busy = 0, false, false
    local section = listRow(toolsPage, 340, 2)
    section.Name = "CharSection"
    local heading = label(section, "Char  /  Saved Avatars", 16, true)
    heading.Position = UDim2.fromOffset(10, 7)
    heading.Size = UDim2.new(1, -20, 0, 24)
    local input = textBox(section, "Username Roblox atau User ID", UDim2.new(1, -105, 0, 36))
    input.Position = UDim2.fromOffset(8, 36)
    local search = button(section, "Cari", UDim2.fromOffset(85, 36), COLORS.AccentDark)
    alignRight(search, 8, 36, false)
    local preview = ui("ImageLabel", section, {Size = UDim2.fromOffset(64, 64), Position = UDim2.fromOffset(8, 79),
        BackgroundColor3 = COLORS.Surface2, BorderSizePixel = 0, Image = "", ScaleType = Enum.ScaleType.Fit})
    round(preview, 9)
    local nameLabel = label(section, "Cari username untuk melihat avatar", 14, true)
    nameLabel.Position = UDim2.fromOffset(80, 79)
    nameLabel.Size = UDim2.new(1, -90, 0, 22)
    local use = button(section, "Pakai Char", UDim2.new(1, -284, 0, 35), COLORS.AccentDark)
    use.Position = UDim2.fromOffset(80, 106)
    local save = button(section, "☆ Simpan", UDim2.fromOffset(110, 35))
    alignRight(save, 92, 106, false)
    local reset = button(section, "Reset", UDim2.fromOffset(76, 35))
    alignRight(reset, 8, 106, false)
    local status = label(section, "Avatar utuh · tampilan lokal, tanpa mengubah fisika.", 12)
    status.Position = UDim2.fromOffset(8, 148)
    status.Size = UDim2.new(1, -16, 0, 32)
    status.TextWrapped = true
    status.TextTruncate = Enum.TextTruncate.None
    status.TextColor3 = COLORS.Muted
    local savedSearch = textBox(section, "Cari di karakter tersimpan...", UDim2.new(1, -16, 0, 32))
    savedSearch.Position = UDim2.fromOffset(8, 184)
    local list = scroller(section, UDim2.new(1, -16, 0, 110), 222)
    list.Position = UDim2.fromOffset(8, 222)
    local function message(text, failed)
        if closed then return end
        status.Text = text
        status.TextColor3 = failed and COLORS.Yellow or COLORS.Muted
    end
    local function thumbnail(id)
        return "rbxthumb://type=Avatar&id=" .. tostring(id) .. "&w=150&h=150"
    end
    local function selectRecord(record)
        selected = record
        preview.Image = record and thumbnail(record.Id) or ""
        nameLabel.Text = record and ("@" .. record.Name) or "Cari username untuk melihat avatar"
        save.Text = record and saved[record.Id] and "★ Tersimpan" or "☆ Simpan"
    end
    -- V21.7: intact native avatar model; fully anchored visual-only rig.
    -- No force, physical joint, or transform writes to the real character.
    local renderKey = "FajarCharVisual_" .. tostring(player.UserId)
    local function clearVisual()
        local v = visual
        visual = nil
        if not v then return end
        RunService:UnbindFromRenderStep(renderKey)
        if v.model then v.model:Destroy() end
        for obj, old in pairs(v.hidden) do
            if obj.Parent then pcall(function() obj.LocalTransparencyModifier = old end) end
        end
    end
    local function jointInfo(j)
        if j:IsA("AnimationConstraint") then
            local a0, a1 = j.Attachment0, j.Attachment1
            if a0 and a1 and a0.Parent:IsA("BasePart") and a1.Parent:IsA("BasePart") then
                return a0.Parent, a1.Parent, a0.CFrame, a1.CFrame, true
            end
        elseif j:IsA("JointInstance") then
            if j.Part0 and j.Part1 then return j.Part0, j.Part1, j.C0, j.C1, j:IsA("Motor6D") end
        elseif j:IsA("WeldConstraint") then
            if j.Part0 and j.Part1 then
                return j.Part0, j.Part1, j.Part0.CFrame:ToObjectSpace(j.Part1.CFrame), CFrame.identity, false
            end
        end
        return nil
    end
    local function makeGraph(model, root)
        local neighbors, links, reached, byPart = {}, {}, {[root] = true}, {}
        local function add(a,b,edge,reverse)
            neighbors[a] = neighbors[a] or {}
            table.insert(neighbors[a], {from=a,to=b,edge=edge,reverse=reverse})
        end
        local all = model:GetDescendants()
        for pass=1,2 do
            for _, j in ipairs(all) do
                local p0,p1,c0,c1,animated = jointInfo(j)
                if p0 and p1 and p0:IsDescendantOf(model) and p1:IsDescendantOf(model)
                    and ((pass==1 and animated) or (pass==2 and not animated)) then
                    local edge = {p0=p0,p1=p1,c0=c0,c1=c1,animated=animated,joint=j}
                    add(p0,p1,edge,false); add(p1,p0,edge,true)
                    if animated and p0.Parent==model and p1.Parent==model then byPart[p1.Name]=edge end
                end
            end
        end
        local queue, i = {root}, 1
        while i<=#queue do
            local part=queue[i]; i+=1
            for _, link in ipairs(neighbors[part] or {}) do
                if not reached[link.to] then
                    reached[link.to]=true; table.insert(links,link); table.insert(queue,link.to)
                end
            end
        end
        return links,reached,byPart
    end
    local function solve(root, links, rootFrame, pose)
        local frames = {[root]=rootFrame}
        for _, link in ipairs(links) do
            local edge=link.edge
            local transform=pose and pose(edge) or CFrame.identity
            local offset=edge.c0 * transform * edge.c1:Inverse()
            if link.reverse then offset=offset:Inverse() end
            frames[link.to]=frames[link.from]*offset
        end
        return frames
    end
    local function groundHeight(model, hum, root, frames)
        local names = hum.RigType == Enum.HumanoidRigType.R6 and {"Left Leg","Right Leg"} or {"LeftFoot","RightFoot"}
        local low
        for _, name in ipairs(names) do
            local part=model:FindFirstChild(name)
            local cf=part and frames[part]
            if cf and part:IsA("BasePart") then
                local half=part.Size*0.5
                local extent=math.abs(cf.RightVector.Y)*half.X+math.abs(cf.UpVector.Y)*half.Y+math.abs(cf.LookVector.Y)*half.Z
                local y=cf.Position.Y-extent
                low=low and math.min(low,y) or y
            end
        end
        if low then return math.max(0,-low) end
        return math.max(0,root.Size.Y*0.5+hum.HipHeight)
    end
    local function apply(record, char)
        if closed or busy or not record then return end
        local hum=char and char:FindFirstChildOfClass("Humanoid")
        local root=char and char:FindFirstChild("HumanoidRootPart")
        if not hum or not root or hum.Health<=0 then message("Karakter belum siap.",true); return end
        if isFlying or carryTarget or followTarget then
            message("Hentikan Fly / Carry / Follow dulu sebelum memasang Char.",true); return
        end
        busy=true; serial+=1
        local token=serial
        message("Memuat model avatar utuh @"..record.Name.."...")
        local ok, model=pcall(function() return Players:CreateHumanoidModelFromUserIdAsync(record.Id) end)
        if closed or token~=serial or player.Character~=char then
            if ok and model then model:Destroy() end
            if token==serial then busy=false end
            return
        end
        if not ok or not model then
            busy=false; message("Gagal memuat model: "..tostring(model):sub(1,130),true); return
        end
        local targetHum=model:FindFirstChildOfClass("Humanoid")
        local targetRoot=model:FindFirstChild("HumanoidRootPart")
        if not targetHum or not targetRoot then
            model:Destroy(); busy=false; message("Model avatar tidak lengkap.",true); return
        end
        local v={model=model,hidden={},parts={},fallback={},elapsed=0,sameRig=targetHum.RigType==hum.RigType}
        local prepared,err=pcall(function()
            model.Name="FajarLocalAvatar"
            local sourceLinks, _, sourceJoints=makeGraph(char,root)
            local targetLinks, reached=makeGraph(model,targetRoot)
            v.links=targetLinks; v.sourceJoints=sourceJoints
            local sourceRest=solve(root,sourceLinks,CFrame.identity)
            local targetRest=solve(targetRoot,targetLinks,CFrame.identity)
            v.height=math.clamp(groundHeight(model,targetHum,targetRoot,targetRest)-groundHeight(char,hum,root,sourceRest),-3,3)
            local bodyAttachments={}
            for _, obj in ipairs(model:GetDescendants()) do
                if obj:IsA("Attachment") and obj.Parent:IsA("BasePart") and obj.Parent.Parent==model and reached[obj.Parent] then
                    bodyAttachments[obj.Name]=obj
                end
            end
            targetHum.RequiresNeck=false; targetHum.BreakJointsOnDeath=false
            targetHum.AutoRotate=false; targetHum.EvaluateStateMachine=false
            targetHum.DisplayDistanceType=Enum.HumanoidDisplayDistanceType.None
            for _,obj in ipairs(model:GetDescendants()) do
                if obj:IsA("BasePart") then
                    local entry={part=obj,transparency=obj.LocalTransparencyModifier}
                    table.insert(v.parts,entry)
                    if not reached[obj] then
                        if obj.Parent==model and obj.Transparency<1 then error("Rig avatar tidak tersambung: "..obj.Name) end
                        local base, offset=targetRoot,targetRoot.CFrame:ToObjectSpace(obj.CFrame)
                        for _, attachment in ipairs(obj:GetChildren()) do
                            if attachment:IsA("Attachment") and bodyAttachments[attachment.Name] then
                                local matched=bodyAttachments[attachment.Name]
                                base=matched.Parent; offset=matched.CFrame*attachment.CFrame:Inverse(); break
                            end
                        end
                        v.fallback[obj]={base=base,offset=offset}
                    end
                    obj.Anchored=true; obj.CanCollide=false; obj.CanTouch=false; obj.CanQuery=false; obj.Massless=true
                elseif obj:IsA("BaseScript") or obj:IsA("BodyMover") or obj:IsA("Animator") then
                    obj:Destroy()
                elseif obj:IsA("JointInstance") or obj:IsA("WeldConstraint") or obj:IsA("Constraint") then
                    obj.Enabled=false
                end
            end
            targetRoot.Transparency=1
        end)
        if not prepared then
            model:Destroy(); busy=false; message("Char gagal disiapkan: "..tostring(err):sub(1,125),true); return
        end
        -- Use only rotation from the real rig. Never inherit positional offsets,
        -- root motion, physical impulses or ragdoll displacement from the joints.
        local function pose(edge)
            if not edge.animated or not v.sameRig then return CFrame.identity end
            local source=v.sourceJoints[edge.p1.Name]
            if not source or not source.joint.Parent then return CFrame.identity end
            local success, transform=pcall(function() return source.joint.Transform end)
            if not success or typeof(transform)~="CFrame" then return CFrame.identity end
            return transform.Rotation
        end
        local function positionVisual()
            local rootFrame=root.CFrame+Vector3.new(0,v.height,0)
            local frames=solve(targetRoot,v.links,rootFrame,pose)
            for part,info in pairs(v.fallback) do frames[part]=(frames[info.base] or rootFrame)*info.offset end
            for _,entry in ipairs(v.parts) do
                local part=entry.part
                if part.Parent then
                    part.Anchored=true; part.CanCollide=false; part.CanTouch=false; part.CanQuery=false
                    part.CFrame=frames[part]
                end
            end
        end
        local ready, setupErr=pcall(function()
            positionVisual()
            local cam=Workspace.CurrentCamera
            if not cam then error("Kamera belum siap") end
            model.Parent=cam
        end)
        if not ready then
            model:Destroy(); busy=false; message("Char gagal dipasang: "..tostring(setupErr):sub(1,125),true); return
        end
        clearVisual(); visual=v; active=record
        local function update(dt)
            if visual~=v then return end
            if closed or player.Character~=char or not root.Parent or not model.Parent or hum.Health<=0 then clearVisual(); return end
            local cam=Workspace.CurrentCamera
            if not cam then return end
            if model.Parent~=cam then model.Parent=cam end
            positionVisual()
            local head=char:FindFirstChild("Head")
            local firstPerson=head and (cam.CFrame.Position-head.Position).Magnitude<1.1
            for _,entry in ipairs(v.parts) do
                if entry.part.Parent then entry.part.LocalTransparencyModifier=(firstPerson or entry.part==targetRoot) and 1 or entry.transparency end
            end
            for _,obj in ipairs(char:GetDescendants()) do
                if obj:IsA("BasePart") and (obj.Parent==char or obj:FindFirstAncestorOfClass("Accessory")) and not obj:FindFirstAncestorOfClass("Tool") then
                    if v.hidden[obj]==nil then v.hidden[obj]=obj.LocalTransparencyModifier end
                    obj.LocalTransparencyModifier=1
                end
            end
            v.elapsed+=dt
            if v.elapsed>=0.5 then
                v.elapsed=0
                local delta=(targetRoot.Position-root.Position).Magnitude
                message(string.format("@%s | Y asli %.1f | VY %.1f | Selisih %.1f | Fly %s",record.Name,root.Position.Y,root.AssemblyLinearVelocity.Y,delta,isFlying and "ON" or "OFF"),delta>4)
            end
        end
        local success, detail=pcall(update,0)
        if not success then
            clearVisual(); active=nil; busy=false; message("Char dibatalkan: "..tostring(detail):sub(1,120),true); return
        end
        RunService:BindToRenderStep(renderKey,Enum.RenderPriority.Camera.Value+1,function(dt)
            local okUpdate, reason=pcall(update,dt)
            if not okUpdate then clearVisual(); active=nil; message("Char dihentikan: "..tostring(reason):sub(1,120),true) end
        end)
        busy=false
        message("Char aktif: @"..record.Name..(v.sameRig and " · pose lokal." or " · rig berbeda, pose diam."))
    end
    local function resetChar()
        serial += 1
        busy = false
        active = nil
        clearVisual()
        message("Avatar asli dipulihkan.")
    end
    local function redraw()
        if closed then return end
        for _, child in ipairs(list:GetChildren()) do if child:IsA("Frame") then child:Destroy() end end
        local records = {}
        local q = savedSearch.Text:lower()
        for _, record in pairs(saved) do
            if record.Name:lower():find(q, 1, true) or tostring(record.Id):find(q, 1, true) then table.insert(records, record) end
        end
        table.sort(records, function(a,b) return a.Name:lower() < b.Name:lower() end)
        for i, record in ipairs(records) do
            local row = listRow(list, 44, i)
            local thumb = ui("ImageLabel", row, {Image = thumbnail(record.Id), BackgroundTransparency = 1, Size = UDim2.fromOffset(38,38), Position = UDim2.fromOffset(3,3)})
            round(thumb, 6)
            local title = label(row, "@" .. record.Name, 14, true)
            title.Position = UDim2.fromOffset(47, 0)
            title.Size = UDim2.new(1, -188, 1, 0)
            local load = button(row, "Pakai", UDim2.fromOffset(80,34), COLORS.AccentDark)
            alignRight(load, 46, 0, true)
            local del = button(row, "×", UDim2.fromOffset(35,34))
            alignRight(del, 5, 0, true)
            load.Activated:Connect(function() selectRecord(record); task.spawn(apply, record, player.Character) end)
            del.Activated:Connect(function()
                saved[record.Id] = nil
                local persisted = modern.favoriteStore.save()
                selectRecord(selected)
                redraw()
                message(persisted and "Char dihapus dari daftar." or "Dihapus di sesi ini. Ekspor profil untuk cadangan.", not persisted)
            end)
        end
        if #records == 0 then
            local row = listRow(list, 42, 1)
            local empty = rowText(row, "Belum ada karakter tersimpan yang cocok.", 12)
            empty.TextColor3 = COLORS.Muted
            empty.TextSize = 13
        end
        selectRecord(selected)
    end
    local lookupSerial = 0
    local function lookup()
        local username = input.Text:match("^%s*(.-)%s*$"):gsub("^@", "")
        if username == "" or #username > 20 or not username:match("^[%w_]+$") then
            message("Masukkan username Roblox yang valid.", true); return
        end
        lookupSerial += 1
        local token = lookupSerial
        selectRecord(nil)
        message("Mencari @" .. username .. "...")
        local ok, id, canonical = pcall(function()
            local userId = tonumber(username) or Players:GetUserIdFromNameAsync(username)
            return userId, Players:GetNameFromUserIdAsync(userId)
        end)
        if closed or token ~= lookupSerial then return end
        if not ok then message("Username tidak ditemukan atau koneksi bermasalah.", true); return end
        selectRecord({Id = id, Name = canonical})
        message("Avatar ditemukan. Klik Pakai Char atau Simpan.")
    end
    search.Activated:Connect(lookup)
    input.FocusLost:Connect(function(enter) if enter then lookup() end end)
    use.Activated:Connect(function()
        if selected then task.spawn(apply, selected, player.Character) else message("Cari atau pilih avatar dulu.", true) end
    end)
    save.Activated:Connect(function()
        if not selected then message("Cari username dulu.", true); return end
        saved[selected.Id] = {Id = selected.Id, Name = selected.Name}
        local persisted = modern.favoriteStore.save()
        redraw()
        message(persisted and "Char tersimpan di perangkat." or "Tersimpan di RAM saja. Settings > Ekspor untuk cadangan.", not persisted)
    end)
    reset.Activated:Connect(resetChar)
    savedSearch:GetPropertyChangedSignal("Text"):Connect(redraw)
    modern.renderChars = redraw
    local removing = player.CharacterRemoving:Connect(function(char)
        serial += 1
        busy = false
        clearVisual()
    end)
    local respawn = player.CharacterAdded:Connect(function(char)
        local record = active
        if not record then return end
        local token = serial
        task.spawn(function()
            char:WaitForChild("HumanoidRootPart", 10)
            char:WaitForChild("Humanoid", 10)
            task.wait(0.5)
            if not closed and token == serial and active == record and player.Character == char then apply(record, char) end
        end)
    end)
    screen.Destroying:Connect(function()
        closed = true
        serial += 1
        lookupSerial += 1
        removing:Disconnect()
        respawn:Disconnect()
        clearVisual()
    end)
    redraw()
end)()


local cameraPage = scroller(pages.Kamera, UDim2.fromScale(1, 1))
-- MANUAL FREECAM: satu tombol berbeda dari Mulai (Mulai = cinematic shot otomatis).
local manualRow = listRow(cameraPage, 62, 1)
local manualButton = button(manualRow, "▶ FREECAM MANUAL  •  WASD", UDim2.new(1, -10, 0, 50), COLORS.AccentDark)
manualButton.Position = UDim2.fromOffset(5, 6)
manualButton.TextSize = 15
cameraOptions.manualButton = manualButton
manualButton.Activated:Connect(function()
    if cameraOptions.startManualFreecam then cameraOptions.startManualFreecam() end
end)

local shotModeRow = listRow(cameraPage, 54, 2)
local shotPrevious = button(shotModeRow, "◀", UDim2.new(0.14, -4, 0, 44))
shotPrevious.Position = UDim2.fromOffset(5, 5)
shotModeText = button(shotModeRow, cameraShotModes[cameraShotModeIndex], UDim2.new(0.72, -6, 0, 44))
shotModeText.Position = UDim2.new(0.14, 2, 0, 5)
shotModeText.TextSize = 15
local shotNext = button(shotModeRow, "▶", UDim2.new(0.14, -7, 0, 44))
shotNext.Position = UDim2.new(0.86, 2, 0, 5)
shotPrevious.Activated:Connect(function() if cycleCameraShotMode then cycleCameraShotMode(-1) end end)
shotNext.Activated:Connect(function() if cycleCameraShotMode then cycleCameraShotMode(1) end end)
shotModeText.Activated:Connect(function() if cycleCameraShotMode then cycleCameraShotMode(1) end end)

cameraModeDescription = label(cameraPage, "", 13)
cameraModeDescription.LayoutOrder = 3
cameraModeDescription.Size = UDim2.new(1, -10, 0, 36)
cameraModeDescription.TextWrapped = true
cameraModeDescription.TextTruncate = Enum.TextTruncate.None
cameraModeDescription.TextColor3 = COLORS.Muted

-- Arah hanya muncul pada 3 mode yang memerlukannya.
cameraDirectionRow = listRow(cameraPage, 53, 4)
rowText(cameraDirectionRow, "Arah gerakan", 145)
cameraDirectionButton = button(cameraDirectionRow, "Maju", UDim2.fromOffset(133, 43))
alignRight(cameraDirectionButton, 8, 0, true)
cameraDirectionButton.Activated:Connect(function()
    local mode = cameraShotModes[cameraShotModeIndex]
    if mode == "Dolly" then
        cameraMotionDirection.Dolly = cameraMotionDirection.Dolly == "Maju" and "Mundur" or "Maju"
    elseif mode == "Crane" then
        cameraMotionDirection.Crane = cameraMotionDirection.Crane == "Naik" and "Turun" or "Naik"
    elseif mode == "Tracking" then
        cameraMotionDirection.Tracking = cameraMotionDirection.Tracking == "Kiri" and "Kanan" or "Kiri"
    end
    if refreshCameraShotUI then refreshCameraShotUI() end
    if cameraShotState and startCameraShot then startCameraShot() end
end)

local shotActions = listRow(cameraPage, 54, 5)
shotStartButton = button(shotActions, "▶ Mulai", UDim2.new(0.5, -6, 0, 44), COLORS.AccentDark)
shotStartButton.Position = UDim2.fromOffset(5, 5)
openPhoto = shotStartButton
shotStopButton = button(shotActions, "■ Berhenti", UDim2.new(0.5, -8, 0, 44))
shotStopButton.Position = UDim2.new(0.5, 3, 0, 5)
shotStartButton.Activated:Connect(function() if startCameraShot then startCameraShot() end end)
shotStopButton.Activated:Connect(function() if stopCameraShot then stopCameraShot(false) end end)

local controlRow = listRow(cameraPage, 53, 6)
rowText(controlRow, "Kontrol saat merekam", 164)
cameraControlButton = button(controlRow, "Karakter", UDim2.fromOffset(133, 43))
alignRight(cameraControlButton, 8, 0, true)
cameraControlButton.Activated:Connect(function()
    if setCameraControlMode then
        setCameraControlMode(cameraOptions.control == "Karakter" and "Freecam" or "Karakter")
    end
end)

local focusRow = listRow(cameraPage, 53, 7)
rowText(focusRow, "Fokus kamera", 165)
cameraFocusButton = button(focusRow, "Pemain", UDim2.fromOffset(133, 43))
alignRight(cameraFocusButton, 8, 0, true)
cameraFocusButton.Activated:Connect(function()
    if setCameraFocusMode then
        setCameraFocusMode(cameraOptions.focus == "Pemain" and "Scene" or "Pemain")
    end
end)

cameraTargetRow = listRow(cameraPage, 53, 8)
rowText(cameraTargetRow, "Pemain yang direkam", 166)
cameraTargetButton = button(cameraTargetRow, "Diri sendiri", UDim2.fromOffset(134, 43))
alignRight(cameraTargetButton, 8, 0, true)
cameraTargetButton.Activated:Connect(function()
    if photoOrbitTarget == player and inspectedPlayer and inspectedPlayer.Parent == Players then
        photoOrbitTarget = inspectedPlayer
        cameraTargetButton.Text = "@" .. inspectedPlayer.Name:sub(1, 12)
    else
        photoOrbitTarget = player
        cameraTargetButton.Text = "Diri sendiri"
    end
    cameraOptions.holdPose = nil
end)

local advancedRow = listRow(cameraPage, 53, 9)
rowText(advancedRow, "Pengaturan tambahan", 166)
local advancedToggle = button(advancedRow, "Tampilkan", UDim2.fromOffset(133, 43))
alignRight(advancedToggle, 8, 0, true)
local advancedRows = {}
local function advanced(r)
    r.Visible = false
    table.insert(advancedRows, r)
    return r
end
advancedToggle.Activated:Connect(function()
    local show = not advancedRows[1].Visible
    for _, r in ipairs(advancedRows) do r.Visible = show end
    advancedToggle.Text = show and "Sembunyikan" or "Tampilkan"
end)
local info = label(cameraPage,
    "FREECAM MANUAL = WASD/Q/E gerakkan kamera + klik kanan untuk lihat. Mode kamera + Mulai = gerakan otomatis.", 13)
info.LayoutOrder = 10
info.Size = UDim2.new(1, -12, 0, 56)
info.TextWrapped = true
info.TextTruncate = Enum.TextTruncate.None
info.TextColor3 = COLORS.Muted
cameraFeedback = label(cameraPage, "Pilih mode dan tekan Mulai. Kamera akan aktif otomatis.", 13)
cameraFeedback.LayoutOrder = 11
cameraFeedback.Size = UDim2.new(1, -12, 0, 42)
cameraFeedback.TextWrapped = true
cameraFeedback.TextTruncate = Enum.TextTruncate.None
cameraFeedback.TextColor3 = COLORS.Muted

-- OPSIONAL: semua fitur lama tetap ada, tetapi tersembunyi agar mudah dipakai.
local cameraPathTitle = advanced(listRow(cameraPage, 48, 12))
cameraPathInfo = rowText(cameraPathTitle, "Cinematic Path · 0 titik", 20)
local addPhotoPointRow = advanced(listRow(cameraPage, 53, 13))
addPhotoPoint = button(addPhotoPointRow, "Tambah titik", UDim2.new(0.50, -5, 0, 43), COLORS.AccentDark)
addPhotoPoint.Position = UDim2.fromOffset(5, 5)
clearPhotoPoints = button(addPhotoPointRow, "Hapus titik", UDim2.new(0.50, -8, 0, 43))
clearPhotoPoints.Position = UDim2.new(0.50, 3, 0, 5)
local playPhotoRow = advanced(listRow(cameraPage, 53, 14))
playPhotoPath = button(playPhotoRow, "Putar path", UDim2.new(0.50, -5, 0, 43))
playPhotoPath.Position = UDim2.fromOffset(5, 5)
stopPhotoPath = button(playPhotoRow, "Hentikan path", UDim2.new(0.50, -8, 0, 43))
stopPhotoPath.Position = UDim2.new(0.50, 3, 0, 5)
local cameraTimeRow = advanced(listRow(cameraPage, 54, 15))
rowText(cameraTimeRow, "Durasi/titik (detik)", 145)
local photoTimeInput = textBox(cameraTimeRow, "4", UDim2.fromOffset(93, 44))
photoTimeInput.Text = tostring(photoPathSeconds)
alignRight(photoTimeInput, 8, 0, true)
photoTimeInput.FocusLost:Connect(function()
    photoPathSeconds = math.clamp(tonumber(photoTimeInput.Text) or photoPathSeconds, 0.5, 30)
    photoTimeInput.Text = tostring(photoPathSeconds)
end)
local presetRow = advanced(listRow(cameraPage, 53, 16))
savePhotoPreset = button(presetRow, "Simpan pose", UDim2.new(0.34, -5, 0, 43))
savePhotoPreset.Position = UDim2.fromOffset(5, 5)
loadPhotoPreset = button(presetRow, "Muat pose", UDim2.new(0.33, -5, 0, 43))
loadPhotoPreset.Position = UDim2.new(0.34, 3, 0, 5)
erasePhotoPreset = button(presetRow, "Hapus pose", UDim2.new(0.33, -9, 0, 43))
erasePhotoPreset.Position = UDim2.new(0.67, 0, 0, 5)
local shotSpeedRow = advanced(listRow(cameraPage, 54, 17))
rowText(shotSpeedRow, "Kecepatan gerak (stud/s)", 173)
local shotSpeedInput = textBox(shotSpeedRow, "9", UDim2.fromOffset(108, 43))
shotSpeedInput.Text = tostring(cameraShotSpeed)
alignRight(shotSpeedInput, 8, 0, true)
shotSpeedInput.FocusLost:Connect(function()
    cameraShotSpeed = math.clamp(tonumber(shotSpeedInput.Text) or cameraShotSpeed, 1, 30)
    shotSpeedInput.Text = tostring(cameraShotSpeed)
end)
local shotDurationRow = advanced(listRow(cameraPage, 54, 18))
rowText(shotDurationRow, "Durasi sekali jalan (detik)", 194)
local shotDurationInput = textBox(shotDurationRow, "5", UDim2.fromOffset(108, 43))
shotDurationInput.Text = tostring(cameraShotDuration)
alignRight(shotDurationInput, 8, 0, true)
shotDurationInput.FocusLost:Connect(function()
    cameraShotDuration = math.clamp(tonumber(shotDurationInput.Text) or cameraShotDuration, 1.5, 20)
    shotDurationInput.Text = tostring(cameraShotDuration)
end)
local followDistanceRow = advanced(listRow(cameraPage, 54, 19))
rowText(followDistanceRow, "Jarak Follow", 148)
local followDistanceInput = textBox(followDistanceRow, "18", UDim2.fromOffset(108, 43))
followDistanceInput.Text = tostring(cameraFollowDistance)
alignRight(followDistanceInput, 8, 0, true)
followDistanceInput.FocusLost:Connect(function()
    cameraFollowDistance = math.clamp(tonumber(followDistanceInput.Text) or cameraFollowDistance, 6, 80)
    followDistanceInput.Text = tostring(cameraFollowDistance)
end)
local birdAltitudeRow = advanced(listRow(cameraPage, 54, 20))
rowText(birdAltitudeRow, "Tinggi Bird Eye", 145)
local birdAltitudeInput = textBox(birdAltitudeRow, "38", UDim2.fromOffset(108, 43))
birdAltitudeInput.Text = tostring(cameraDroneAltitude)
alignRight(birdAltitudeInput, 8, 0, true)
birdAltitudeInput.FocusLost:Connect(function()
    cameraDroneAltitude = math.clamp(tonumber(birdAltitudeInput.Text) or cameraDroneAltitude, 12, 100)
    birdAltitudeInput.Text = tostring(cameraDroneAltitude)
end)
local angleHeading = advanced(listRow(cameraPage, 40, 21))
rowText(angleHeading, "ANGLE KAMERA", 18).TextColor3 = COLORS.Accent
local angleRow = advanced(listRow(cameraPage, 54, 22))
shotAngleText = button(angleRow, cameraAnglePresets[cameraAngleIndex], UDim2.new(0.64, -7, 0, 44))
shotAngleText.Position = UDim2.fromOffset(5, 5)
shotAngleText.TextSize = 13
local angleApply = button(angleRow, "Terapkan", UDim2.new(0.36, -8, 0, 44), COLORS.AccentDark)
angleApply.Position = UDim2.new(0.64, 3, 0, 5)
shotAngleText.Activated:Connect(function()
    cameraAngleIndex = cameraAngleIndex % #cameraAnglePresets + 1
    shotAngleText.Text = cameraAnglePresets[cameraAngleIndex]
end)
angleApply.Activated:Connect(function() if applyCameraAngle then applyCameraAngle() end end)

local waypointHeading = frame(toolsPage, UDim2.new(1, -6, 0, 35))
waypointHeading.LayoutOrder = 3
rowText(waypointHeading, "Waypoint", 24)

local waypointForm = listRow(toolsPage, 52, 4)
local waypointName = textBox(waypointForm, "Nama waypoint", UDim2.new(1, -106, 0, 44))
waypointName.Position = UDim2.fromOffset(4, 4)
local addWaypoint = button(waypointForm, "Tandai", UDim2.fromOffset(90, 44), COLORS.AccentDark)
alignRight(addWaypoint, 4, 0, true)

local editWaypointRow = listRow(toolsPage, 54, 6)
local categoryButton = button(editWaypointRow, "Kategori: Umum", UDim2.new(0.5, -5, 0, 44))
categoryButton.Position = UDim2.fromOffset(5, 5)
categoryButton.TextSize = 13
local waypointRename = button(editWaypointRow, "Rename Dipilih", UDim2.new(0.5, -8, 0, 44))
waypointRename.Position = UDim2.new(0.5, 3, 0, 5)
waypointRename.TextSize = 13
local categories = { "Umum", "Tempat", "Misi", "Rahasia" }
local categoryIndex = 1
categoryButton.Activated:Connect(function()
    categoryIndex = (categoryIndex % #categories) + 1
    waypointCategory = categories[categoryIndex]
    categoryButton.Text = "Kategori: " .. waypointCategory
end)

local waypointMessage = label(toolsPage, "Tandai posisi lu sekarang.", 14)
waypointMessage.Size = UDim2.new(1, -8, 0, 26)
waypointMessage.LayoutOrder = 5
waypointMessage.TextColor3 = COLORS.Muted

local waypointCategory = "Umum"
local nextWaypointId = 1
local function rootPart()
    local character = player.Character
    return character and character:FindFirstChild("HumanoidRootPart")
end

local function updateWaypoints()
    for _, record in ipairs(waypoints) do
        local selected = record == activeWaypoint
        record.follow.Text = selected and "Stop" or "Arah"
        record.follow.BackgroundColor3 = selected and COLORS.AccentDark or COLORS.Surface2
    end
    refreshVisibility()
end

local function markWaypoint()
    local root = rootPart()
    if not root then
        waypointMessage.Text = "Tunggu sampai karakter muncul."
        return
    end

    local name = waypointName.Text:match("^%s*(.-)%s*$")
    if name == "" then
        name = "Waypoint " .. nextWaypointId
    end

    local row = listRow(toolsPage, 54, 7 + nextWaypointId)
    local waypointTitle = rowText(row, name, 204)
    local follow = button(row, "Arah", UDim2.fromOffset(64, 44))
    alignRight(follow, 107, 0, true)
    local teleportWaypoint = button(row, "TP", UDim2.fromOffset(44, 44))
    alignRight(teleportWaypoint, 56, 0, true)
    local delete = button(row, "×", UDim2.fromOffset(44, 44))
    delete.Name = "HapusWaypoint"
    delete.TextSize = 21
    alignRight(delete, 7, 0, true)

    local record = { name = name, category = waypointCategory or "Umum", position = root.Position, follow = follow, title = waypointTitle }
    waypointTitle.Text = name .. " · " .. record.category
    table.insert(waypoints, record)
    nextWaypointId += 1
    activeWaypoint = record
    waypointName.Text = ""
    waypointMessage.Text = "Waypoint ditandai."
    updateWaypoints()

    teleportWaypoint.Activated:Connect(function()
        local char = player.Character
        if char and char:FindFirstChild("HumanoidRootPart") then
            if stopCarry then stopCarry() end
            if stopFollow then stopFollow() end
            rememberTeleport()
            char:PivotTo(CFrame.new(record.position + Vector3.new(0, 3, 0)))
            waypointMessage.Text = "Teleport ke: " .. record.name
        end
    end)
    follow.Activated:Connect(function()
        if activeWaypoint == record then
            activeWaypoint = nil
        else
            activeWaypoint = record
        end
        updateWaypoints()
    end)
    delete.Activated:Connect(function()
        if activeWaypoint == record then
            activeWaypoint = nil
        end
        table.remove(waypoints, table.find(waypoints, record))
        row:Destroy()
        waypointMessage.Text = "Waypoint dihapus."
        updateWaypoints()
    end)
end
waypointRename.Activated:Connect(function()
    if not activeWaypoint then waypointMessage.Text = "Pilih waypoint dengan tombol Arah dulu."; return end
    local newName = waypointName.Text:match("^%s*(.-)%s*$")
    if newName == "" then waypointMessage.Text = "Isi nama baru di input."; return end
    activeWaypoint.name = newName:sub(1, 45)
    activeWaypoint.title.Text = activeWaypoint.name .. " · " .. activeWaypoint.category
    waypointName.Text = ""
    waypointMessage.Text = "Nama waypoint diubah."
end)
addWaypoint.Activated:Connect(markWaypoint)
waypointName.FocusLost:Connect(function(enterPressed)
    if enterPressed then
        markWaypoint()
    end
end)

telemetry = frame(viewport, UDim2.fromOffset(242, 83), nil, COLORS.Background)
telemetry.Name = "HUD"
telemetry.AnchorPoint = Vector2.new(1, 1)
telemetry.Position = UDim2.new(1, -10, 1, UserInputService.TouchEnabled and -104 or -12)
telemetry.Visible = false
round(telemetry, 6)
border(telemetry)
local performanceText = label(telemetry, "", 14, true)
performanceText.Position = UDim2.fromOffset(9, 5)
performanceText.Size = UDim2.new(1, -18, 0, 23)
local coordinatesText = label(telemetry, "", 13)
coordinatesText.Position = UDim2.fromOffset(9, 28)
coordinatesText.Size = UDim2.new(1, -18, 0, 23)
coordinatesText.TextColor3 = COLORS.Muted
local networkText = label(telemetry, "", 12)
networkText.Position = UDim2.fromOffset(9, 53)
networkText.Size = UDim2.new(1, -18, 0, 23)
networkText.TextColor3 = COLORS.Muted

waypointHud = frame(viewport, UDim2.fromOffset(204, 42), UDim2.new(0.5, 0, 0, 9), COLORS.Background)
waypointHud.Name = "ArahWaypoint"
waypointHud.AnchorPoint = Vector2.new(0.5, 0)
waypointHud.Visible = false
round(waypointHud, 6)
border(waypointHud)
local arrow = label(waypointHud, "▲", 17, true)
arrow.Size = UDim2.fromOffset(30, 30)
arrow.Position = UDim2.fromOffset(6, 6)
arrow.TextXAlignment = Enum.TextXAlignment.Center
arrow.TextColor3 = COLORS.Accent
local directionText = label(waypointHud, "", 14, true)
directionText.Position = UDim2.fromOffset(44, 0)
directionText.Size = UDim2.new(1, -54, 1, 0)

toggleHud.Activated:Connect(function()
    hudEnabled = not hudEnabled
    toggleHud.Text = hudEnabled and "Aktif" or "Mati"
    toggleHud.BackgroundColor3 = hudEnabled and COLORS.AccentDark or COLORS.Surface2
    refreshVisibility()
end)

local updateConnection
refreshOverlayUpdates = function()
    if not telemetry.Visible and not waypointHud.Visible then
        if updateConnection then
            updateConnection:Disconnect()
            updateConnection = nil
        end
        return
    elseif updateConnection then
        return
    end

    local elapsed = 0
    local samples = 0
    updateConnection = RunService.RenderStepped:Connect(function(deltaTime)
        elapsed += deltaTime
        samples += 1
        local root = rootPart()
        if waypointHud.Visible and activeWaypoint then
            if root and camera then
                local offset = activeWaypoint.position - root.Position
                local relative = camera.CFrame:VectorToObjectSpace(Vector3.new(offset.X, 0, offset.Z))
                local distance = math.round(offset.Magnitude)
                arrow.Text = distance <= 2 and "•" or "▲"
                arrow.Rotation = math.deg(math.atan2(relative.X, -relative.Z))
                directionText.Text = string.format("%d stud  ·  %s", distance, activeWaypoint.name)
            else
                directionText.Text = "Menunggu karakter…"
            end
        end
        if elapsed >= 0.24 then
            local fps = math.round(samples / elapsed)
            elapsed = 0
            samples = 0
            if telemetry.Visible then
                local speed = root and math.round(root.AssemblyLinearVelocity.Magnitude) or 0
                performanceText.Text = string.format("%d FPS  ·  %d stud/s", fps, speed)
                if root then
                    local p = root.Position
                    coordinatesText.Text = string.format("XYZ   %d   %d   %d", math.round(p.X), math.round(p.Y), math.round(p.Z))
                else
                    coordinatesText.Text = "XYZ   —"
                end
                local ok, pingSeconds = pcall(function() return player:GetNetworkPing() end)
                local ping = ok and tostring(math.round(pingSeconds * 1000)) .. "ms" or "?"
                local altitude = root and tostring(math.round(root.Position.Y)) or "?"
                local distance = activeWaypoint and root
                    and tostring(math.round((root.Position - activeWaypoint.position).Magnitude)) or "—"
                networkText.Text = "Ping " .. ping .. "  ·  Alt " .. altitude .. "  ·  WP " .. distance
            end
        end
    end)
end


end)() -- tools, waypoint, HUD, camera settings UI

-- Photo mode (freecam)
;(function()
local photoDock = frame(viewport, UDim2.new(1, -24, 0, 114), UDim2.new(0.5, 0, 1, -12), COLORS.Background)
photoDock.Name = "ModeFoto"
photoDock.AnchorPoint = Vector2.new(0.5, 1)
photoDock.Visible = false
photoDock.Active = true
photoDock.ZIndex = 4
round(photoDock, 8)
border(photoDock)
ui("UISizeConstraint", photoDock, { MaxSize = Vector2.new(520, 114) })

local photoMessage = label(photoDock, "", 14, true)
photoMessage.Position = UDim2.fromOffset(10, 5)
photoMessage.Size = UDim2.new(1, -20, 0, 25)

local photoControls = frame(photoDock, UDim2.new(1, -20, 0, 44), UDim2.fromOffset(10, 32))
local switchCameraControl = button(photoControls, "WASD: Karakter", UDim2.new(0.38, -4, 1, 0), COLORS.AccentDark)
local switchCameraFocus = button(photoControls, "Fokus: Pemain", UDim2.new(0.37, -4, 1, 0))
switchCameraFocus.Position = UDim2.fromScale(0.38, 0)
local leavePhoto = button(photoControls, "Selesai", UDim2.new(0.25, 0, 1, 0))
leavePhoto.Position = UDim2.fromScale(0.75, 0)
switchCameraControl.TextSize = 12
switchCameraFocus.TextSize = 12
switchCameraControl.Activated:Connect(function()
    if setCameraControlMode then
        setCameraControlMode(cameraOptions.control == "Karakter" and "Freecam" or "Karakter")
    end
end)
switchCameraFocus.Activated:Connect(function()
    if setCameraFocusMode then
        setCameraFocusMode(cameraOptions.focus == "Pemain" and "Scene" or "Pemain")
    end
end)

-- Mode ditampilkan dalam SATU toolbar saja (tidak ada tombol Orbit terpisah).
local photoShotDock = frame(viewport, UDim2.new(1, -24, 0, 52),
    UDim2.new(0.5, 0, 0, 8), COLORS.Background)
photoShotDock.Name = "CinematicControls"
photoShotDock.AnchorPoint = Vector2.new(0.5, 0)
photoShotDock.Visible = false
photoShotDock.ZIndex = 6
round(photoShotDock, 8)
border(photoShotDock)
ui("UISizeConstraint", photoShotDock, { MaxSize = Vector2.new(620, 52) })
local quickShotPrevious = button(photoShotDock, "◀", UDim2.new(0.08, -3, 0, 42))
quickShotPrevious.Position = UDim2.fromOffset(4, 5)
local quickShotMode = button(photoShotDock, cameraShotModes[cameraShotModeIndex], UDim2.new(0.21, -3, 0, 42))
quickShotMode.Position = UDim2.new(0.08, 1, 0, 5)
quickShotMode.TextSize = 12
local quickShotNext = button(photoShotDock, "▶", UDim2.new(0.08, -3, 0, 42))
quickShotNext.Position = UDim2.new(0.29, 1, 0, 5)
local quickShotStart = button(photoShotDock, "Mulai", UDim2.new(0.17, -3, 0, 42), COLORS.AccentDark)
quickShotStart.Position = UDim2.new(0.37, 1, 0, 5)
local quickShotStop = button(photoShotDock, "Stop", UDim2.new(0.13, -3, 0, 42))
quickShotStop.Position = UDim2.new(0.54, 1, 0, 5)
local quickManual = button(photoShotDock, "Freecam", UDim2.new(0.16, -3, 0, 42), COLORS.AccentDark)
quickManual.Position = UDim2.new(0.67, 1, 0, 5)
quickManual.TextSize = 12
local quickShotClean = button(photoShotDock, "Bersih", UDim2.new(0.17, -5, 0, 42))
quickShotClean.Position = UDim2.new(0.83, 1, 0, 5)
quickShotPrevious.Activated:Connect(function() if cycleCameraShotMode then cycleCameraShotMode(-1) end end)
quickShotMode.Activated:Connect(function() if cycleCameraShotMode then cycleCameraShotMode(1) end end)
quickShotNext.Activated:Connect(function() if cycleCameraShotMode then cycleCameraShotMode(1) end end)
quickShotStart.Activated:Connect(function() if startCameraShot then startCameraShot() end end)
quickShotStop.Activated:Connect(function() if stopCameraShot then stopCameraShot(false) end end)
quickManual.Activated:Connect(function()
    if cameraOptions.startManualFreecam then cameraOptions.startManualFreecam() end
end)

refreshCameraShotUI = function()
    local currentName = cameraShotModes[cameraShotModeIndex]
    shotModeText.Text = currentName
    quickShotMode.Text = currentName
    cameraModeDescription.Text = cameraModeDescriptions[currentName] or ""
    cameraDirectionRow.Visible = cameraMotionDirection[currentName] ~= nil
    if cameraDirectionRow.Visible then cameraDirectionButton.Text = cameraMotionDirection[currentName] end
    local active = cameraShotState ~= nil
    shotStartButton.BackgroundColor3 = active and COLORS.Green or COLORS.AccentDark
    quickShotStart.BackgroundColor3 = active and COLORS.Green or COLORS.AccentDark
    quickManual.BackgroundColor3 = cameraOptions.manual and COLORS.Green or COLORS.AccentDark
    quickManual.Text = cameraOptions.manual and "MANUAL" or "Freecam"
    if cameraOptions.manualButton then
        cameraOptions.manualButton.Text = cameraOptions.manual and "✓ FREECAM AKTIF  •  WASD" or "▶ FREECAM MANUAL  •  WASD"
        cameraOptions.manualButton.BackgroundColor3 = cameraOptions.manual and COLORS.Green or COLORS.AccentDark
    end
end
cycleCameraShotMode = function(step)
    cameraShotModeIndex = ((cameraShotModeIndex - 1 + step) % #cameraShotModes) + 1
    local wasRunning = cameraShotState ~= nil
    refreshCameraShotUI()
    -- Saat sedang merekam, pindah mode langsung menerapkan mode baru.
    if wasRunning and startCameraShot then startCameraShot() end
end
refreshCameraShotUI()

local photoTip = label(photoDock, "", 13)
photoTip.Position = UDim2.fromOffset(10, 77)
photoTip.Size = UDim2.new(1, -20, 0, 32)
photoTip.TextColor3 = COLORS.Muted
photoTip.TextWrapped = true
photoTip.TextTruncate = Enum.TextTruncate.None

local photoTouch = frame(viewport, UDim2.fromScale(1, 1))
photoTouch.Name = "KontrolSentuhFreecam"
photoTouch.Visible = false
photoTouch.ZIndex = 3

local lookSurface = frame(photoTouch, UDim2.fromScale(1, 1))
lookSurface.Active = true

local moveStick = frame(photoTouch, UDim2.fromOffset(96, 96), UDim2.new(0, 16, 1, -138), COLORS.Background)
moveStick.Name = "StikKamera"
moveStick.AnchorPoint = Vector2.new(0, 1)
moveStick.BackgroundTransparency = 0.25
moveStick.Active = true
moveStick.ZIndex = 2
round(moveStick, 48)
border(moveStick)

local stickKnob = frame(moveStick, UDim2.fromOffset(36, 36), UDim2.fromScale(0.5, 0.5), COLORS.Surface2)
stickKnob.AnchorPoint = Vector2.new(0.5, 0.5)
round(stickKnob, 18)

local riseButton = button(photoTouch, "Naik", UDim2.fromOffset(64, 44), COLORS.Background)
riseButton.AnchorPoint = Vector2.new(1, 1)
riseButton.Position = UDim2.new(1, -16, 1, -187)
riseButton.ZIndex = 2
border(riseButton)

local lowerButton = button(photoTouch, "Turun", UDim2.fromOffset(64, 44), COLORS.Background)
lowerButton.AnchorPoint = Vector2.new(1, 1)
lowerButton.Position = UDim2.new(1, -16, 1, -138)
lowerButton.ZIndex = 2
border(lowerButton)

local function refreshPhotoControls()
    local preferred = UserInputService.PreferredInput
    local useTouch = UserInputService.TouchEnabled and preferred == Enum.PreferredInput.Touch
    photoTouch.Visible = photoDock.Visible and useTouch and cameraOptions.control == "Freecam"
    if useTouch then
        photoTip.Text = "Stik untuk gerak · Geser layar untuk melihat"
    elseif preferred == Enum.PreferredInput.Gamepad then
        photoTip.Text = "Stik: gerak/avatar · Stik kanan: lihat · B: keluar"
    elseif cameraOptions.control == "Karakter" then
        photoTip.Text = "WASD gerakkan avatar · Scroll zoom · J mulai · K stop · H GUI"
    else
        photoTip.Text = "WASD/Q/E gerakkan kamera · Scroll zoom · V ganti ke avatar"
    end
end
UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(refreshPhotoControls)

local PHOTO_INPUT = "FajarPhotoInput"
local PHOTO_RENDER = "FajarPhotoCamera"
local UP = Vector3.new(0, 1, 0)
local moveKeys = {
    [Enum.KeyCode.W] = Vector3.new(0, 0, -1),
    [Enum.KeyCode.S] = Vector3.new(0, 0, 1),
    [Enum.KeyCode.A] = Vector3.new(-1, 0, 0),
    [Enum.KeyCode.D] = Vector3.new(1, 0, 0),
    [Enum.KeyCode.Q] = -UP,
    [Enum.KeyCode.E] = UP,
    [Enum.KeyCode.Up] = Vector3.new(0, 0, -1),
    [Enum.KeyCode.Down] = Vector3.new(0, 0, 1),
    [Enum.KeyCode.Left] = Vector3.new(-1, 0, 0),
    [Enum.KeyCode.Right] = Vector3.new(1, 0, 0),
    [Enum.KeyCode.ButtonL2] = -UP,
    [Enum.KeyCode.ButtonR2] = UP,
}

local freecam
local savedCamera
local held = {}
local moveStickInput
local stickOrigin
local lookInput
local touchMove = Vector2.zero
local touchVertical = {}
local gamepadMove = Vector2.zero
local gamepadLook = Vector2.zero
local mouseLooking = false

local function setMouseLook(enabled)
    mouseLooking = enabled
    UserInputService.MouseBehavior = enabled and Enum.MouseBehavior.LockCurrentPosition or Enum.MouseBehavior.Default
    UserInputService.MouseIconEnabled = not enabled
end

local function clearPhotoInput()
    table.clear(held)
    table.clear(touchVertical)
    moveStickInput = nil
    stickOrigin = nil
    lookInput = nil
    touchMove = Vector2.zero
    gamepadMove = Vector2.zero
    gamepadLook = Vector2.zero
    if freecam then
        freecam.velocity = Vector3.zero
    end
    stickKnob.Position = UDim2.fromScale(0.5, 0.5)
    if mouseLooking then
        setMouseLook(false)
    end
end

-- Fokus SCENE menyimpan satu posisi dunia, bukan koordinat yang selalu mengikuti avatar.
captureSceneFocus = function()
    local view = Workspace.CurrentCamera
    if not view then return end
    local rayStart = view.CFrame.Position
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = {player.Character}
    local hit = Workspace:Raycast(rayStart, view.CFrame.LookVector * 450, params)
    cameraOptions.scenePoint = hit and hit.Position or (rayStart + view.CFrame.LookVector * 26)
end

setCameraFocusMode = function(mode)
    cameraOptions.focus = mode == "Scene" and "Scene" or "Pemain"
    cameraOptions.holdPose = nil
    if cameraOptions.focus == "Scene" then captureSceneFocus() end
    local focusLabel = cameraOptions.focus == "Scene" and "Lokasi" or "Pemain"
    if cameraFocusButton then cameraFocusButton.Text = focusLabel end
    if cameraTargetRow then cameraTargetRow.Visible = cameraOptions.focus == "Pemain" end
    switchCameraFocus.Text = "Fokus: " .. focusLabel
    if photoActive then
        photoMessage.Text = cameraOptions.focus == "Scene" and "Fokus dikunci ke lokasi ini." or "Fokus mengikuti pemain."
    end
end

setCameraControlMode = function(mode)
    local manual = mode == "Freecam"
    if manual and not photoActive and enterPhoto then enterPhoto() end
    if manual and photoActive and (cameraShotState or photoPlaying or cameraAngleTween) then
        stopCameraShot(true) -- mode MANUAL tidak boleh tertimpa Dolly/Orbit/Path.
    end
    cameraOptions.control = manual and "Freecam" or "Karakter"
    cameraOptions.manual = manual and photoActive
    cameraOptions.holdPose = nil
    local controlLabel = cameraOptions.control == "Freecam" and "Kamera" or "Karakter"
    if cameraControlButton then cameraControlButton.Text = controlLabel end
    switchCameraControl.Text = "WASD: " .. controlLabel
    if photoActive and bindCameraInput then bindCameraInput() end
    if photoActive then
        photoMessage.Text = cameraOptions.control == "Karakter" and "WASD sekarang menggerakkan KARAKTER." or "WASD sekarang menggerakkan KAMERA."
    end
    refreshPhotoControls()
    if refreshCameraShotUI then refreshCameraShotUI() end
end

local function restorePhotoCamera()
    if not savedCamera then
        return
    end

    local previous = savedCamera
    local view = previous.camera
    local subject = previous.subject
    if (previous.spectating and not isSpectating) or previous.character ~= player.Character
        or not (subject and subject.Parent)
    then
        local character = player.Character
        subject = character and character:FindFirstChildOfClass("Humanoid")
    end

    view.FieldOfView = previous.fov
    view.CFrame = previous.cframe
    view.Focus = previous.focus
    if subject then
        view.CameraSubject = subject
    end
    view.CameraType = previous.cameraType
    savedCamera = nil
end

local function trackPhotoCamera()
    local current = Workspace.CurrentCamera
    if current then
        camera = current
    end
    if not freecam or (savedCamera and savedCamera.camera == current) then
        return
    end

    restorePhotoCamera()
    if current then
        savedCamera = {
            camera = current,
            cameraType = current.CameraType,
            subject = current.CameraSubject,
            cframe = current.CFrame,
            focus = current.Focus,
            fov = current.FieldOfView,
            spectating = isSpectating,
            character = player.Character,
        }
    end
end
Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(trackPhotoCamera)

local function updatePhotoFov(fov)
    freecam.fov = math.clamp(fov, 20, 100)
    if savedCamera then
        savedCamera.camera.FieldOfView = freecam.fov
    end
    photoMessage.Text = string.format("Scroll zoom: %d°  ·  WASD: %s", math.round(freecam.fov),
        cameraOptions.control == "Freecam" and "Kamera" or "Karakter")
end

local function rotatePhoto(x, y)
    freecam.yaw = (freecam.yaw - x + math.pi) % (2 * math.pi) - math.pi
    local limit = math.rad(89)
    freecam.pitch = math.clamp(freecam.pitch - y, -limit, limit)
end

-- Titik bidik pemain: bagian tengah BADAN, bukan kepala.
-- Gunakan part torso yang sebenarnya agar tetap pas pada R6, R15 dan avatar berskala.
-- Dipakai bersama oleh Orbit, Dolly, Crane, Follow, preset angle dan mode Karakter.
-- Disimpan di cameraOptions agar tidak menambah local register pada modul kamera besar.
cameraOptions.bodyFocus = function(root)
    if not root then return nil end
    local character = root.Parent
    if character then
        local torso = character:FindFirstChild("Torso")
        if torso and torso:IsA("BasePart") then
            return torso.Position -- R6: pusat badan
        end
        local upper = character:FindFirstChild("UpperTorso")
        local lower = character:FindFirstChild("LowerTorso")
        if upper and upper:IsA("BasePart") then
            if lower and lower:IsA("BasePart") then
                return upper.Position:Lerp(lower.Position, 0.5) -- R15: tengah torso
            end
            return upper.Position
        end
        if lower and lower:IsA("BasePart") then
            return lower.Position
        end
    end
    return root.Position + Vector3.new(0, 0.35, 0) -- fallback rig kustom
end

-- Semua mode mengendalikan kamera lokal saja; avatar tidak ikut berpindah.
local function photoSubjectRoot()
    local target = photoOrbitTarget
    local character = target and target.Character
    local root = character and character:FindFirstChild("HumanoidRootPart")
    if root then return root end
    if target ~= player then
        local own = player.Character
        return own and own:FindFirstChild("HumanoidRootPart")
    end
    return nil
end

local function usePhotoPose(view, pose, fov)
    view.CFrame = pose
    view.Focus = pose * CFrame.new(0, 0, -32)
    view.FieldOfView = math.clamp(fov or freecam.fov, 20, 100)
    freecam.position = pose.Position
    freecam.pitch, freecam.yaw, freecam.roll = pose:ToOrientation()
    freecam.fov = view.FieldOfView
    -- velocity hanya direset saat pose otomatis, bukan setiap frame navigasi Freecam.
end

local function cancelPhotoOrbit()
    -- Kept as a compatibility helper for Path/preset; Orbit is a normal shot now.
    if cameraShotState and cameraShotState.mode == "Orbit" and stopCameraShot then
        stopCameraShot(true)
    end
end

stopCameraShot = function(silent)
    local stopped = cameraShotState ~= nil or cameraAngleTween ~= nil or photoPlaying
    if stopped and freecam and savedCamera then
        local root = photoSubjectRoot()
        local focus = (cameraOptions.focus == "Pemain" and root) and
            cameraOptions.bodyFocus(root) or cameraOptions.scenePoint
        cameraOptions.holdPose = { pose = savedCamera.camera.CFrame, focus = focus }
    end
    cameraShotState = nil
    cameraAngleTween = nil
    photoPlaying = false  -- tombol Stop utama juga mematikan Cinematic Path looping
    if freecam then freecam.velocity = Vector3.zero end
    if refreshCameraShotUI then refreshCameraShotUI() end
    if stopped and not silent then
        cameraFeedback.Text = "Kamera dihentikan pada angle terakhir."
        photoMessage.Text = cameraFeedback.Text
    end
end

-- Tombol Freecam Manual: menghentikan SEMUA shot otomatis dan path.
-- Tidak perlu klik Mulai/Stop; bisa langsung WASD/Q/E setelah tombol ini ditekan.
cameraOptions.startManualFreecam = function()
    if not photoActive and enterPhoto then enterPhoto() end
    if not photoActive or not freecam or not savedCamera then return end
    stopCameraShot(true)
    photoPlaying = false
    cameraAngleTween = nil
    cameraOptions.holdPose = nil
    setCameraControlMode("Freecam")
    clearPhotoInput()
    -- Kunci pose saat ini sebagai posisi awal navigasi (tidak auto-follow/avatar).
    local currentPose = savedCamera.camera.CFrame
    freecam.position = currentPose.Position
    freecam.pitch, freecam.yaw, freecam.roll = currentPose:ToOrientation()
    freecam.velocity = Vector3.zero
    cameraFeedback.Text = "FREECAM MANUAL aktif: WASD gerak, Q turun, E naik, klik kanan + mouse lihat."
    photoMessage.Text = "FREECAM MANUAL · WASD gerak · Q/E turun/naik · RMB lihat · Scroll zoom"
    if refreshCameraShotUI then refreshCameraShotUI() end
end

-- Gerakan V15: ONE-WAY LOOP tetap, Freecam manual dipisah dari shot otomatis.
local function currentFocus()
    if cameraOptions.focus == "Scene" then
        if not cameraOptions.scenePoint then captureSceneFocus() end
        return cameraOptions.scenePoint, nil
    end
    local root = photoSubjectRoot()
    return cameraOptions.bodyFocus(root), root
end

startCameraShot = function()
    if not photoActive and enterPhoto then enterPhoto() end
    if not photoActive or not freecam or not savedCamera then return end
    -- Shot otomatis menggerakkan kamera. WASD tetap untuk karakter.
    if cameraOptions.control ~= "Karakter" then setCameraControlMode("Karakter") end
    cameraOptions.manual = false
    local chosen = cameraShotModes[cameraShotModeIndex]
    local mode = chosen
    if chosen == "Follow" then mode = "Drone Follow"
    elseif chosen == "Dolly" then mode = cameraMotionDirection.Dolly == "Maju" and "Dolly In" or "Dolly Out"
    elseif chosen == "Crane" then mode = cameraMotionDirection.Crane == "Naik" and "Crane Up" or "Crane Down"
    elseif chosen == "Tracking" then mode = cameraMotionDirection.Tracking == "Kiri" and "Track Left" or "Track Right"
    elseif chosen == "Reveal" then mode = "Drone Reveal"
    elseif chosen == "Drone" then mode = "Drone Cruise"
    end
    local focus, root = currentFocus()
    if not focus and mode ~= "Drone Cruise" then
        cameraFeedback.Text = "Target kamera tidak ditemukan."
        return
    end
    stopCameraShot(true)
    cameraOptions.holdPose = nil
    photoPlaying = false
    local initial = savedCamera.camera.CFrame
    local delta = focus and (initial.Position - focus) or -initial.LookVector * 18
    local dist = math.max(delta.Magnitude, 1)
    local backward = delta.Magnitude > 0.1 and delta.Unit or -initial.LookVector
    -- Batas gerak Crane Down: berhenti 3 stud DI ATAS lantai jika lantai terdeteksi.
    local craneLimit = 12
    local floorHeight = nil
    if mode == "Crane Down" then
        local params = RaycastParams.new()
        params.FilterType = Enum.RaycastFilterType.Exclude
        params.FilterDescendantsInstances = { player.Character }
        local ground = Workspace:Raycast(initial.Position, Vector3.new(0, -120, 0), params)
        if ground then
            floorHeight = ground.Position.Y
            craneLimit = math.min(craneLimit, math.max(0, initial.Position.Y - floorHeight - 3))
        end
    end
    cameraShotState = {
        mode = mode, startPose = initial, startFocus = focus,
        backward = backward, startDistance = dist, elapsed = 0,
        duration = cameraShotDuration, speed = cameraShotSpeed,
        followDistance = cameraFollowDistance, altitude = cameraDroneAltitude,
        maxDown = craneLimit, floorHeight = floorHeight,
        heading = root and root.CFrame.LookVector or initial.LookVector,
        orbitAngle = focus and math.atan2((initial.Position - focus).Z, (initial.Position - focus).X) or 0,
        smoothFocus = focus,
    }
    cameraFeedback.Text = mode .. " aktif · LOOP sampai Stop."
    photoMessage.Text = mode .. " LOOP  ·  Scroll zoom · K Stop."
    refreshCameraShotUI()
end

applyCameraAngle = function()
    if not photoActive and enterPhoto then enterPhoto() end
    if not photoActive or not savedCamera or not freecam then return end
    local focus, root = currentFocus()
    if not focus then
        cameraFeedback.Text = "Belum ada target kamera."; return
    end
    stopCameraShot(true)
    cameraOptions.holdPose = nil
    photoPlaying = false
    local angle = cameraAnglePresets[cameraAngleIndex]
    local offset
    if angle == "Low Hero" then offset = Vector3.new(7, -0.5, -11)
    elseif angle == "Eye Level" then offset = Vector3.new(0, 2, -14)
    elseif angle == "Three Quarter" then offset = Vector3.new(11, 6, -17)
    elseif angle == "Wide Aerial" then offset = Vector3.new(18, 25, -32)
    elseif angle == "Over Shoulder" then offset = Vector3.new(4, 3.3, 8)
    else offset = Vector3.new(0, 35, 0) end
    local basis = root and root.CFrame or CFrame.new(focus) * CFrame.Angles(0, freecam.yaw, 0)
    local position = (basis * CFrame.new(offset)).Position
    local up = angle == "Top Down" and -basis.LookVector or UP
    cameraAngleTween = {
        from = savedCamera.camera.CFrame,
        to = CFrame.lookAt(position, focus, up), elapsed = 0, duration = 1.15,
    }
    cameraFeedback.Text = "Angle " .. angle .. " dipasang."
    photoMessage.Text = cameraFeedback.Text
end

local function renderCameraShot(dt, view)
    local shot = cameraShotState
    if not shot then return false end
    shot.elapsed += dt
    local mode = shot.mode
    local focus, root = currentFocus()
    if not focus and mode ~= "Drone Cruise" then
        stopCameraShot(false)
        return false
    end
    -- Sawtooth 0 -> 1, lalu langsung 0. Tidak ada melambat/diam di ujung,
    -- tidak ada gerakan berbalik. Reset kamera ke startPose setiap siklus.
    -- Follow dan Bird Eye adalah kamera tracking kontinu; Orbit tetap seperti sebelumnya.
    local progress = (shot.elapsed % shot.duration) / shot.duration
    -- Damping target dipakai semua shot agar kamera tidak menyentak ketika avatar berbelok.
    if focus then
        shot.smoothFocus = shot.smoothFocus and shot.smoothFocus:Lerp(focus, 1 - math.exp(-dt * 6)) or focus
    end
    local smoothFocus = shot.smoothFocus
    local focusMotion = (smoothFocus and shot.startFocus) and (smoothFocus - shot.startFocus) or Vector3.zero
    local start = shot.startPose
    local position = start.Position
    -- Durasi selalu dipakai sampai akhir: cap setiap mode dihitung SEBELUM
    -- progress dikalikan, supaya crane/dolly tidak berhenti lebih awal.
    local travel = math.min(shot.speed * shot.duration, 18)
    local distance = travel * progress
    local goal
    if mode == "Orbit" then
        -- Satu mode Orbit yang sama untuk Player/Scene, memakai framing smooth Orbit asli.
        shot.orbitAngle += dt * 0.55
        local center = shot.smoothFocus
        local desired = CFrame.lookAt(center + Vector3.new(
            math.cos(shot.orbitAngle) * 13, 3.5, math.sin(shot.orbitAngle) * 13), center)
        local blend = TweenService:GetValue(math.clamp(shot.elapsed / 0.8, 0, 1),
            Enum.EasingStyle.Sine, Enum.EasingDirection.Out)
        usePhotoPose(view, start:Lerp(desired, blend), freecam.fov)
        return true
    elseif mode == "Drone Cruise" then
        local flat = Vector3.new(start.LookVector.X, 0, start.LookVector.Z)
        local heading = flat.Magnitude > 0.1 and flat.Unit or start.LookVector
        -- Satu arah saja. Ketika siklus selesai, kembali instan ke awal.
        goal = CFrame.new(position + heading * distance) * start.Rotation
    elseif mode == "Drone Follow" then
        if root then
            local heading = root.CFrame.LookVector
            local lookFrom = root.Position - heading * shot.followDistance + Vector3.new(3.5, 6.5, 0)
            goal = CFrame.lookAt(lookFrom, smoothFocus)
        else
            -- Fokus Lokasi: bergerak menuju angle komposisi yang terkunci, bukan lompat.
            local lookFrom = smoothFocus - shot.heading * shot.followDistance + Vector3.new(3.5, 6.5, 0)
            goal = CFrame.lookAt(lookFrom, smoothFocus)
        end
        goal = view.CFrame:Lerp(goal, 1 - math.exp(-dt * 2.1))
    elseif mode == "Bird Eye" then
        local lookFrom = smoothFocus + UP * shot.altitude
        -- Sudut Bird Eye tetap konsisten saat avatar berbelok (tidak berputar mendadak).
        local up = -shot.heading
        -- Jangan memberikan up-vector sejajar arah vertikal.
        if math.abs(up:Dot(UP)) > 0.98 then up = Vector3.new(0, 0, -1) end
        goal = view.CFrame:Lerp(CFrame.lookAt(lookFrom, smoothFocus, up), 1 - math.exp(-dt * 1.8))
    else
        if mode == "Dolly In" then
            local maximum = math.max(0, shot.startDistance - 5)
            position += -shot.backward * (math.min(travel, maximum) * progress)
        elseif mode == "Dolly Out" then
            position += shot.backward * distance
        elseif mode == "Crane Up" then
            position += UP * (math.min(travel, 12) * progress)
        elseif mode == "Crane Down" then
            position -= UP * (math.min(travel, shot.maxDown) * progress)
        elseif mode == "Track Left" then
            position -= start.RightVector * (math.min(travel, 14) * progress)
        elseif mode == "Track Right" then
            position += start.RightVector * (math.min(travel, 14) * progress)
        elseif mode == "Drone Reveal" then
            position += shot.backward * (math.min(travel, 14) * progress) + UP * (math.min(travel * 0.55, 8) * progress)
        end
        position += focusMotion
        if mode == "Crane Down" and shot.floorHeight then
            position = Vector3.new(position.X, math.max(position.Y, shot.floorHeight + 3), position.Z)
        end
        -- Transisi sudut kamera memakai easing yang sama dengan Orbit; tidak snap.
        local aim = CFrame.lookAt(position, smoothFocus)
        local settle = TweenService:GetValue(math.clamp(shot.elapsed / 0.75, 0, 1),
            Enum.EasingStyle.Sine, Enum.EasingDirection.Out)
        goal = (CFrame.new(position) * start.Rotation):Lerp(aim, settle)
    end
    usePhotoPose(view, goal, freecam.fov)
    -- Seluruh mode tetap aktif sampai user Stop / pindah mode / keluar.
    -- Semua shot berlintasan mengulang dari startPose tanpa pernah bergerak balik.
    return true
end

local function renderPhoto(dt)
    if not freecam or not savedCamera then return end
    dt = math.clamp(dt, 0, 0.1)
    local view = savedCamera.camera
    if view.CameraType ~= Enum.CameraType.Scriptable then
        view.CameraType = Enum.CameraType.Scriptable
    end

    if photoPlaying and #photoPath >= 2 then
        photoPlaybackTime += dt
        -- Path: 1 -> 2 -> ... -> N, lalu langsung 1 tanpa rute pulang.
        -- Gerak per segmen linear, tidak melambat di titik-titik waypoint.
        local steps = #photoPath - 1
        local timeline = (photoPlaybackTime / photoPathSeconds) % steps
        local segment = math.min(math.floor(timeline) + 1, steps)
        local alpha = timeline - (segment - 1)
        local pose = photoPath[segment].cframe:Lerp(photoPath[segment + 1].cframe, alpha)
        local fov = photoPath[segment].fov + (photoPath[segment + 1].fov - photoPath[segment].fov) * alpha
        usePhotoPose(view, pose, fov)
        return
    end
    if renderCameraShot(dt, view) then return end
    if cameraAngleTween then
        local transition = cameraAngleTween
        transition.elapsed += dt
        local progress = math.clamp(transition.elapsed / transition.duration, 0, 1)
        local eased = TweenService:GetValue(progress, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
        usePhotoPose(view, transition.from:Lerp(transition.to, eased), freecam.fov)
        if progress >= 1 then
            cameraAngleTween = nil
            cameraOptions.holdPose = { pose = view.CFrame, focus = currentFocus() }
        end
        return
    end
    if cameraOptions.control == "Karakter" then
        -- Tahan framing pada pose akhir. Jika fokus Pemain, mengikuti perpindahan
        -- pemain TANPA mengubah sudut/ketinggian hasil shot.
        if cameraOptions.holdPose then
            local hold = cameraOptions.holdPose
            local focus = currentFocus()
            if cameraOptions.focus == "Pemain" and hold.focus and focus then
                local movedPosition = hold.pose.Position + (focus - hold.focus)
                local desired = CFrame.lookAt(movedPosition, focus)
                usePhotoPose(view, view.CFrame:Lerp(desired, 1 - math.exp(-dt * 4)), freecam.fov)
            else
                usePhotoPose(view, hold.pose, freecam.fov)
            end
            return
        end
        -- Tidak ada binding untuk WASD/Space/Shift: karakter tetap bisa berjalan/melompat.
        -- Jika fokus Scene, kamera statis; avatar tetap bergerak sendiri di layar.
        if cameraOptions.focus == "Scene" then
            usePhotoPose(view, view.CFrame, freecam.fov)
            return
        end
        local character = player.Character
        local root = character and character:FindFirstChild("HumanoidRootPart")
        if root then
            local facing = CFrame.Angles(0, freecam.yaw, 0).LookVector
            local position = root.Position - facing * cameraFollowDistance + Vector3.new(0, 5, 0)
            local goal = CFrame.lookAt(position, cameraOptions.bodyFocus(root))
            usePhotoPose(view, view.CFrame:Lerp(goal, 1 - math.exp(-dt * 3)), freecam.fov)
        end
        return
    end

    -- Hanya FREECAM yang memakan WASD / Q / E untuk navigasi kamera.
    local direction = Vector3.zero
    if not UserInputService:GetFocusedTextBox() then
        if gamepadLook.Magnitude > 0 then
            rotatePhoto(gamepadLook.X * dt * 2.6, -gamepadLook.Y * dt * 2.6)
        end
        -- IsKeyDown tetap menangkap WASD walaupun game lain mengintersep InputBegan.
        -- Terbatas pada Freecam manual: tidak mengganggu input karakter saat shot otomatis.
        for _, key in ipairs({
            Enum.KeyCode.W, Enum.KeyCode.A, Enum.KeyCode.S, Enum.KeyCode.D,
            Enum.KeyCode.Q, Enum.KeyCode.E,
            Enum.KeyCode.Up, Enum.KeyCode.Down, Enum.KeyCode.Left, Enum.KeyCode.Right,
        }) do
            if UserInputService:IsKeyDown(key) then direction += moveKeys[key] end
        end
        for key in pairs(held) do
            if moveKeys[key] and key.Value >= Enum.KeyCode.ButtonA.Value
                and key.Value <= Enum.KeyCode.ButtonR3.Value then
                direction += moveKeys[key]
            end
        end
        if photoTouch.Visible then
            direction += Vector3.new(touchMove.X, 0, touchMove.Y)
            for _, vertical in pairs(touchVertical) do direction += UP * vertical end
        end
        direction += Vector3.new(gamepadMove.X, 0, -gamepadMove.Y)
    end
    local rotation = CFrame.fromOrientation(freecam.pitch, freecam.yaw, freecam.roll)
    local worldDirection = rotation:VectorToWorldSpace(Vector3.new(direction.X, 0, direction.Z)) + UP * direction.Y
    if worldDirection.Magnitude > 1 then worldDirection = worldDirection.Unit end
    local speed = (UserInputService:IsKeyDown(Enum.KeyCode.LeftShift)
        or UserInputService:IsKeyDown(Enum.KeyCode.RightShift)) and 88 or 26
    freecam.velocity = freecam.velocity:Lerp(worldDirection * speed, 1 - math.exp(-dt * 12))
    freecam.position += freecam.velocity * dt
    usePhotoPose(view, CFrame.new(freecam.position) * rotation, freecam.fov)
end

exitPhoto = function()
    if not photoActive then
        return
    end

    cameraOptions.manual = false
    photoActive = false
    photoPlaying = false
    if stopCameraShot then stopCameraShot(true) end
    cancelPhotoOrbit()
    if restorePhotoUi then restorePhotoUi() end
    RunService:UnbindFromRenderStep(PHOTO_RENDER)
    ContextActionService:UnbindAction(PHOTO_INPUT)
    clearPhotoInput()
    UserInputService.MouseBehavior = freecam.mouseBehavior
    UserInputService.MouseIconEnabled = freecam.mouseIconEnabled
    if freecam.touchControlsEnabled ~= nil then
        GuiService.TouchControlsEnabled = freecam.touchControlsEnabled
    end
    freecam = nil
    restorePhotoCamera()
    if refreshCameraShotUI then refreshCameraShotUI() end
    refreshVisibility()
end

local function readGamepadStick(input)
    local stick = Vector2.new(input.Position.X, input.Position.Y)
    local magnitude = stick.Magnitude
    local deadzone = 0.16
    if magnitude <= deadzone then
        return Vector2.zero
    end
    return stick.Unit * math.clamp((magnitude - deadzone) / (1 - deadzone), 0, 1)
end

local function handlePhotoInput(_, state, input)
    if not photoActive then return Enum.ContextActionResult.Pass end
    if state == Enum.UserInputState.Cancel then
        clearPhotoInput()
        return Enum.ContextActionResult.Sink
    end
    if UserInputService:GetFocusedTextBox() then return Enum.ContextActionResult.Pass end
    local key = input.KeyCode
    local started = state == Enum.UserInputState.Begin
    local ended = state == Enum.UserInputState.End
    if input.UserInputType == Enum.UserInputType.MouseButton2 then
        if started or ended then setMouseLook(started) end
    elseif key == Enum.KeyCode.Thumbstick1 and cameraOptions.control == "Freecam" then
        gamepadMove = ended and Vector2.zero or readGamepadStick(input)
    elseif key == Enum.KeyCode.Thumbstick2 then
        gamepadLook = ended and Vector2.zero or readGamepadStick(input)
    elseif key == Enum.KeyCode.ButtonB and started then
        if photoCleanMode and restorePhotoUi then restorePhotoUi() else exitPhoto() end
    elseif cameraOptions.control == "Freecam" and started then
        held[key] = true
    elseif cameraOptions.control == "Freecam" and ended then
        held[key] = nil
    end
    return Enum.ContextActionResult.Sink
end

-- Karakter: input gerak Roblox TIDAK DIREBUT. Freecam: input dialihkan ke kamera.
bindCameraInput = function()
    ContextActionService:UnbindAction(PHOTO_INPUT)
    clearPhotoInput()
    if not photoActive or not freecam then return end
    if cameraOptions.control == "Freecam" then
        ContextActionService:BindActionAtPriority(PHOTO_INPUT, handlePhotoInput, false,
            Enum.ContextActionPriority.High.Value,
            Enum.KeyCode.W, Enum.KeyCode.A, Enum.KeyCode.S, Enum.KeyCode.D,
            Enum.KeyCode.Q, Enum.KeyCode.E, Enum.KeyCode.Up, Enum.KeyCode.Down,
            Enum.KeyCode.Left, Enum.KeyCode.Right, Enum.KeyCode.Space,
            Enum.KeyCode.LeftShift, Enum.KeyCode.RightShift,
            Enum.UserInputType.MouseButton2,
            Enum.KeyCode.Thumbstick1, Enum.KeyCode.Thumbstick2,
            Enum.KeyCode.ButtonL2, Enum.KeyCode.ButtonR2, Enum.KeyCode.ButtonB)
    else
        ContextActionService:BindActionAtPriority(PHOTO_INPUT, handlePhotoInput, false,
            Enum.ContextActionPriority.High.Value,
            Enum.UserInputType.MouseButton2, Enum.KeyCode.Thumbstick2, Enum.KeyCode.ButtonB)
    end
    if freecam.touchControlsEnabled ~= nil then
        GuiService.TouchControlsEnabled = cameraOptions.control == "Karakter" and freecam.touchControlsEnabled or false
    end
    refreshPhotoControls()
end

enterPhoto = function()
    local current = Workspace.CurrentCamera
    if photoActive or not current then
        return
    end

    cancelBinding()
    if isFlying then
        stopFly()
    end

    local pitch, yaw, roll = current.CFrame:ToOrientation()
    freecam = {
        position = current.CFrame.Position,
        velocity = Vector3.zero,
        pitch = pitch,
        yaw = yaw,
        roll = roll,
        fov = current.FieldOfView,
        mouseBehavior = UserInputService.MouseBehavior,
        mouseIconEnabled = UserInputService.MouseIconEnabled,
    }
    if UserInputService.TouchEnabled then
        freecam.touchControlsEnabled = GuiService.TouchControlsEnabled
    end

    photoActive = true
    photoPlaying = false
    if stopCameraShot then stopCameraShot(true) end
    setMouseLook(false)
    trackPhotoCamera()
    photoMessage.Text = "Pilih mode di atas → Mulai · Scroll mouse untuk zoom."
    bindCameraInput()
    renderPhoto(0)
    RunService:BindToRenderStep(PHOTO_RENDER, Enum.RenderPriority.Camera.Value + 1, renderPhoto)
    refreshVisibility()
end
-- tombol Mulai sudah terhubung ke startCameraShot (otomatis mengaktifkan kamera).

leavePhoto.Activated:Connect(exitPhoto)
-- Zoom langsung dengan SCROLL MOUSE. Tidak ada tombol zoom atau foto.
UserInputService.InputChanged:Connect(function(input)
    if photoActive and freecam and input.UserInputType == Enum.UserInputType.MouseWheel
        and not UserInputService:GetFocusedTextBox() then
        updatePhotoFov(freecam.fov - input.Position.Z * 5)
    end
end)

local function capturePhotoPoint()
    if not photoActive or not freecam then
        cameraFeedback.Text = "Aktifkan Freecam dulu."
        return
    end
    table.insert(photoPath, { cframe = camera.CFrame, fov = camera.FieldOfView })
    cameraPathInfo.Text = "Cinematic Path · " .. #photoPath .. " titik"
    cameraFeedback.Text = "Titik " .. #photoPath .. " disimpan."
    photoMessage.Text = cameraFeedback.Text
end
addPhotoPoint.Activated:Connect(capturePhotoPoint)
clearPhotoPoints.Activated:Connect(function()
    table.clear(photoPath)
    photoPlaying = false
    cameraPathInfo.Text = "Cinematic Path · 0 titik"
    cameraFeedback.Text = "Semua titik path dihapus."
end)
local function startPhotoPlayback()
    if not photoActive or #photoPath < 2 then
        cameraFeedback.Text = "Butuh Freecam aktif dan minimal 2 titik."
        if photoActive then photoMessage.Text = cameraFeedback.Text end
        return
    end
    if stopCameraShot then stopCameraShot(true) end
    cancelPhotoOrbit()
    photoPlaying = true
    cameraOptions.holdPose = nil
    photoPlaybackTime = 0
    cameraFeedback.Text = "Cinematic Path LOOP sampai Stop."
    photoMessage.Text = "Cinematic Path berulang · K Stop."
end
playPhotoPath.Activated:Connect(startPhotoPlayback)
local function stopPhotoPlayback()
    photoPlaying = false
    cameraFeedback.Text = "Cinematic path dihentikan."
    photoMessage.Text = cameraFeedback.Text
end
stopPhotoPath.Activated:Connect(stopPhotoPlayback)
local function recordPhotoPreset()
    if not photoActive then cameraFeedback.Text = "Buka Freecam dulu."; return end
    table.insert(photoPresets, { cframe = camera.CFrame, fov = camera.FieldOfView })
    photoPresetCursor = #photoPresets
    cameraFeedback.Text = "Pose kamera disimpan (#" .. photoPresetCursor .. ")."
    photoMessage.Text = cameraFeedback.Text
end
savePhotoPreset.Activated:Connect(recordPhotoPreset)
local function recallPhotoPreset()
    if not photoActive or #photoPresets == 0 then
        cameraFeedback.Text = "Belum ada pose / Freecam belum aktif."; return
    end
    photoPresetCursor = photoPresetCursor % #photoPresets + 1
    local preset = photoPresets[photoPresetCursor]
    if stopCameraShot then stopCameraShot(true) end
    cancelPhotoOrbit()
    photoPlaying = false
    freecam.position = preset.cframe.Position
    freecam.pitch, freecam.yaw, freecam.roll = preset.cframe:ToOrientation()
    freecam.fov = preset.fov
    cameraFeedback.Text = "Pose kamera #" .. photoPresetCursor .. " dimuat."
    photoMessage.Text = cameraFeedback.Text
end
loadPhotoPreset.Activated:Connect(recallPhotoPreset)
erasePhotoPreset.Activated:Connect(function()
    if #photoPresets == 0 then return end
    table.remove(photoPresets, math.clamp(photoPresetCursor, 1, #photoPresets))
    photoPresetCursor = 0
    cameraFeedback.Text = "Pose dihapus (sisa " .. #photoPresets .. ")."
end)

-- Keyboard shortcut tetap aktif walau GUI tersembunyi saat merekam.
UserInputService.InputBegan:Connect(function(input, processed)
    if not photoActive or processed or UserInputService:GetFocusedTextBox() then return end
    if input.UserInputType ~= Enum.UserInputType.Keyboard then return end
    local key = input.KeyCode
    if key == Enum.KeyCode.J then startCameraShot()
    elseif key == Enum.KeyCode.K then stopCameraShot(false)
    elseif key == Enum.KeyCode.L then cycleCameraShotMode(1)
    elseif key == Enum.KeyCode.U then applyCameraAngle()
    elseif key == Enum.KeyCode.V then
        setCameraControlMode(cameraOptions.control == "Karakter" and "Freecam" or "Karakter")
    elseif key == Enum.KeyCode.T then
        setCameraFocusMode(cameraOptions.focus == "Pemain" and "Scene" or "Pemain")
    elseif key == Enum.KeyCode.F then
        setCameraFocusMode("Scene")
    end
end)

UserInputService.InputChanged:Connect(function(input)
    if photoActive and mouseLooking and input.UserInputType == Enum.UserInputType.MouseMovement then
        rotatePhoto(input.Delta.X * 0.0035, input.Delta.Y * 0.0035)
    end
end)
UserInputService.WindowFocusReleased:Connect(function()
    if photoActive then
        clearPhotoInput()
    end
end)
UserInputService.TextBoxFocused:Connect(function()
    if photoActive then
        clearPhotoInput()
    end
end)
player.CharacterAdded:Connect(exitPhoto)

local function moveFromTouch(input)
    local delta = Vector2.new(input.Position.X, input.Position.Y) - stickOrigin
    local radius = 32
    touchMove = delta.Magnitude > radius and delta.Unit or delta / radius
    stickKnob.Position = UDim2.new(0.5, touchMove.X * radius, 0.5, touchMove.Y * radius)
end

moveStick.InputBegan:Connect(function(input)
    if photoTouch.Visible and not moveStickInput and input.UserInputType == Enum.UserInputType.Touch then
        moveStickInput = input
        stickOrigin = Vector2.new(input.Position.X, input.Position.Y)
    end
end)
lookSurface.InputBegan:Connect(function(input)
    if photoTouch.Visible and not lookInput and input.UserInputType == Enum.UserInputType.Touch then
        lookInput = input
    end
end)
riseButton.InputBegan:Connect(function(input)
    if photoTouch.Visible and input.UserInputType == Enum.UserInputType.Touch then
        touchVertical[input] = 1
    end
end)
lowerButton.InputBegan:Connect(function(input)
    if photoTouch.Visible and input.UserInputType == Enum.UserInputType.Touch then
        touchVertical[input] = -1
    end
end)

UserInputService.TouchMoved:Connect(function(input)
    if not photoTouch.Visible then
        return
    end
    if input == moveStickInput then
        moveFromTouch(input)
    elseif input == lookInput then
        rotatePhoto(input.Delta.X * 0.006, input.Delta.Y * 0.006)
    end
end)
UserInputService.TouchEnded:Connect(function(input)
    if input == moveStickInput then
        moveStickInput = nil
        stickOrigin = nil
        touchMove = Vector2.zero
        stickKnob.Position = UDim2.fromScale(0.5, 0.5)
    elseif input == lookInput then
        lookInput = nil
    end
    touchVertical[input] = nil
end)

-- CLEAN VIEW ONLY. Tidak ada tombol Foto dan tidak ada API screenshot.
;(function() -- clean UI (isolated scope, safe from Luau 200-local limit)
local photoHiddenGuis = {}
local photoHiddenCore = {}
local coreGuiToHide = {
    Enum.CoreGuiType.Chat, Enum.CoreGuiType.PlayerList,
    Enum.CoreGuiType.Backpack, Enum.CoreGuiType.Health, Enum.CoreGuiType.EmotesMenu,
}
local StarterGui = game:GetService("StarterGui")
local function hidePhotoGuis()
    for _, child in ipairs(playerGui:GetChildren()) do
        if child:IsA("ScreenGui") and photoHiddenGuis[child] == nil then
            photoHiddenGuis[child] = child.Enabled
            child.Enabled = false
        end
    end
end
restorePhotoUi = function()
    if not photoCleanMode then return end
    photoCleanMode = false
    for gui, wasEnabled in pairs(photoHiddenGuis) do
        if gui.Parent then pcall(function() gui.Enabled = wasEnabled end) end
        photoHiddenGuis[gui] = nil
    end
    for kind, wasEnabled in pairs(photoHiddenCore) do
        pcall(function() StarterGui:SetCoreGuiEnabled(kind, wasEnabled) end)
        photoHiddenCore[kind] = nil
    end
    if photoActive then photoMessage.Text = "GUI pulih. Tekan H untuk restore saat Bersih." end
end
enterPhotoCleanMode = function()
    if not photoActive or photoCleanMode then return end
    photoCleanMode = true
    hidePhotoGuis()
    for _, kind in ipairs(coreGuiToHide) do
        local ok, enabled = pcall(function() return StarterGui:GetCoreGuiEnabled(kind) end)
        if ok then
            photoHiddenCore[kind] = enabled
            pcall(function() StarterGui:SetCoreGuiEnabled(kind, false) end)
        end
    end
end
quickShotClean.Activated:Connect(function()
    if not photoActive then return end
    photoMessage.Text = "Bersih aktif. Tekan H/Right Ctrl untuk mengembalikan GUI."
    task.delay(0.7, function()
        if photoActive and not photoCleanMode then enterPhotoCleanMode() end
    end)
end)
UserInputService.InputBegan:Connect(function(input)
    if photoCleanMode and input.KeyCode == Enum.KeyCode.H then restorePhotoUi() end
end)
UserInputService.TouchTap:Connect(function(positions)
    if photoCleanMode and #positions >= 2 then restorePhotoUi() end
end)
end)() -- clean UI

refreshVisibility = function()
    local showUi = not introActive and not photoActive
    main.Visible = showUi and panelEnabled and not isMinimized
    launcher.Visible = showUi and panelEnabled and isMinimized
    if not launcher.Visible and modern.setIslandExpanded then modern.setIslandExpanded(false, true) end
    telemetry.Visible = showUi and hudEnabled
    waypointHud.Visible = showUi and activeWaypoint ~= nil
    photoDock.Visible = photoActive and not introActive
    photoShotDock.Visible = photoActive and not introActive
    flyMobileDock.Visible = not introActive and isFlying and UserInputService.TouchEnabled and not photoActive
    refreshPhotoControls()
    refreshOverlayUpdates()
end

end)() -- freecam controls + visibility manager

--==================================================
-- CATALOG: Marketplace EmoteAnimation + Animation Bundle dari daftar referensi.
-- Pemutaran emote tetap tunduk kepada izin aset Roblox.
--==================================================
;(function() -- katalog Marketplace
local catalogPages
local catalogResults = {}
catalogFavorites = { Emote = modern.favoriteStore.Emote }
local catalogFilterFavorites = false
local catalogBusy = false
local catalogSearchVersion = 0
local activeEmoteTrack
local activeEmoteId
local activeEmoteListener
local activeEmoteWatchdog
local activeEmoteAnimate
local activeEmoteAnimateWasDisabled
local lastEmoteRequest = 0

local catalogPage = pages.Katalog
local catalogModes = frame(catalogPage, UDim2.new(1, -6, 0, 42))
local catalogEmotes = button(catalogModes, "Emote", UDim2.new(1, 0, 1, 0), COLORS.AccentDark)
local catalogKeyword = textBox(catalogPage, "Cari di Marketplace Roblox...", UDim2.new(1, -117, 0, 43))
catalogKeyword.Position = UDim2.fromOffset(0, 49)
local catalogSearchButton = button(catalogPage, "Cari", UDim2.fromOffset(106, 43), COLORS.AccentDark)
catalogSearchButton.Position = UDim2.new(1, -108, 0, 49)
local catalogOptionBar = frame(catalogPage, UDim2.new(1, -6, 0, 38), UDim2.fromOffset(0, 99))
local onlyFavoritesButton = button(catalogOptionBar, "☆ Favorit", UDim2.new(0.40, -3, 1, 0))
local nextCatalogButton = button(catalogOptionBar, "Halaman berikut", UDim2.new(0.40, -3, 1, 0))
nextCatalogButton.Position = UDim2.fromScale(0.40, 0)
local stopEmoteButton = button(catalogOptionBar, "Stop", UDim2.new(0.20, -3, 1, 0))
stopEmoteButton.Position = UDim2.fromScale(0.80, 0)
local catalogStatus = label(catalogPage, "Cari emote di Marketplace Roblox.", 12)
catalogStatus.Position = UDim2.fromOffset(5, 139)
catalogStatus.Size = UDim2.new(1, -10, 0, 34)
catalogStatus.TextColor3 = COLORS.Muted
catalogStatus.TextWrapped = true
catalogStatus.TextTruncate = Enum.TextTruncate.None
local catalogList = scroller(catalogPage, UDim2.new(1, 0, 1, -176), 176)

local function catalogMessage(message, isError)
    catalogStatus.Text = message
    catalogStatus.TextColor3 = isError and COLORS.Yellow or COLORS.Muted
    if isError then warn("[Panel Fajar / Katalog] " .. message) end
end

local function getCatalogFavoriteList()
    local result = {}
    for _, item in pairs(catalogFavorites.Emote) do
        table.insert(result, item)
    end
    table.sort(result, function(a, b) return (a.Name or ""):lower() < (b.Name or ""):lower() end)
    return result
end

-- NOTE: Marketplace EmoteAnimation catalog IDs are not necessarily directly
-- playable Animation IDs. Prefer the Roblox HumanoidDescription + PlayEmoteAsync
-- route; direct loading is only a fallback for authorized animation assets.
local activeEmoteDescription
local activeEmoteDescriptionAdded
local activeEmoteSavedEmotes
local activeEmoteSavedEquipped

local function stopActiveEmote()
    lastEmoteRequest += 1
    if activeEmoteWatchdog then
        activeEmoteWatchdog:Disconnect()
        activeEmoteWatchdog = nil
    end
    if activeEmoteListener then
        activeEmoteListener:Disconnect()
        activeEmoteListener = nil
    end
    if activeEmoteTrack then
        pcall(function()
            activeEmoteTrack:Stop(0.12)
            activeEmoteTrack:Destroy()
        end)
        activeEmoteTrack = nil
    end
    -- Restore original equipped emotes rather than permanently overwriting the
    -- player's own emote wheel (only if it was modified by our script).
    if activeEmoteDescription and activeEmoteDescription.Parent then
        if activeEmoteDescriptionAdded then
            pcall(function() activeEmoteDescription:Destroy() end)
        else
            if activeEmoteSavedEmotes then
                pcall(function()
                    activeEmoteDescription:SetEmotes(activeEmoteSavedEmotes)
                end)
            end
            if activeEmoteSavedEquipped then
                pcall(function()
                    activeEmoteDescription:SetEquippedEmotes(activeEmoteSavedEquipped)
                end)
            end
        end
    end
    activeEmoteDescription = nil
    activeEmoteDescriptionAdded = nil
    activeEmoteSavedEmotes = nil
    activeEmoteSavedEquipped = nil
    activeEmoteId = nil
    modern.flags.Emote = false
    if activeEmoteAnimate and activeEmoteAnimate.Parent then
        activeEmoteAnimate.Disabled = activeEmoteAnimateWasDisabled or false
    end
    activeEmoteAnimate = nil
    activeEmoteAnimateWasDisabled = nil
end
stopEmotePlayback = stopActiveEmote

local function lockEmoteAgainstMovement(character, humanoid, animator, request)
    modern.flags.Emote = true
    -- Standard Roblox movement animations must not stop the chosen emote.
    activeEmoteAnimate = character:FindFirstChild("Animate")
    if activeEmoteAnimate and activeEmoteAnimate:IsA("LocalScript") then
        activeEmoteAnimateWasDisabled = activeEmoteAnimate.Disabled
        activeEmoteAnimate.Disabled = true
    else
        activeEmoteAnimate = nil
    end
    for _, track in ipairs(animator:GetPlayingAnimationTracks()) do
        if track ~= activeEmoteTrack then
            pcall(function()
                if track.Priority.Value < Enum.AnimationPriority.Action.Value then
                    track:Stop(0.12)
                end
            end)
        end
    end
    if activeEmoteTrack then
        pcall(function()
            activeEmoteTrack.Priority = Enum.AnimationPriority.Action4
            activeEmoteTrack.Looped = true
        end)
    end
    local accumulated = 0
    activeEmoteWatchdog = RunService.Heartbeat:Connect(function(dt)
        if request ~= lastEmoteRequest or player.Character ~= character
            or humanoid.Health <= 0 or not character.Parent then
            stopActiveEmote()
            return
        end
        accumulated += dt
        if accumulated < 0.14 then return end
        accumulated = 0
        if activeEmoteAnimate and activeEmoteAnimate.Parent
            and not activeEmoteAnimate.Disabled then
            activeEmoteAnimate.Disabled = true
        end
        if activeEmoteTrack and not activeEmoteTrack.IsPlaying then
            pcall(function()
                activeEmoteTrack.Looped = true
                activeEmoteTrack.Priority = Enum.AnimationPriority.Action4
                activeEmoteTrack:Play(0.05, 1, 1)
            end)
        end
    end)
end

stopEmoteButton.Activated:Connect(function()
    stopActiveEmote()
    catalogMessage("Emote dihentikan.")
end)

local function getLocalRig()
    local char = player.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not hum or hum.Health <= 0 then
        return nil,nil,nil,"Karakter belum siap / sudah mati."
    end
    if hum.RigType ~= Enum.HumanoidRigType.R15 then
        return nil,nil,nil,"Emote Marketplace memerlukan karakter R15."
    end
    local animator = hum:FindFirstChildOfClass("Animator")
    if not animator then
        return nil,nil,nil,"Animator belum tersedia. Coba respawn."
    end
    return char,hum,animator
end

local function directAnimationFallback(animator, assetId)
    local anim = Instance.new("Animation")
    anim.AnimationId = "rbxassetid://" .. tostring(assetId)
    local success, track = pcall(function()
        return animator:LoadAnimation(anim)
    end)
    anim:Destroy()
    if not success or not track then
        return nil, "Izin animasi/ID tidak didukung"
    end
    local ok = pcall(function()
        track.Priority = Enum.AnimationPriority.Action4
        track.Looped = true
        track:Play(0.15)
    end)
    if not ok then
        pcall(function() track:Destroy() end)
        return nil, "Tidak dapat memutar animasi"
    end
    local duration = 0
    while duration < 1.0 and track.Length <= 0 do
        duration += task.wait(0.08)
    end
    if track.Length <= 0 then
        pcall(function() track:Stop(0);track:Destroy() end)
        return nil, "Asset katalog bukan Animation ID yang dapat di-load"
    end
    return track
end

local function prepareNativeEmote(humanoid, assetId, name)
    local desc = humanoid:FindFirstChildOfClass("HumanoidDescription")
    local created = false
    if not desc then
        -- GetAppliedDescription returns a COPY, so it must be attached to the
        -- humanoid to be seen by PlayEmoteAsync. Do NOT apply it as an outfit.
        local ok, applied = pcall(function()
            return humanoid:GetAppliedDescription()
        end)
        desc = ok and applied or nil
        if not desc then
            local fetched, fromProfile = pcall(function()
                return Players:GetHumanoidDescriptionFromUserIdAsync(player.UserId)
            end)
            desc = fetched and fromProfile or nil
        end
        if not desc then
            desc = Instance.new("HumanoidDescription")
        end
        desc.Name = "HumanoidDescription"
        desc.Parent = humanoid
        created = true
    end
    local originalEmotes
    local originalEquipped
    local ok, err = pcall(function()
        originalEmotes = desc:GetEmotes()
        originalEquipped = desc:GetEquippedEmotes()
        local newEmotes = table.clone(originalEmotes)
        newEmotes[name] = {assetId}
        desc:SetEmotes(newEmotes)
        local newEquipped = {}
        for _, entry in ipairs(originalEquipped) do
            local entryName = type(entry) == "string" and entry
                or (type(entry) == "table" and entry.Name)
            if entryName and entryName ~= name and #newEquipped < 7 then
                table.insert(newEquipped, entryName)
            end
        end
        table.insert(newEquipped, name)
        desc:SetEquippedEmotes(newEquipped)
    end)
    if not ok then
        if created then pcall(function() desc:Destroy() end) end
        return nil, "Roblox tidak mengizinkan emote ini: " .. tostring(err)
    end
    activeEmoteDescription = desc
    activeEmoteDescriptionAdded = created
    activeEmoteSavedEmotes = originalEmotes
    activeEmoteSavedEquipped = originalEquipped
    return desc
end

local function playCatalogEmote(item)
    if modern.bundleBusy then catalogMessage("Tunggu pemasangan animation bundle selesai.", true); return end
    if carryTarget and stopCarry then stopCarry() end
    stopActiveEmote()
    local request = lastEmoteRequest
    local character, humanoid, animator, reason = getLocalRig()
    if not character then catalogMessage(reason, true); return end
    local id = tonumber(item.Id)
    if not id then catalogMessage("ID emote tidak valid.", true); return end
    local title = tostring(item.Name or id)
    catalogMessage("Memuat " .. title .. " lewat emote Roblox...")
    local name = "FajarCatalog_" .. tostring(id)
    local desc, descError = prepareNativeEmote(humanoid, id, name)
    local nativeError = descError or "Emote tidak dijalankan"
    if desc then
        local previous = {}
        for _, t in ipairs(animator:GetPlayingAnimationTracks()) do
            previous[t] = true
        end
        local spawnedTrack
        -- IMPORTANT: the animation ID used internally can differ from the
        -- Marketplace emote catalog ID, so don't match on AnimationId == id.
        activeEmoteListener = animator.AnimationPlayed:Connect(function(t)
            if request ~= lastEmoteRequest or player.Character ~= character then return end
            if not previous[t] then spawnedTrack = t end
        end)
        local played, output = pcall(function()
            return humanoid:PlayEmoteAsync(name)
        end)
        if player.Character ~= character or request ~= lastEmoteRequest then return end
        if played and output == true then
            task.wait(0.10)
            if player.Character ~= character or request ~= lastEmoteRequest then return end
            if not spawnedTrack then
                for _, t in ipairs(animator:GetPlayingAnimationTracks()) do
                    if not previous[t] then spawnedTrack = t end
                end
            end
            if spawnedTrack then
                if activeEmoteListener then activeEmoteListener:Disconnect(); activeEmoteListener=nil end
                activeEmoteTrack = spawnedTrack
                activeEmoteId = id
                lockEmoteAgainstMovement(character, humanoid, animator, request)
                catalogMessage("Emote LOCK + LOOP: " .. title .. " · Bergerak tetap emote · Stop untuk lepas.")
                return
            end
            nativeError = "Emote dipanggil, tetapi Roblox tidak memberi AnimationTrack untuk di-lock"
        else
            nativeError = played and tostring(output) or tostring(output)
        end
    end
    if activeEmoteListener then activeEmoteListener:Disconnect(); activeEmoteListener=nil end
    -- A true Animation ID may work here when the experience has permission;
    -- don't claim any third-party Marketplace emote will load this way.
    local fallback, fallbackError = directAnimationFallback(animator, id)
    if player.Character ~= character or request ~= lastEmoteRequest then
        if fallback then pcall(function() fallback:Stop(0);fallback:Destroy() end) end
        return
    end
    if fallback then
        activeEmoteTrack = fallback
        activeEmoteId = id
        lockEmoteAgainstMovement(character, humanoid, animator, request)
        catalogMessage("Emote LOCK + LOOP: " .. title .. " · Tekan Stop untuk lepas.")
        return
    end
    stopActiveEmote()
    catalogMessage("Tidak bisa memutar emote ini. Roblox membatasi asset/izin atau emote belum tersedia untuk avatar. "
        .. "Native: " .. tostring(nativeError):sub(1,70), true)
end

local function getCatalogItemId(value)
    return tonumber(value and value.Id)
end

renderCatalog = function()
    for _, child in ipairs(catalogList:GetChildren()) do
        if child:IsA("Frame") then child:Destroy() end
    end
    local results = catalogFilterFavorites and getCatalogFavoriteList() or catalogResults
    local isNarrow = content.AbsoluteSize.X / math.max(modern.mainScale.Scale, 0.05) < 393
    for index, item in ipairs(results) do
        if index > 100 and not catalogFilterFavorites then break end
        local id = getCatalogItemId(item)
        if id then
            local row = listRow(catalogList, isNarrow and 103 or 72, index)
            local avatar = ui("ImageLabel", row, {
                Size = UDim2.fromOffset(50, 50), Position = UDim2.fromOffset(8, 8),
                BackgroundColor3 = COLORS.Surface2, BorderSizePixel = 0,
                Image = string.format("rbxthumb://type=Asset&id=%d&w=150&h=150", id),
            })
            round(avatar, 5)
            local title = label(row, tostring(item.Name or "Tanpa nama"), 14, true)
            title.Position = UDim2.fromOffset(67, 7)
            title.Size = UDim2.new(1, isNarrow and -75 or -217, 0, 26)
            local priceText = item.Price ~= nil and (tostring(item.Price) .. " R$") or "Marketplace"
            local idLabel = label(row, priceText .. " · ID " .. id, 12)
            idLabel.TextColor3 = COLORS.Muted
            idLabel.Position = UDim2.fromOffset(67, 35)
            idLabel.Size = UDim2.new(1, -75, 0, 23)
            local fav = button(row, catalogFavorites.Emote[id] and "★" or "☆", UDim2.fromOffset(45, 42))
            fav.TextSize = 21
            local use = button(row, "Main", UDim2.fromOffset(87, 42), COLORS.AccentDark)
            if isNarrow then
                fav.Position = UDim2.new(1, -141, 0, 57)
                use.Position = UDim2.new(1, -91, 0, 57)
            else
                fav.Position = UDim2.new(1, -145, 0, 15)
                use.Position = UDim2.new(1, -95, 0, 15)
            end
            fav.Activated:Connect(function()
                if catalogFavorites.Emote[id] then
                    catalogFavorites.Emote[id] = nil
                else
                    catalogFavorites.Emote[id] = {
                        Id = id, Name = tostring(item.Name or ("Item " .. id)),
                        Price = tonumber(item.Price),
                    }
                end
                modern.favoriteStore.save()
                if catalogFilterFavorites then renderCatalog()
                else
                    fav.Text = catalogFavorites.Emote[id] and "★" or "☆"
                end
            end)
            use.Activated:Connect(function()
                task.spawn(function() playCatalogEmote(item) end)
            end)
        end
    end
    if #results == 0 and not catalogBusy then
        catalogStatus.Text = catalogFilterFavorites and "Belum ada favorit kategori ini." or
            "Belum ada hasil. Tekan Cari untuk mengambil dari Marketplace."
    end
end

local function updateCatalogFavoritesButton()
    onlyFavoritesButton.Text = catalogFilterFavorites and "★ Semua" or "☆ Favorit"
    renderCatalog()
end
onlyFavoritesButton.Activated:Connect(function()
    catalogFilterFavorites = not catalogFilterFavorites
    updateCatalogFavoritesButton()
end)

local function searchCatalog()
    if catalogBusy then return end
    catalogBusy = true
    catalogFilterFavorites = false
    catalogSearchVersion += 1
    local version = catalogSearchVersion
    onlyFavoritesButton.Text = "☆ Favorit"
    catalogStatus.Text = "Mencari emote di Marketplace..."
    catalogResults = {}
    renderCatalog()
    task.spawn(function()
        local searchParams = CatalogSearchParams.new()
        searchParams.Limit = 30
        searchParams.SearchKeyword = catalogKeyword.Text:sub(1, 100)
        searchParams.IncludeOffSale = true
        searchParams.AssetTypes = {Enum.AvatarAssetType.EmoteAnimation}
        local ok, pages = pcall(function()
            return AvatarEditorService:SearchCatalogAsync(searchParams)
        end)
        if version ~= catalogSearchVersion then
            catalogBusy = false
            return
        end
        catalogBusy = false
        if not ok then
            catalogStatus.Text = "Pencarian emote gagal: API dibatasi / coba lagi."
            return
        end
        catalogPages = pages
        for _, item in ipairs(pages:GetCurrentPage()) do
            if item.ItemType == "Asset" and item.AssetType == "EmoteAnimation" then
                table.insert(catalogResults, item)
            end
        end
        catalogStatus.Text = #catalogResults .. " emote ditemukan."
        renderCatalog()
    end)
end
catalogSearchButton.Activated:Connect(searchCatalog)
catalogKeyword.FocusLost:Connect(function(enterPressed)
    if enterPressed then searchCatalog() end
end)
nextCatalogButton.Activated:Connect(function()
    if catalogBusy or not catalogPages or catalogPages.IsFinished then
        catalogStatus.Text = "Tidak ada halaman lain / sedang memuat."
        return
    end
    catalogBusy = true
    local version = catalogSearchVersion
    catalogStatus.Text = "Memuat halaman berikut..."
    task.spawn(function()
        local ok = pcall(function() catalogPages:AdvanceToNextPageAsync() end)
        if version ~= catalogSearchVersion then
            catalogBusy = false
            return
        end
        catalogBusy = false
        if not ok then catalogStatus.Text = "Gagal mengambil halaman selanjutnya."; return end
        catalogResults = {}
        for _, item in ipairs(catalogPages:GetCurrentPage()) do
            if item.ItemType == "Asset" and item.AssetType == "EmoteAnimation" then
                table.insert(catalogResults, item)
            end
        end
        catalogStatus.Text = "Halaman baru: " .. #catalogResults .. " emote."
        renderCatalog()
    end)
end)

player.CharacterAdded:Connect(function()
    stopActiveEmote()
end)

-- Animation Bundle: use the reference's movement IDs, not Marketplace emote IDs.
;(function()
    local PACKS = {
	["Adidas Sports"] = {
		WalkAnim = 18537392113,
		RunAnim  = 18537384940,
		JumpAnim = 18537380791,
		FallAnim = 18537367238,
		SwimIdle = 18537387180,
		Swim     = 18537389531,
		Animation1 = 18537376492,
		Animation2 = 18537371272,
		ClimbAnim = 18537363391,
	},
	["Adidas Community"] = {
		WalkAnim = 122150855457006,
		RunAnim  = 82598234841035,
		JumpAnim = 75290611992385,
		FallAnim = 98600215928904,
		SwimIdle = 109346520324160,
		Swim     = 133308483266208,
		Animation1 = 122257458498464,
		Animation2 = 102357151005774,
		ClimbAnim = 88763136693023,
	},
	["Adidas Aura"] = {
		WalkAnim = 83842218823011,
		RunAnim  = 118320322718866,
		JumpAnim = 109996626521204,
		FallAnim = 95603166884636,
		SwimIdle = 94922130551805,
		Swim     = 134530128383903,
		Animation1 = 110211186840347,
		Animation2 = 114191137265065,
		ClimbAnim = 97824616490448,
	},
	["Wicked Popular"] = {
		WalkAnim = 92072849924640,
		RunAnim = 72301599441680,
		JumpAnim = 104325245285198,
		FallAnim = 121152442762481,
		Animation1 = 118832222982049,
		ClimbAnim = 131326830509784,
		SwimIdle = 113199415118199,
		Swim = 99384245425157,
		Animation2 = 76049494037641,
	},
	Elder = {
		WalkAnim = 10921111375,
		RunAnim  = 10921104374,
		JumpAnim = 10921107367,
		FallAnim = 10921105765,
		SwimIdle = 10921110146,
		Swim     = 10921108971,
		ClimbAnim = 10921100400,
		Animation1 = 10921101664,
		Animation2 = 10921102574,
	},
	Zombie = {
		WalkAnim = 10921355261,
		RunAnim  = 616163682,
		JumpAnim = 10921351278,
		FallAnim = 10921350320,
		SwimIdle = 10921353442,
		Swim     = 10921352344,
		Animation1 = 10921344533,
		Animation2 = 10921345304,
		ClimbAnim = 10921343576,
	},
	Mage = {
		WalkAnim = 10921152678,
		RunAnim  = 10921148209,
		JumpAnim = 10921149743,
		FallAnim = 10921148939,
		SwimIdle = 10921151661,
		Swim     = 10921150788,
		ClimbAnim = 10921143404,
		Animation1 = 10921144709,
		Animation2 = 10921145797,
	},

	["Catwalk Glam"] = {
		WalkAnim = 109168724482748,
		RunAnim  = 81024476153754,
		JumpAnim = 116936326516985,
		FallAnim = 92294537340807,
		SwimIdle = 98854111361360,
		Swim     = 134591743181628,
		ClimbAnim = 119377220967554,
		Animation1 = 133806214992291,
		Animation2 = 94970088341563,
	},
	Astronaut = {
		WalkAnim = 10921046031,
		RunAnim  = 10921039308,
		JumpAnim = 10921042494,
		FallAnim = 10921040576,
		SwimIdle = 10921045006,
		Swim     = 10921044000,
		ClimbAnim = 10921032124,
		Animation1 = 10921034824,
		Animation2 = 10921036806,
	},
	['Wicked "Dancing Through Life"'] = {
		WalkAnim = 73718308412641,
		RunAnim  = 135515454877967,
		JumpAnim = 78508480717326,
		FallAnim = 78147885297412,
		SwimIdle = 129183123083281,
		Swim     = 110657013921774,
		ClimbAnim = 129447497744818,
		Animation1 = 92849173543269,
		Animation2 = 132238900951109,
	},
	Werewolf = {
		WalkAnim = 10921342074,
		RunAnim  = 10921336997,
		JumpAnim = nil,
		FallAnim = 10921337907,
		SwimIdle = 10921341319,
		Swim     = 10921340419,
		ClimbAnim = 10921329322,
		Animation1 = 10921330408,
		Animation2 = 10921333667,
	},
	Superhero = {
		WalkAnim = 10921298616,
		RunAnim  = 10921291831,
		JumpAnim = 10921294559,
		FallAnim = 10921293373,
		SwimIdle = 10921297391,
		Swim     = 10921295495,
		ClimbAnim = 10921286911,
		Animation1 = 10921288909,
		Animation2 = 10921290167,
	},
	Toy = {
		WalkAnim = 10921312010,
		RunAnim  = 10921306285,
		JumpAnim = 10921308158,
		FallAnim = 10921307241,
		SwimIdle = 10921310341,
		Swim     = 10921309319,
		ClimbAnim = 10921300839,
		Animation1 = 10921301576,
		Animation2 = nil,
	},
	["No Boundaries"] = {
		WalkAnim = 18747074203,
		RunAnim  = 18747070484,
		JumpAnim = 18747069148,
		FallAnim = 18747062535,
		SwimIdle = 18747071682,
		Swim     = 18747073181,
		ClimbAnim = 18747060903,
		Animation1 = 18747067405,
		Animation2 = 18747063918,
	},
	NFL = {
		WalkAnim = 110358958299415,
		RunAnim  = 117333533048078,
		JumpAnim = 119846112151352,
		FallAnim = 129773241321032,
		SwimIdle = 79090109939093,
		Swim     = 132697394189921,
		ClimbAnim = 134630013742019,
		Animation1 = 92080889861410,
		Animation2 = 74451233229259,
	},
	["Amazon Unboxed"] = {
		WalkAnim = 90478085024465,
		RunAnim  = 134824450619865,
		JumpAnim = 121454505477205,
		FallAnim = 94788218468396,
		SwimIdle = 129126268464847,
		Swim     = 105962919001086,
		ClimbAnim = 121145883950231,
		Animation1 = 98281136301627,
		Animation2 = nil,
	},
	Vampire = {
		WalkAnim = 10921326949,
		RunAnim  = 10921320299,
		JumpAnim = 10921322186,
		FallAnim = 10921321317,
		SwimIdle = 10921325443,
		Swim     = 10921324408,
		ClimbAnim = 10921314188,
		Animation1 = 10921315373,
		Animation2 = nil,
	},

	["Ninja"] = {
		Run=656118852, Walk=656121766, Jump=656117878, Fall=656115606,
		Swim=656119721, SwimIdle=656121397, Climb=656114359,
		Idle={656117400,656118341,886742569}
	},
	["Robot"] = {
		Run=616091570, Walk=616095330, Jump=616090535, Fall=616087089,
		Swim=616092998, SwimIdle=616094091, Climb=616086039,
		Idle={616088211,616089559,885531463}
	},
	["Levitation"] = {
		Run=616010382, Walk=616013216, Jump=616008936, Fall=616005863,
		Swim=616011509, SwimIdle=616012453, Climb=616003713,
		Idle={616006778,616008087,886862142}
	},
	["Stylish"] = {
		Run=616140816, Walk=616146177, Jump=616139451, Fall=616134815,
		Swim=616143378, SwimIdle=616144772, Climb=616133594,
		Idle={616136790,616138447,886888594}
	},
	["Bubbly"] = {
		Run=910025107, Walk=910034870, Jump=910016857, Fall=910001910,
		Swim=910028158, SwimIdle=910030921, Climb=909997997,
		Idle={910004836,910009958,1018536639}
	},
	["Cartoon"] = {
		Run=742638842, Walk=742640026, Jump=742637942, Fall=742637151,
		Swim=742639220, SwimIdle=742639812, Climb=742636889,
		Idle={742637544,742638445,885477856}
	},
}
    local attr = "AnimPack_Last"
    local selected = player:GetAttribute(attr)
    if type(selected) ~= "string" or not PACKS[selected] then selected = nil end
    local baseline, serial, closed = nil, 0, false
    local slots = {
        {"walk", "WalkAnim", "Walk"}, {"run", "RunAnim", "Run"},
        {"jump", "JumpAnim", "Jump"}, {"fall", "FallAnim", "Fall"},
        {"climb", "ClimbAnim", "Climb"}, {"swim", "Swim", "Swim"},
        {"swimidle", "SwimIdle", "Swim"},
    }
    local names = {}
    local rank = {["Adidas Sports"] = 1, ["Adidas Community"] = 2, ["Adidas Aura"] = 3}
    for name in pairs(PACKS) do table.insert(names, name) end
    table.sort(names, function(a,b)
        if rank[a] or rank[b] then return (rank[a] or 99) < (rank[b] or 99) end
        return a:lower() < b:lower()
    end)

    local bundleTab = button(catalogModes, "Animation Bundle", UDim2.new(0.5, -4, 1, 0))
    bundleTab.Position = UDim2.new(0.5, 4, 0, 0)
    catalogEmotes.Size = UDim2.new(0.5, -4, 1, 0)
    local pane = frame(catalogPage, UDim2.new(1, 0, 1, -49), UDim2.fromOffset(0,49))
    pane.Name = "AnimationBundles"
    pane.Visible = false
    local keyword = textBox(pane, "Cari animation bundle...", UDim2.new(1, -117, 0, 43))
    local clear = button(pane, "Clear", UDim2.fromOffset(106,43))
    clear.Position = UDim2.new(1,-108,0,0)
    local options = frame(pane, UDim2.new(1,-6,0,38), UDim2.fromOffset(0,50))
    local favorite = button(options, "☆ Favorit", UDim2.new(0.5,-3,1,0))
    local reset = button(options, "Reset Default", UDim2.new(0.5,-3,1,0))
    reset.Position = UDim2.fromScale(0.5,0)
    local status = label(pane, "", 12)
    status.Position = UDim2.fromOffset(5,90)
    status.Size = UDim2.new(1,-10,0,34)
    status.TextWrapped = true
    status.TextTruncate = Enum.TextTruncate.None
    local list = scroller(pane, UDim2.new(1,0,1,-127), 127)
    local onlyFav = false
    local redraw
    local function message(text, failed)
        if closed then return end
        status.Text = text
        status.TextColor3 = failed and COLORS.Yellow or COLORS.Muted
        if failed then warn("[Panel Fajar / Bundle] " .. text) end
    end
    local function saveSelection(name)
        selected = name
        player:SetAttribute(attr, name)
    end
    local function restoreObjects(state)
        if not state then return end
        for obj, id in pairs(state.original) do
            if obj.Parent then obj.AnimationId = id end
        end
        for _, obj in ipairs(state.created) do
            if obj.Parent then obj:Destroy() end
        end
        table.clear(state.created)
    end
    local function stopMovementTracks(hum)
        local animator = hum and hum:FindFirstChildOfClass("Animator")
        if not animator then return end
        for _, track in ipairs(animator:GetPlayingAnimationTracks()) do
            if track.Priority.Value < Enum.AnimationPriority.Action.Value then
                pcall(function() track:Stop(0) end)
            end
        end
    end
    local function ensureSlot(state, folder, name, fallback)
        local obj = folder:FindFirstChild(name)
        if obj and obj:IsA("Animation") then return obj end
        if fallback then
            obj = folder:FindFirstChildOfClass("Animation")
            if obj then return obj end
        end
        obj = Instance.new("Animation")
        obj.Name = name
        obj.Parent = folder
        table.insert(state.created, obj)
        return obj
    end
    local function setId(obj, id)
        if obj and id then obj.AnimationId = "rbxassetid://" .. tostring(id) end
    end
    local function waitRig(char, request)
        for _ = 1, 50 do
            if closed or serial ~= request or player.Character ~= char then return nil end
            local hum = char and char:FindFirstChildOfClass("Humanoid")
            local anim = char and char:FindFirstChild("Animate")
            if hum and hum.RigType ~= Enum.HumanoidRigType.R15 then
                return nil, "Animation Bundle membutuhkan avatar R15."
            end
            if hum and hum.Health > 0 and anim and anim:IsA("LocalScript")
                and anim:FindFirstChild("idle") and anim:FindFirstChild("walk") and anim:FindFirstChild("run") then
                return anim, hum
            end
            task.wait(0.1)
        end
        return nil, "Animate R15 standar tidak ditemukan. Map mungkin memakai animasi custom."
    end
    local function finishRefresh(state, request)
        task.wait(0.06)
        if serial ~= request or closed then return false end
        if state.animate.Parent then state.animate.Disabled = state.disabled end
        modern.bundleBusy = false
        return true
    end
    local function apply(name, char)
        if closed or modern.bundleBusy or not PACKS[name] then return end
        modern.bundleBusy = true
        serial += 1
        local request = serial
        message("Memuat " .. name .. "...")
        local animate, hum = waitRig(char, request)
        if closed or serial ~= request then return end
        if not animate then
            modern.bundleBusy = false
            message(hum or "Karakter belum siap.", true)
            return
        end
        -- Release locked emote before capturing or restarting Animate.
        stopActiveEmote()
        if not baseline or baseline.animate ~= animate then
            baseline = {animate = animate, hum = hum, original = {}, created = {}, disabled = animate.Disabled}
            for _, folder in ipairs(animate:GetChildren()) do
                local relevant = folder.Name == "idle"
                for _, slot in ipairs(slots) do
                    if folder.Name == slot[1] then relevant = true; break end
                end
                if relevant then
                    for _, obj in ipairs(folder:GetChildren()) do
                        if obj:IsA("Animation") then baseline.original[obj] = obj.AnimationId end
                    end
                end
            end
        end
        local state = baseline
        if state.disabled then
            modern.bundleBusy = false
            message("Animate dinonaktifkan oleh map. Bundle tidak bisa diterapkan.", true)
            return
        end
        local pack = PACKS[name]
        local skipped = {}
        local ok, err = pcall(function()
            animate.Disabled = true
            stopMovementTracks(hum)
            -- Restore first so missing IDs never inherit a previous bundle.
            restoreObjects(state)
            for _, slot in ipairs(slots) do
                local folder = animate:FindFirstChild(slot[1])
                local id = pack[slot[2]] or pack[slot[3]]
                if folder and id then
                    setId(ensureSlot(state, folder, slot[2], true), id)
                    -- Custom Animate folders may contain several alternatives.
                    for _, obj in ipairs(folder:GetChildren()) do
                        if obj:IsA("Animation") then setId(obj, id) end
                    end
                elseif not folder or not id then
                    table.insert(skipped, slot[1])
                end
            end
            local idle = animate:FindFirstChild("idle")
            local ids = pack.Idle or {pack.Animation1 or pack.Animation2, pack.Animation2 or pack.Animation1}
            for i, id in ipairs(ids) do
                setId(ensureSlot(state, idle, "Animation" .. i, false), id)
            end
            -- Avoid retaining an old third idle or a custom idle alternative.
            for _, obj in ipairs(idle:GetChildren()) do
                if obj:IsA("Animation") then
                    local index = tonumber(obj.Name:match("^Animation(%d+)$"))
                    if not index or not ids[index] then setId(obj, ids[1]) end
                end
            end
        end)
        if not ok then
            pcall(restoreObjects, state)
            pcall(function() animate.Disabled = state.disabled end)
            baseline = nil
            modern.bundleBusy = false
            saveSelection(nil)
            message("Gagal memasang bundle: " .. tostring(err):sub(1,100), true)
            redraw()
            return
        end
        if not finishRefresh(state, request) then return end
        if player.Character ~= char or not animate.Parent then return end
        saveSelection(name)
        redraw()
        local suffix = #skipped > 0 and (" · Default: " .. table.concat(skipped, ", ")) or ""
        message("Bundle dipasang: " .. name .. suffix .. ". Aset tetap mengikuti izin Roblox.")
    end
    local function resetDefault()
        if closed then return end
        serial += 1
        modern.bundleBusy = false
        stopActiveEmote()
        saveSelection(nil)
        local state = baseline
        baseline = nil
        if state and state.animate.Parent then
            state.animate.Disabled = true
            stopMovementTracks(state.hum)
            local ok, err = pcall(restoreObjects, state)
            state.animate.Disabled = state.disabled
            if not ok then message("Reset gagal: " .. tostring(err), true); redraw(); return end
        end
        redraw()
        message("Animasi default dipulihkan.")
    end
    redraw = function()
        if closed then return end
        for _, child in ipairs(list:GetChildren()) do
            if child:IsA("Frame") then child:Destroy() end
        end
        local query = keyword.Text:lower()
        local count = 0
        for _, name in ipairs(names) do
            if (not onlyFav or modern.favoriteStore.Bundle[name]) and name:lower():find(query,1,true) then
                count += 1
                local row = listRow(list, 66, count)
                local title = rowText(row, name, 160)
                title.TextSize = 14
                local isActive = selected == name
                local star = button(row, modern.favoriteStore.Bundle[name] and "★" or "☆", UDim2.fromOffset(42,40))
                star.TextSize = 20
                star.Position = UDim2.new(1,-144,0,13)
                local use = button(row, isActive and "Aktif" or "Pakai", UDim2.fromOffset(90,40), isActive and COLORS.Accent or COLORS.AccentDark)
                use.Position = UDim2.new(1,-96,0,13)
                star.Activated:Connect(function()
                    local favs = modern.favoriteStore.Bundle
                    favs[name] = not favs[name] or nil
                    modern.favoriteStore.save()
                    redraw()
                end)
                use.Activated:Connect(function() task.spawn(apply, name, player.Character) end)
            end
        end
        if count == 0 then
            message(onlyFav and "Tidak ada bundle favorit yang cocok." or "Tidak ada bundle yang cocok.")
        else
            message((selected and ("Current: " .. selected) or "Current: Default") .. " · " .. count .. " bundle")
        end
    end
    modern.renderBundles = redraw
    local function setMode(bundles)
        for _, obj in ipairs({catalogKeyword, catalogSearchButton, catalogOptionBar, catalogStatus, catalogList}) do
            obj.Visible = not bundles
        end
        pane.Visible = bundles
        catalogEmotes.BackgroundColor3 = bundles and COLORS.Surface2 or COLORS.AccentDark
        bundleTab.BackgroundColor3 = bundles and COLORS.AccentDark or COLORS.Surface2
        if bundles then redraw() end
    end
    bundleTab.Activated:Connect(function() setMode(true) end)
    catalogEmotes.Activated:Connect(function() setMode(false) end)
    keyword:GetPropertyChangedSignal("Text"):Connect(redraw)
    clear.Activated:Connect(function() keyword.Text = ""; redraw() end)
    favorite.Activated:Connect(function()
        onlyFav = not onlyFav
        favorite.Text = onlyFav and "★ Semua" or "☆ Favorit"
        redraw()
    end)
    reset.Activated:Connect(resetDefault)
    local respawn = player.CharacterAdded:Connect(function(char)
        serial += 1
        modern.bundleBusy = false
        baseline = nil
        local name = selected
        if name then task.defer(apply, name, char) end
    end)
    screen.Destroying:Connect(function()
        closed = true
        serial += 1
        modern.bundleBusy = false
        respawn:Disconnect()
        stopActiveEmote()
        local state = baseline
        baseline = nil
        if state and state.animate.Parent then
            pcall(function()
                state.animate.Disabled = true
                stopMovementTracks(state.hum)
                restoreObjects(state)
                state.animate.Disabled = state.disabled
            end)
        end
    end)
    if selected and player.Character then task.defer(apply, selected, player.Character) end
    redraw()
end)()

end)() -- katalog Marketplace + Animation Bundle

-- Menu pengaturan: keybind, ekspor/impor profil & favorit emote.
;(function()
local settingsPage = scroller(pages.Pengaturan, UDim2.fromScale(1, 1))
local settingTitle = listRow(settingsPage, 40, 1)
rowText(settingTitle, "Shortcut keyboard", 8)
local bindLabels = {Fly="Fly", Photo="Freecam", Return="Teleport balik", Panel="Buka/Tutup panel"}
local bindingOrder = {"Fly", "Photo", "Return", "Panel"}
for index, action in ipairs(bindingOrder) do
    local row = listRow(settingsPage, 52, index + 1)
    rowText(row, bindLabels[action], 148)
    local bind = button(row, keybinds[action].Name, UDim2.fromOffset(125, 42))
    alignRight(bind, 8, 0, true)
    bindingButtons[action] = bind
    bind.Activated:Connect(function() startBinding(action) end)
end
local profileTitle = listRow(settingsPage, 44, 8)
rowText(profileTitle, "Profil & favorit (kode JSON)", 14)
local profileRow = listRow(settingsPage, 53, 9)
local exportProfile = button(profileRow, "Ekspor", UDim2.new(0.5, -4, 0, 43), COLORS.AccentDark)
exportProfile.Position = UDim2.fromOffset(4, 5)
local importProfile = button(profileRow, "Impor", UDim2.new(0.5, -7, 0, 43))
importProfile.Position = UDim2.new(0.5, 3, 0, 5)
local profileInputRow = listRow(settingsPage, 150, 10)
local profileInput = textBox(profileInputRow, "Tempel kode profil di sini; untuk menyimpan, salin manual teks hasil Ekspor.", UDim2.new(1, -8, 1, -8))
profileInput.Position = UDim2.fromOffset(4, 4)
profileInput.MultiLine = true
profileInput.TextWrapped = true
profileInput.TextYAlignment = Enum.TextYAlignment.Top
profileInput.TextSize = 12
local profileStatus = label(settingsPage, modern.favoriteStore.message, 13)
profileStatus.LayoutOrder = 11
profileStatus.TextColor3 = COLORS.Muted
profileStatus.TextWrapped = true
profileStatus.TextTruncate = Enum.TextTruncate.None
profileStatus.Size = UDim2.new(1, -8, 0, 56)
modern.favoriteStore.onStatus = function(message, failed)
    profileStatus.Text = message
    profileStatus.TextColor3 = failed and COLORS.Yellow or COLORS.Muted
end
modern.favoriteStore.onStatus(modern.favoriteStore.message, modern.favoriteStore.failed)

local quickTitle = listRow(settingsPage, 42, 12)
rowText(quickTitle, "Quick Commands", 8)
local quickRow = listRow(settingsPage, 53, 13)
local quickInput = textBox(quickRow, "fly, cam, return, goto @nama...", UDim2.new(1, -105, 0, 43))
quickInput.Position = UDim2.fromOffset(4, 5)
local runQuick = button(quickRow, "Jalankan", UDim2.fromOffset(93, 43), COLORS.AccentDark)
alignRight(runQuick, 4, 0, true)
local quickStatus = label(settingsPage, "Perintah: fly, cam, return, hud, goto @nama, follow @nama, carry @nama, tpw nama", 13)
quickStatus.LayoutOrder = 14
quickStatus.TextWrapped = true
quickStatus.TextTruncate = Enum.TextTruncate.None
quickStatus.TextColor3 = COLORS.Muted
quickStatus.Size = UDim2.new(1, -8, 0, 70)

local function dumpFavorite(kind)
    local out = {}
    for _, record in pairs(catalogFavorites[kind]) do
        table.insert(out, {Id = record.Id, Name = record.Name, Price = record.Price})
    end
    table.sort(out, function(a,b) return a.Id < b.Id end)
    return out
end
exportProfile.Activated:Connect(function()
    local bindings = {}
    for action, key in pairs(keybinds) do bindings[action] = key.Name end
    local profile = {
        version = 2,
        flySpeed = flySpeed, flyMode = flyMode, flyBoost = flyBoostMultiplier,
        walkSpeed = walkSpeedValue, walkSpeedEnabled = walkSpeedEnabled,
        hud = hudEnabled,
        keybinds = bindings,
        favorites = {Emote = dumpFavorite("Emote"), Players = modern.favoriteStore.snapshot().Players, Bundle = modern.favoriteStore.snapshot().Bundle, Char = modern.favoriteStore.snapshot().Char},
    }
    local ok, encoded = pcall(function() return HttpService:JSONEncode(profile) end)
    if ok then
        profileInput.Text = encoded
        profileStatus.Text = "Kode siap. Tekan kotak teks, Ctrl+A lalu Ctrl+C; simpan secara manual."
        profileInput:CaptureFocus()
    else
        profileStatus.Text = "Tidak bisa membuat kode profil."
    end
end)
importProfile.Activated:Connect(function()
    if #profileInput.Text > 200000 then
        profileStatus.Text = "Kode profil terlalu panjang."
        return
    end
    local ok, profile = pcall(function() return HttpService:JSONDecode(profileInput.Text) end)
    if not ok or type(profile) ~= "table" or profile.version ~= 2 then
        profileStatus.Text = "Kode JSON tidak cocok (versi profil 2)."
        return
    end
    do
        local value = tonumber(profile.flySpeed)
        if value and value == value and value < math.huge and value > -math.huge then
            flySpeed = math.max(1, value)
        end
    end
    if profile.walkSpeed ~= nil then setWalkSpeedValue(profile.walkSpeed) end
    if type(profile.walkSpeedEnabled) == "boolean" then
        setWalkSpeedEnabled(profile.walkSpeedEnabled)
    end
    flyBoostMultiplier = math.clamp(tonumber(profile.flyBoost) or flyBoostMultiplier, 1, 10)
    flyMode = "Hold"  -- No automatic toggling from imported profiles.
    speedInput.Text = tostring(flySpeed)
    if type(profile.keybinds) == "table" then
        for _, action in ipairs(bindingOrder) do
            local name = profile.keybinds[action]
            if type(name) == "string" then
                local success, key = pcall(function() return Enum.KeyCode[name] end)
                if success and key then keybinds[action] = key end
            end
        end
    end
    -- Normalize imported binds; no two commands should use the same keyboard key.
    local used = {}
    for _, action in ipairs({"Fly", "Panel", "Photo", "Return"}) do
        local value = keybinds[action]
        if used[value] then
            local fallback = {Fly=Enum.KeyCode.LeftShift, Panel=Enum.KeyCode.RightControl,
                Photo=Enum.KeyCode.P, Return=Enum.KeyCode.R}
            value = fallback[action]
            if used[value] then value = Enum.KeyCode.Unknown end
            keybinds[action] = value
        end
        used[value] = true
    end
    flyKey = keybinds.Fly
    suppressedFlyUntilRelease = nil
    cancelBinding()
    if type(profile.favorites) == "table" then
        modern.favoriteStore.merge(profile.favorites)
        modern.favoriteStore.save()
        if updatePlayerList then updatePlayerList() end
    end
    if type(profile.hud) == "boolean" then
        hudEnabled = profile.hud
        toggleHud.Text = hudEnabled and "Aktif" or "Mati"
        toggleHud.BackgroundColor3 = hudEnabled and COLORS.AccentDark or COLORS.Surface2
    end
    renderCatalog()
    if modern.renderBundles then modern.renderBundles() end
    if modern.renderChars then modern.renderChars() end
    refreshVisibility()
    profileStatus.Text = "Profil berhasil diimpor. " .. modern.favoriteStore.message
end)

local function runQuickCommand()
    local input = quickInput.Text:match("^%s*(.-)%s*$")
    local verb, param = input:match("^(%S+)%s*(.-)$")
    verb = (verb or ""):lower()
    if verb == "fly" then
        if isFlying then stopFly() else startFly() end
        quickStatus.Text = "Fly diubah."
    elseif verb == "cam" then
        enterPhoto(); quickStatus.Text = "Cinematic Camera dibuka."
    elseif verb == "return" then
        quickStatus.Text = doReturnTeleport() and "Teleport balik berhasil." or "Belum ada lokasi sebelumnya."
    elseif verb == "hud" then
        hudEnabled = not hudEnabled
        toggleHud.Text = hudEnabled and "Aktif" or "Mati"
        refreshVisibility(); quickStatus.Text = "HUD diubah."
    elseif verb == "tpw" then
        local wanted = param:lower()
        local matched
        for _, point in ipairs(waypoints) do
            if point.name:lower() == wanted then matched = point; break end
        end
        local char = player.Character
        if matched and char then
            if stopCarry then stopCarry() end
            if stopFollow then stopFollow() end
            rememberTeleport()
            char:PivotTo(CFrame.new(matched.position + Vector3.new(0, 3, 0)))
            quickStatus.Text = "Teleport: " .. matched.name
        else
            quickStatus.Text = "Waypoint tidak ditemukan."
        end
    elseif verb == "goto" or verb == "follow" or verb == "carry" then
        local wanted = param:lower():gsub("^@", "")
        local matched
        for _, candidate in ipairs(Players:GetPlayers()) do
            if candidate ~= player and (candidate.Name:lower() == wanted
                or candidate.DisplayName:lower() == wanted) then matched = candidate; break end
        end
        if not matched then quickStatus.Text = "Player tidak ditemukan."; return end
        if verb == "follow" then startFollow(matched)
        elseif verb == "carry" then startCarry(matched)
        else
            local char = player.Character
            local targetChar = matched.Character
            local targetRoot = targetChar and targetChar:FindFirstChild("HumanoidRootPart")
            if not char or not targetRoot then quickStatus.Text = "Target tidak siap."; return end
            if stopCarry then stopCarry() end
            if stopFollow then stopFollow() end
            rememberTeleport()
            char:PivotTo(targetRoot.CFrame * CFrame.new(0, 0, 3))
        end
        quickStatus.Text = "Aksi " .. verb .. " untuk @" .. matched.Name
    else
        quickStatus.Text = "Perintah tidak dikenal. Contoh: fly, goto @username."
    end
end
runQuick.Activated:Connect(runQuickCommand)
quickInput.FocusLost:Connect(function(enterPressed)
    if enterPressed then runQuickCommand() end
end)


end)() -- pengaturan dan quick commands

updateFlyDock = function()
    flyMobileDock.Visible = not introActive and isFlying and UserInputService.TouchEnabled and not photoActive
end

-- Built-in chat commands and shortcut guide
;(function() -- Bantuan, shortcut, dan intro UI; pisah local-register
local help = scroller(pages.Bantuan, UDim2.fromScale(1, 1))
local helpRows = {
    { ";hide", "Sembunyikan panel dan tombol pembukanya." },
    { ";unhide", "Buka kembali panel penuh." },
    { ";help", "Buka panduan ini dari chat." },
    { "Right Ctrl", "Buka panel atau kecilkan ke Dynamic Island." },
    { "Freecam Manual", "Tab Kamera > FREECAM MANUAL (WASD). Jangan tekan Mulai untuk manual: Mulai = efek otomatis." },
    { "Kamera V / T / F", "V pindah Karakter/Freecam. T fokus Pemain/Scene. F tandai lokasi. P buka Freecam Manual." },
    { "☆ Favorit", "Favorit player, emote & bundle Auto Save jika runtime mendukung file lokal; Ekspor/Impor tersedia." },
    { "Walk Speed", "Tab Gerak: masukkan kecepatan jalan/lari lalu ON; OFF mengembalikan kecepatan sebelumnya." },
    { "Walk on Water", "Tab Gerak: ON untuk menapak permukaan air. Nonaktifkan bila tidak diperlukan." },
    { "ESP Player", "Tab ESP: ON/OFF, semua pemain atau pilih satu target, dan 10 varian yang bisa digabung." },
    { "Tab Katalog", "Emote Marketplace dan Animation Bundle R15. Bundle mengganti animasi gerak; Reset Default mengembalikan animasi awal. Aset tetap berizin." },
    { "Gendong", "Pilih Punggung/Bahu/Depan di tab Pemain. Tanpa animasi khusus; posisi mengikuti target secara lokal." },
    { "Tab Kamera", "Freecam Manual untuk menerbangkan kamera sendiri; Mulai untuk gerakan otomatis. Scroll mouse = zoom." },
    { "Quick Commands", "fly / cam / return / goto @nama / follow @nama / carry @nama / tpw nama." },
}
for index, guide in ipairs(helpRows) do
    local row = listRow(help, 64, index)
    local key = rowText(row, guide[1], 20)
    key.Position = UDim2.fromOffset(11, 6)
    key.Size = UDim2.new(1, -22, 0, 21)
    key.TextColor3 = COLORS.Accent
    local description = label(row, guide[2], 14)
    description.Position = UDim2.fromOffset(11, 27)
    description.Size = UDim2.new(1, -22, 0, 31)
    description.TextWrapped = true
    description.TextTruncate = Enum.TextTruncate.None
    description.TextColor3 = COLORS.Muted
end

local chatCommands = {}

local function addChatCommand(name, alias, action)
    local command = ui("TextChatCommand", nil, {
        Name = name,
        PrimaryAlias = alias,
        AutocompleteVisible = true,
    })
    command.Triggered:Connect(function(origin)
        if origin and origin.UserId == player.UserId then
            action()
        end
    end)
    command.Parent = TextChatService
    table.insert(chatCommands, command)
end

addChatCommand("FajarHide", ";hide", function()
    exitPhoto()
    hidePanel()
end)
addChatCommand("FajarUnhide", ";unhide", function()
    exitPhoto()
    showPanel(true)
end)
addChatCommand("FajarHelp", ";help", function()
    exitPhoto()
    selectTab("Bantuan")
    showPanel(true)
end)

-- SINGLE KEYBOARD INPUT ROUTER (V9). Semua shortcut dicek dari sini saja.
keyboardBeganConnection = UserInputService.InputBegan:Connect(function(input, processed)
    if input.UserInputType ~= Enum.UserInputType.Keyboard then return end
    local key = input.KeyCode
    if key == Enum.KeyCode.Unknown then return end

    -- Saat memilih keybind, JANGAN jalankan perintah apa pun pada tombol yang dipilih.
    if isBinding then
        if UserInputService:GetFocusedTextBox() then return end
        -- WASD dipakai untuk gerakan; tidak boleh merangkap shortcut Fly.
        if activeBinding == "Fly" and (
            key == Enum.KeyCode.W or key == Enum.KeyCode.A
            or key == Enum.KeyCode.S or key == Enum.KeyCode.D
        ) then
            if bindButton then bindButton.Text = "Pilih selain WASD" end
            return
        end
        -- Jika ada bentrok (misal R = Return), alihkan aksi lama ke tombol fungsi.
        -- JANGAN pindahkan Return ke LeftShift karena Shift biasa dipakai sprint.
        for action, assignedKey in pairs(keybinds) do
            if action ~= activeBinding and assignedKey == key then
                local replacement = Enum.KeyCode.Unknown
                for _, candidate in ipairs({Enum.KeyCode.F8, Enum.KeyCode.F7, Enum.KeyCode.F6}) do
                    local taken = candidate == key
                    for otherAction, otherKey in pairs(keybinds) do
                        if otherAction ~= action and otherKey == candidate then
                            taken = true
                        end
                    end
                    if not taken then
                        replacement = candidate
                        break
                    end
                end
                keybinds[action] = replacement
                break
            end
        end
        keybinds[activeBinding] = key
        flyKey = keybinds.Fly
        suppressedFlyUntilRelease = key -- perlu dilepas dulu sebelum bisa menyalakan Fly
        flyKeyboardHeld = false
        heldFlyKey = nil
        cancelBinding()
        return
    end

    if UserInputService:GetFocusedTextBox() then return end
    if key == suppressedFlyUntilRelease then return end

    -- Fly harus diprioritaskan; satu tombol tidak boleh melakukan TP/Photo/Panel.
    -- Q/R bisa dipakai sebagai Fly meskipun game juga menggunakan key itu.
    if not photoActive and key == keybinds.Fly then
        if not flyKeyboardHeld and not isFlying then
            flyKeyboardHeld = true
            heldFlyKey = key
            startFly()
            if not isFlying then
                flyKeyboardHeld = false
                heldFlyKey = nil
            end
        end
        return
    end

    if processed then return end
    if not photoActive and key == keybinds.Photo then
        if cameraOptions.startManualFreecam then cameraOptions.startManualFreecam() else enterPhoto() end
    elseif not photoActive and key == keybinds.Return and doReturnTeleport then
        doReturnTeleport()
    elseif key == keybinds.Panel then
        if photoActive and photoCleanMode then
            if restorePhotoUi then restorePhotoUi() end
        elseif photoActive then
            exitPhoto()
        elseif panelEnabled and not isMinimized then
            cancelBinding()
            isMinimized = true
            refreshVisibility()
        else
            showPanel(true)
        end
    end
end)

keyboardEndedConnection = UserInputService.InputEnded:Connect(function(input)
    if input.UserInputType ~= Enum.UserInputType.Keyboard then return end
    if input.KeyCode == suppressedFlyUntilRelease then
        suppressedFlyUntilRelease = nil
        return
    end
    if flyKeyboardHeld and input.KeyCode == heldFlyKey then
        flyKeyboardHeld = false
        heldFlyKey = nil
        stopFly()
    end
end)

focusLostConnection = UserInputService.WindowFocusReleased:Connect(function()
    flyKeyboardHeld = false
    heldFlyKey = nil
    if isFlying then stopFly() end
end)

-- Opening: animated title over a full-screen black layer.
local openingGui = ui("ScreenGui", playerGui, {
    Name = "FajarOpening",
    ResetOnSpawn = false,
    DisplayOrder = 100,
    ScreenInsets = Enum.ScreenInsets.None,
    ClipToDeviceSafeArea = false,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
})
local darkness = frame(openingGui, UDim2.fromScale(1, 1), nil, Color3.fromRGB(0, 0, 0))
darkness.Active = true
local introTitle = label(darkness, "Panel Fajar", 48, true)
introTitle.Font = Enum.Font.BuilderSansExtraBold
introTitle.AnchorPoint = Vector2.new(0.5, 0.5)
introTitle.Position = UDim2.new(0.5, 0, 0.5, 12)
introTitle.Size = UDim2.new(1, -40, 0, 67)
introTitle.TextXAlignment = Enum.TextXAlignment.Center
introTitle.TextTransparency = 1

local underline = frame(darkness, UDim2.fromOffset(0, 3), UDim2.new(0.5, 0, 0.5, 37), COLORS.Accent)
underline.AnchorPoint = Vector2.new(0.5, 0)
round(underline, 1)

local skip = button(darkness, "Lewati", UDim2.fromOffset(90, 44), COLORS.Surface)
skip.AnchorPoint = Vector2.new(0.5, 1)
skip.Position = UDim2.new(0.5, 0, 1, -46)

local openingTweens = {}
local finishingIntro = false
local function tweenOpening(target, duration, goal)
    local tween = TweenService:Create(target, TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), goal)
    table.insert(openingTweens, tween)
    tween:Play()
    return tween
end

local function endOpening()
    if finishingIntro then
        return
    end
    finishingIntro = true
    for _, tween in ipairs(openingTweens) do
        tween:Cancel()
    end
    skip.Visible = false

    task.spawn(function()
        tweenOpening(underline, 0.18, { BackgroundTransparency = 1 })
        tweenOpening(introTitle, 0.20, {
            TextTransparency = 1,
            Position = UDim2.new(0.5, 0, 0.5, -9),
        }).Completed:Wait()
        introActive = false
        refreshVisibility()
        tweenOpening(darkness, 0.46, { BackgroundTransparency = 1 }).Completed:Wait()
        openingGui:Destroy()
    end)
end

skip.Activated:Connect(endOpening)
task.delay(0.08, function()
    if not finishingIntro then
        tweenOpening(introTitle, 0.44, {
            TextTransparency = 0,
            Position = UDim2.fromScale(0.5, 0.5),
        })
        tweenOpening(underline, 0.50, { Size = UDim2.fromOffset(70, 3) })
    end
end)
task.delay(1.12, endOpening)

screen.Destroying:Connect(function()
    if panelRegistry.__PanelFajarV9 == sessionHandle then
        panelRegistry.__PanelFajarV9 = nil
    end
    if keyboardBeganConnection then keyboardBeganConnection:Disconnect() end
    if keyboardEndedConnection then keyboardEndedConnection:Disconnect() end
    if focusLostConnection then focusLostConnection:Disconnect() end
    exitPhoto()
    stopFly()
    if stopWalkSpeed then stopWalkSpeed() end
    if stopWalkOnWater then stopWalkOnWater() end
    if cleanupESP then cleanupESP() end
    if stopCarry then stopCarry() end
    if stopEmotePlayback then stopEmotePlayback() end
    if stopFollow then stopFollow() end
    refreshNoclip()
    for _, command in ipairs(chatCommands) do
        command:Destroy()
    end
end)

selectTab("Home")
refreshVisibility()

end)() -- Bantuan, shortcut, dan intro UI




