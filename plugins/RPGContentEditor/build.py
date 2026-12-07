import os, sys, html
SRC = sys.argv[1]
mode = sys.argv[2]  # rbxmx | payload
out = sys.argv[3]

def collect(d):
    items = []
    for name in sorted(os.listdir(d)):
        p = os.path.join(d, name)
        if os.path.isdir(p):
            items.append(("Folder", name, None, collect(p)))
        elif name.endswith(".luau") and not name.startswith("init."):
            items.append(("ModuleScript", name[:-5], open(p).read(), []))
    return items

root_src = open(os.path.join(SRC, "init.server.luau")).read()
tree = ("Script", "RPGContentEditor", root_src, collect(SRC))

if mode == "rbxmx":
    ref = [0]
    def item(node):
        cls, name, src, kids = node
        r = "RBX%d" % ref[0]; ref[0] += 1
        s = '<Item class="%s" referent="%s"><Properties><string name="Name">%s</string>' % (cls, r, html.escape(name))
        if src is not None:
            assert "]]>" not in src
            s += '<ProtectedString name="Source"><![CDATA[%s]]></ProtectedString>' % src
        s += '</Properties>' + "".join(item(k) for k in kids) + '</Item>'
        return s
    open(out, "w").write('<roblox xmlns:xmime="http://www.w3.org/2005/05/xmlmime" version="4">' + item(tree) + '</roblox>')
else:
    lines = ['local root = Instance.new("Folder") root.Name = "_CETest"']
    def emit(node, parent):
        cls, name, src, kids = node
        var = "n%d" % len(lines)
        c = "Folder" if cls == "Script" else cls
        lines.append('local %s = Instance.new("%s") %s.Name = "%s"' % (var, c, var, name))
        if src is not None and cls != "Script":
            lines.append('%s.Source = [==[%s]==]' % (var, src))
        lines.append('%s.Parent = %s' % (var, parent))
        for k in kids: emit(k, var)
    emit(tree, "root")
    lines.append('local old = game.ServerStorage:FindFirstChild("_CETest") if old then old:Destroy() end')
    lines.append('root.Parent = game.ServerStorage')
    lines.append('local res = {} for _, m in root:GetDescendants() do if m:IsA("ModuleScript") then local ok, e = pcall(require, m) table.insert(res, m.Name .. ": " .. (ok and "ok" or tostring(e))) end end')
    lines.append('return table.concat(res, "\\n")')
    open(out, "w").write("\n".join(lines))
print(os.path.getsize(out))
