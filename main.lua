
--this program serves as the main flight computer for the ship

--current function are to facilitate launch, land, traversal, and maintaining position
--we need the ability to turn.
--[[
current blocks assumed connected: gyroscope (detect orientation), 4 redstone links for thruster dir, 1 redstone link for thruster throttle, 2 redstone link for launch and land commands, a monitor
and a wireless modem]]

--declare and connect to all peripherals:
--peripheral locations will be stored in a config file.

-- http://lua-users.org/wiki/FileInputOutput

local strings = require "cc.strings"
local matrix = require "matrix"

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
line1:navtable -- positioning and we can work out the orientation of the ship through vector math
line2:redstone_relay0 -- X vector controls
line3:redstone_relay1 -- Z vector controls, also contains launch on the top
line4:redstone_relay2 -- docking connector controls and throttle
line5:redstone_relay3 -- land (redstone) launch (emerald)
line6:monitor -- display coordinate data, planet data?, forward radar
line7:accumulator_0
line8:accumulator_1
line9:redstone_relay4 -- rotation handling
line10: accumulator_2
]]

local nav = peripheral.wrap(lines[1])
local X_Relay = peripheral.wrap(lines[2])
local Z_Relay = peripheral.wrap(lines[3])
local dockingThrust_relay = peripheral.wrap(lines[4])
local launchRelay = peripheral.wrap(lines[5])
local monitor = peripheral.wrap(lines[6])
local accumulator0 = peripheral.wrap(lines[7])
local accumulator1 = peripheral.wrap(lines[8])
local rotation_relay = peripheral.wrap(lines[9])
local accumulator2 = peripheral.wrap(lines[10])


monitor.setTextColour(colors.green)
rednet.open("top")--open communion with rednet

local function setThrottle(throttle)
    dockingThrust_relay.setAnalogOutput("bottom",throttle)
end

local function setDocked(docked)
    if docked then
        dockingThrust_relay.setAnalogOutput("back",15)
    else
        dockingThrust_relay.setAnalogOutput("back",0)
    end
end

local function getCharge()
    return (accumulator0.getPercent() + accumulator1.getPercent() + accumulator2.getPercent()) /3
end


--redstone relay mapping to vector control functions section

local sideMapper = {
    ["+x"] = "left",
    ["-x"] = "back",
    ["+z"] = "right",
    ["-z"] = "back",
    ["+y"] = "bottom",
    ["-y"] = "right"
}


--[[
    Ships orientation:
    Front (+Z): flight computers side
    Back (-Z): Doors side
    Left (-X): left side with ladder side
    Right (+X) side with terminal 
]]

local function setXThrust(thrustValue) -- i realize this name is ambiguous, this configures the orientation that the thrusters face. This is relative to the ships orientation.
    thrustValue = math.max(-15, math.min(15, thrustValue))

    if thrustValue > 0 then --This tests if thrustValue is a negative number, for example if the computer wants to use a negative x vector offset.
        X_Relay.setAnalogOutput(sideMapper["-x"],0)
        X_Relay.setAnalogOutput(sideMapper["+x"],math.ceil(thrustValue))
    elseif thrustValue == 0 then
        X_Relay.setAnalogOutput(sideMapper["+x"],0)
        X_Relay.setAnalogOutput(sideMapper["-x"],0)
    else
        X_Relay.setAnalogOutput(sideMapper["+x"],0)
        X_Relay.setAnalogOutput(sideMapper["-x"],math.ceil(math.abs(thrustValue)))
    end
end



local function setZThrust(thrustValue) -- i realize this name is ambiguous, this configures the orientation that the thrusters face. This is relative to the ships orientation.
    thrustValue = math.max(-15, math.min(15, thrustValue))

    if thrustValue > 0 then --This tests if thrustValue is a negative number, for example if the computer wants to use a negative x vector offset.
        Z_Relay.setAnalogOutput(sideMapper["+z"],math.ceil(thrustValue))
        Z_Relay.setAnalogOutput(sideMapper["-z"], 0)
    elseif thrustValue == 0 then
        Z_Relay.setAnalogOutput(sideMapper["+z"], 0)
        Z_Relay.setAnalogOutput(sideMapper["-z"],0)
    else--negative case
        Z_Relay.setAnalogOutput(sideMapper["-z"], math.ceil(math.abs(thrustValue)))
        Z_Relay.setAnalogOutput(sideMapper["+z"],0)
    end

end

local function setRotationThrust(thrust)
    thrust = math.max(-15, math.min(15, thrust))
    

    rotation_relay.setAnalogOutput(sideMapper["+y"], math.max(0, math.ceil(thrust)))
    rotation_relay.setAnalogOutput(sideMapper["-y"], math.max(0, math.ceil(-thrust)))
end

--nav functions

