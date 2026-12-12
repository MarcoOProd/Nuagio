--!strict
-- Nuagio : sons et musique (côté joueur), avec boutons pour couper.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local Sfx = {}

local sounds: { [string]: Sound } = {}
local music: Sound? = nil
local sfxOn = true
local musicOn = true

local folder = Instance.new("Folder")
folder.Name = "NuagioSons"
folder.Parent = SoundService

for name, id in Config.SOUNDS :: { [string]: string } do
	if id ~= "" then
		local sound = Instance.new("Sound")
		sound.Name = name
		sound.SoundId = id
		sound.Volume = Config.SOUND_VOLUME
		sound.Parent = folder
		sounds[name] = sound
	end
end

if Config.MUSIC ~= "" then
	local m = Instance.new("Sound")
	m.Name = "Musique"
	m.SoundId = Config.MUSIC
	m.Looped = true
	m.Volume = Config.MUSIC_VOLUME
	m.Parent = folder
	music = m
end

function Sfx.play(name: string)
	if not sfxOn then
		return
	end
	local sound = sounds[name]
	if sound then
		-- PlayLocalSound permet de rejouer le même son plusieurs fois en même temps.
		SoundService:PlayLocalSound(sound)
	end
end

function Sfx.setEnabled(effects: boolean, musicEnabled: boolean)
	sfxOn = effects
	musicOn = musicEnabled
	local m = music
	if m then
		if musicOn and not m.IsPlaying then
			m:Play()
		elseif not musicOn and m.IsPlaying then
			m:Stop()
		end
	end
end

function Sfx.effectsOn(): boolean
	return sfxOn
end

function Sfx.musicOn(): boolean
	return musicOn
end

function Sfx.hasMusic(): boolean
	return music ~= nil
end

return Sfx
