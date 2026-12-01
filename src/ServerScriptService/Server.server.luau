local services = {}
for _, module in script.Parent.Services:GetChildren() do
	services[module.Name] = require(module)
end
for _, service in services do
	if service.Init then service.Init(services) end
end
for _, service in services do
	if service.Start then task.spawn(service.Start) end
end