local function getPosition()
    return vector.new(nav.getBlockPos().x,nav.getBlockPos().y,nav.getBlockPos().z)
end

local function getOrientation() --returns the ships orientation vectors
    local navTablePosition = getPosition()
    local computerPos = vector.new(gps.locate())
    XLookVector = navTablePosition - computerPos
    XLookVector.y = 0

    XLookVector = XLookVector:normalize()
    return XLookVector, vector.new(0,1,0), XLookVector:cross(vector.new(0,1,0)) * -1--assumes the ship is not literally perfectly facing the sky. y is always assumed directly up due to gyro.
end

local function updateLine(text,yPos)
    monitor.setCursorPos(1,yPos)

    monitor.clearLine()
    monitor.write(text)
end

--commands section
local currentCommand = "land"
local commandVersion = 1



local function hover(myVersion)
    local targetY = 250
    local hoverOutput = 13
    local kp = 0.15 -- altitude error gain
    local kv = 2 --vertical speed correction gain
    local maxDesiredVelocity = 3 --max Desired Velocity

    local currentTime = os.epoch("utc")
    local pastTime = currentTime
    

    local yawGain = 0.5       -- increase if braking is too weak
    local yawDeadband = 0.2   -- lower for a tighter stop

    local pos = getPosition()
    local lastY = pos.y

    local _, _, lookVector = getOrientation()
    local lastYaw = math.deg(math.atan2(lookVector.x, lookVector.z))

    setRotationThrust(0)

    while commandVersion == myVersion do
        
        sleep(0.2)
        pastTime = currentTime
        currentTime = os.epoch("utc")
        local dt = (currentTime-pastTime)/1000


        local currentY = getPosition().y
        local verticalVelocity = (currentY - lastY) / dt
        lastY = currentY

        local desiredVelocity = math.max(
            -maxDesiredVelocity,
            math.min(maxDesiredVelocity, kp * (targetY - currentY))
        )

        local output = hoverOutput + kv * (desiredVelocity - verticalVelocity)

        output = math.max(0, math.min(15, math.floor(output + 0.5)))
        
        setThrottle(output)

        local _, _, currentLook = getOrientation()
        local currentYaw = math.deg(math.atan2(currentLook.x, currentLook.z))
        local deltaYaw = (currentYaw - lastYaw + 180) % 360 - 180
        lastYaw = currentYaw

        local yawRate = deltaYaw / dt
        local rotationThrust = 0

        if math.abs(yawRate) > yawDeadband then
            rotationThrust = yawRate * yawGain

            -- Ensure a small nonzero rate still produces analog thrust.
            if math.abs(rotationThrust) < 1 then
                rotationThrust = yawRate > 0 and 1 or -1
            end
        end

        rotationThrust = math.max(-15, math.min(15, rotationThrust))
        setRotationThrust(math.ceil(rotationThrust))
    end

    setThrottle(0)
    setRotationThrust(0)
end

local function launch(myVersion)
    setDocked(false)
    setXThrust(0)
    setZThrust(5)
    setThrottle(15)
    while commandVersion == myVersion do
        sleep(0.2)
        if getPosition().y > 160 then
            setZThrust(0)
            currentCommand = "hover"
            return hover(myVersion)
        end
    end
end

local function land(myVersion)
    setDocked(true)
    setXThrust(0)
    setZThrust(-8)
    setThrottle(10)
    local currentPos = getPosition()
    local previousPos = vector.new(0,0,0)

    while commandVersion == myVersion do
        sleep(2)
        currentPos = getPosition()
        if (currentPos - previousPos):length() < 2 then
            setThrottle(0)
            return
        end
        previousPos = currentPos
    end
end

local function parseCoordinates(rawCoordinates)
    local parts = strings.split(rawCoordinates, ",")

    local x = tonumber(parts[1])
    local z = tonumber(parts[2])

    if not x or not z then
        return nil, "Expected coordinates in the form x,z"
    end

    return vector.new(x, 0, z)
end


