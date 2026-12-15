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

local strings = require "cc.strings"
local completion = require "cc.completion"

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

rednet.open("top")
term.setTextColour(colors.green)

local function startup()
    term.clear()
    term.setCursorPos(1,1)
    print("Welcome to the FORTUNE-9 OS")
    print("         Courtesy of the Company")
    print()

    local day = os.date("%A")--this returns the weekday, ex. Monday, Tuesday, Wednesday
    print("Happy "..day.."!")
    print()
    print("Type \"Help\" for a list of commands.")
    print()
    print()
    print()
    print()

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

local function replaceString(str, deliminator)
    local strList = strings.split(str, deliminator)
    
    local completeString = ""
    for i,v in pairs(strList) do
        completeString = completeString + v
    end
    return completeString
end

local function travel(textInput)
    textInput = replaceString(textInput," ")
    
    local coordinateList = strings.split(textInput,",")
    if #coordinateList < 2 then
        print("Error: Please input an x and z coordinate ex: 'x,z'")
    elseif #coordinateList > 2 then
        print("Error: Y coordinates not accepted, only x and z coordinates, please use 2 numbers ex 'x,z'")
    end

    rednet.broadcast(coordinateList[1]..","..coordinateList[2],"travel")--signal to flight computer
    print("Coordinates accepted. Routing request transmitted.")
end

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

local function main()
    while true do
        local possibleCommands = {
            "help",
            "other",
            "travel"
        }

        local commandInput = read(nil, nil, function(text) return completion.choice(text,possibleCommands) end)
        commandInput = commandInput:lower()
        local commandTable = strings.split(commandInput," ")


        if commandTable[1] == "help" then
            help()
        elseif commandTable[1] == "other" then
        
        elseif commandTable[1] == "travel" then
            if #commandTable > 2 then
                travel(commandTable[2]..commandTable[3])
            else
                travel(commandTable[2])
            end
        else
            print("\""..commandTable[1].."\" is not a registered command. Please try again.")
        end
    end
end
startup()
main()