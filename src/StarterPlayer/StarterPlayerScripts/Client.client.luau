local controllers = {}
for _, module in script.Parent:WaitForChild("Controllers"):GetChildren() do
	controllers[module.Name] = require(module)
end
for _, controller in controllers do
	if controller.Init then controller.Init(controllers) end
end
for _, controller in controllers do
	if controller.Start then task.spawn(controller.Start) end
end