globalDestinationCoordinates = vector.new(0,0,0)
local function travel(rawCoordinates, myVersion)
    local staticDestinationCoordinates, err = parseCoordinates(rawCoordinates)
    if not staticDestinationCoordinates then
        print(err)
        return
    end

    -- Tune these for your ship and the units used by getPosition().
    local samplePeriod = 0.2       -- seconds; matches sleep() below
    local cruiseSpeed = 50          -- blocks per second
    local velocityGain = 1         -- thrust per (block/second) of velocity error
    local maxThrust = 15
    local stopDistance = 5
    local slowdownRange = 200       -- begin reducing speed inside this range

    local function clamp(value, limit)
        return math.max(-limit, math.min(limit, value))
    end

    local function toShipCoordinates(v, inverseBasis)
        local result = inverseBasis:mul(matrix{
            {v.x},
            {v.y},
            {v.z}
        })
        result = strings.split(result:tostring(), "\n")
        return vector.new(
            tonumber(result[1]),
            tonumber(result[2]),
            tonumber(result[3])
        )
    end


    local previousPosition = getPosition()
    previousPosition.y = 0

    parallel.waitForAny(
        function()
            hover(myVersion)
        end,
        function()
            while commandVersion == myVersion do
                sleep(samplePeriod)

                local rightVector, upVector, lookVector = getOrientation()
                lookVector.y = 0
                lookVector = lookVector:normalize()

                local shipBasis = matrix{
                    {rightVector.x, upVector.x, lookVector.x},
                    {rightVector.y, upVector.y, lookVector.y},
                    {rightVector.z, upVector.z, lookVector.z}
                }
                local shipBasisInverse = shipBasis:invert()

                globalDestinationCoordinates =
                    staticDestinationCoordinates + (lookVector * -100)

                local shipPos = getPosition()
                shipPos.y = 0

                -- Estimate world-space velocity from successive position samples.
                local worldVelocity =
                    (shipPos - previousPosition) / samplePeriod
                previousPosition = shipPos

                local transportOffset =
                    globalDestinationCoordinates - shipPos
                local distanceToDest = transportOffset:length()

                -- Direction toward the destination, expressed in ship-local axes.
                local localDirection =
                    toShipCoordinates(transportOffset, shipBasisInverse)
                    / distanceToDest

                -- Estimate velocity in ship-local axes too.
                local localVelocity =
                    toShipCoordinates(worldVelocity, shipBasisInverse)

                -- Keep cruise speed, tapering it near the destination to reduce
                -- overshoot. Remove this taper if you want a constant setpoint
                -- all the way to the stop threshold.
                local desiredSpeed = cruiseSpeed
                if distanceToDest < stopDistance + slowdownRange then
                    desiredSpeed = cruiseSpeed
                        * (distanceToDest - stopDistance) / slowdownRange
                end

                local desiredVelocity = localDirection * desiredSpeed
                local velocityError = desiredVelocity - localVelocity

                setXThrust(-1*clamp(velocityError.x * velocityGain, maxThrust))
                setZThrust(-1*clamp(velocityError.z * velocityGain, maxThrust))

            end
        end
    )

    return hover(myVersion)
end

--assume start of main loop as landed

local function listener()
    while true do
        local event, sender, message, protocol = os.pullEvent()

        
        if event == "rednet_message" then
            if protocol == "travel" then
                currentCommand = "travel "..message
                commandVersion = commandVersion + 1

            end


        elseif event == "redstone" then
            if launchRelay.getAnalogInput("back") == 15 and currentCommand ~= "launch" then
                currentCommand = "launch"
                commandVersion = commandVersion + 1
            elseif launchRelay.getAnalogInput("front") == 15 and currentCommand ~= "land" then--get the correct side for this
                currentCommand = "land"
                commandVersion = commandVersion + 1
            end
        end

    end
end

local function runFlightCommand(command, myVersion)
    if command == "launch" then
        launch(myVersion)
    elseif command == "land" then
        land(myVersion)
    elseif command == "hover" then
        hover(myVersion)
    elseif strings.split(command," ")[1] == "travel" then
        travel(strings.split(command," ")[2], myVersion)
    end
end

local function flightcomputer()
    local handledVersion = 0

    while true do
        if commandVersion ~= handledVersion then
            handledVersion = commandVersion
            local myVersion = handledVersion
            local command = currentCommand

            -- The command task ends when it finishes, or when a newer
            -- command arrives. waitForAny then returns to this supervisor.
            parallel.waitForAny(
                function()
                    runFlightCommand(command, myVersion)
                end,
                function()
                    while commandVersion == myVersion do
                        sleep(0.1)
                    end
                end
            )
        else
            sleep(0.1)
        end
    end
end

local function updateLoop()
    while true do
        local shipPos = getPosition()
        if currentCommand == "land" then
            updateLine("Landing",1)
        elseif currentCommand == "launch" then
            updateLine("Launching",1)
        elseif strings.split(currentCommand," ")[1] == "travel" then
            updateLine("Travel: "..math.floor(globalDestinationCoordinates.x)..", "..math.floor(globalDestinationCoordinates.z),1)
        elseif currentCommand == "hover" then
            updateLine("Orbit: "..math.floor(shipPos.x)..", "..math.floor(shipPos.z),1)
        end
        batt = math.floor(getCharge()*10)/10
        updateLine("FUEL: "..batt.."%",3)

        updateLine("At: "..math.floor(shipPos.x)..", "..math.floor(shipPos.z),5)
        sleep(0.1)
    end
end

parallel.waitForAll(listener, flightcomputer,updateLoop)