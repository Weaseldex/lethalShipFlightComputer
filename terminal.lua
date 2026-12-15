--[[Terminal:

Commands:

help
other
bestiary
sigurd
moons
store
storage
eject
view monitor
switch playername
transmit message
scan

]]

-- see if the file exists
local function file_exists(file)
  local f = io.open(file, "rb")
  if f then f:close() end
  return f ~= nil
end

-- get all lines from a file, returns an empty 
-- list/table if the file does not exist
local function lines_from(file)
  if not file_exists(file) then return {} end
  local lines = {}
  for line in io.lines(file) do 
    lines[#lines + 1] = line
  end
  return lines
end

-- loads config to list
local file = 'config.lua'
local lines = lines_from(file)

--[[

]]

monitor.setTextColour(colors.green)

local function startup()
    term.clear()
    term.setCursorPos(1,1)
    print("Welcome to the FORTUNE-9 OS")
    print("         Courtesy of the Company")
    print()

    local day = os.date("%A")--this returns the weekday, ex. Monday, Tuesday, Wednesday
    print("Happy "..day.."!")
end

local function help()
    print(">MOONS")
    print("To see the list of moons the autopilot can route to.")
    print()
    print(">STORE")
    print("To see the company store's selection of useful items.")
    print()
    print(">BESTIARY")
    print("To see the list of wildlife on record.")
    print()
    print(">STORAGE")
    print("To access objects placed into storage.")
    print()
    print(">OTHER")
    print("To see the list of other commands")
    print()
    print()
end

startup()
