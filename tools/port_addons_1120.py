import sys as _sys, os as _os
_sys.path.insert(0, _os.path.dirname(_os.path.abspath(__file__)))
#!/usr/bin/env python3
"""
Lexer-aware transpiler that converts ForeverGo's 4 bundled WoW addons (Lua 5.1+ / 16001/11402)
into Lua 5.0-compatible addons (`## Interface: 11200`) under `app/src/main/assets/wow/addons_1120/`.

Handles:
- `local a, b = ...` at file top -> `local a, b = "<AddonName>", (ForeverGoUI or {})`
- Keeps `...` in `function(..., x)` / `function(...)` parameter lists (required by Lua 5.0 to create `arg`)
  and rewrites `...` inside function bodies to `unpack(arg or {})`
- `#expr` -> `_fg_len(expr)`
- `a % b` -> `math.mod(a, b)`
- `0x...` hex numeric literals -> decimal (Lua 5.0 does not support hex literals)
- `expr:method(...)` -> `string.<method>(expr, ...)` for string methods (`gmatch` -> `string.gfind`)
  since WoW 1.12.1 disables string metatable `__index` overrides
- Rewrites `.toc` Interface to `11200` and inserts `Compat1120.lua` right after `Settings.lua` in `ForeverGo.toc`
"""
import os
import re
import shutil

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "app", "src", "main", "assets", "wow", "addons")
DST = os.path.join(ROOT, "app", "src", "main", "assets", "wow", "addons_1120")
ADDONS = ["ForeverGo", "ForeverGo_Touch", "ForeverGo_Controller", "ForeverGo_Fishing"]
STRING_METHODS = {
    "find", "gsub", "sub", "lower", "upper", "match", "gmatch", "gfind",
    "len", "byte", "rep", "format", "trim", "split", "reverse",
}
LUA_KEYWORDS = {
    "and", "break", "do", "else", "elseif", "end", "false", "for", "function",
    "goto", "if", "in", "local", "nil", "not", "or", "repeat", "return",
    "then", "true", "until", "while",
}


def tokenize(code):
    """Yields (kind, text) where kind is 'str', 'cmt', 'id', 'num', 'op', 'ws'."""
    i = 0
    n = len(code)
    while i < n:
        c = code[i]
        # Whitespace
        if c in " \t\r\n":
            j = i + 1
            while j < n and code[j] in " \t\r\n":
                j += 1
            yield ("ws", code[i:j])
            i = j
            continue
        # Comments
        if c == "-" and i + 1 < n and code[i + 1] == "-":
            if i + 2 < n and code[i + 2] == "[":
                m = re.match(r"\[(=*)\[", code[i + 2:])
                if m:
                    close = "]" + m.group(1) + "]"
                    k = code.find(close, i + 2 + len(m.group(0)))
                    j = n if k == -1 else k + len(close)
                    yield ("cmt", code[i:j])
                    i = j
                    continue
            k = code.find("\n", i + 2)
            j = n if k == -1 else k
            yield ("cmt", code[i:j])
            i = j
            continue
        # Long strings
        if c == "[":
            m = re.match(r"\[(=*)\[", code[i:])
            if m:
                close = "]" + m.group(1) + "]"
                k = code.find(close, i + len(m.group(0)))
                j = n if k == -1 else k + len(close)
                yield ("str", code[i:j])
                i = j
                continue
        # Quoted strings
        if c in ("'", '"'):
            j = i + 1
            while j < n:
                if code[j] == "\\":
                    j += 2
                    continue
                if code[j] == c:
                    j += 1
                    break
                j += 1
            yield ("str", code[i:j])
            i = j
            continue
        # Identifiers / keywords
        if c.isalpha() or c == "_":
            j = i + 1
            while j < n and (code[j].isalnum() or code[j] == "_"):
                j += 1
            yield ("id", code[i:j])
            i = j
            continue
        # Numbers
        if c.isdigit():
            j = i + 1
            if code[i:i + 2].lower() == "0x":
                j = i + 2
                while j < n and code[j] in "0123456789abcdefABCDEF":
                    j += 1
            else:
                while j < n and (code[j].isdigit() or code[j] in ".eE"):
                    if code[j] in "eE" and j + 1 < n and code[j + 1] in "+-":
                        j += 2
                    else:
                        j += 1
            yield ("num", code[i:j])
            i = j
            continue
        # Multi-char operators
        if code[i:i + 3] == "...":
            yield ("op", "...")
            i += 3
            continue
        if code[i:i + 2] in ("..", "==", "~=", "<=", ">="):
            yield ("op", code[i:i + 2])
            i += 2
            continue
        yield ("op", c)
        i += 1


def prev_non_ws(tokens, idx):
    j = idx - 1
    while j >= 0 and tokens[j][0] in ("ws", "cmt"):
        j -= 1
    return j


def next_non_ws(tokens, idx):
    j = idx + 1
    while j < len(tokens) and tokens[j][0] in ("ws", "cmt"):
        j += 1
    return j


def read_postfix_expr_end(tokens, start):
    """Starting at start (first token after `#`), returns inclusive end index of simple postfix expr."""
    n = len(tokens)
    j = start
    if j >= n:
        return start - 1
    if tokens[j][1] == "(":
        depth = 0
        while j < n:
            if tokens[j][1] == "(":
                depth += 1
            elif tokens[j][1] == ")":
                depth -= 1
                if depth == 0:
                    break
            j += 1
    elif tokens[j][0] in ("id", "str", "num"):
        pass
    else:
        return start - 1
    # Extend across `.id`, `[expr]`, `(args)`, `:id(args)`
    while True:
        k = next_non_ws(tokens, j)
        if k >= n:
            break
        t = tokens[k][1]
        if t == "." and next_non_ws(tokens, k) < n and tokens[next_non_ws(tokens, k)][0] == "id":
            j = next_non_ws(tokens, k)
        elif t == ":" and next_non_ws(tokens, k) < n and tokens[next_non_ws(tokens, k)][0] == "id":
            m = next_non_ws(tokens, k)
            p = next_non_ws(tokens, m)
            if p < n and tokens[p][1] == "(":
                depth = 0
                j = p
                while j < n:
                    if tokens[j][1] == "(": depth += 1
                    elif tokens[j][1] == ")":
                        depth -= 1
                        if depth == 0: break
                    j += 1
            else:
                break
        elif t in ("[", "("):
            close = "]" if t == "[" else ")"
            depth = 0
            j = k
            while j < n:
                if tokens[j][1] == t: depth += 1
                elif tokens[j][1] == close:
                    depth -= 1
                    if depth == 0: break
                j += 1
        else:
            break
    return j


def read_operand_back(tokens, idx):
    """Returns inclusive start index of simple operand ending at idx (for `lhs % rhs`)."""
    j = idx
    if j < 0:
        return idx
    if tokens[j][1] in (")", "]"):
        open_c = "(" if tokens[j][1] == ")" else "["
        close_c = tokens[j][1]
        depth = 0
        while j >= 0:
            if tokens[j][1] == close_c: depth += 1
            elif tokens[j][1] == open_c:
                depth -= 1
                if depth == 0: break
            j -= 1
        p = prev_non_ws(tokens, j)
        if p >= 0 and tokens[p][0] == "id":
            return read_operand_back(tokens, p)
        return j
    while j >= 0:
        p = prev_non_ws(tokens, j)
        if p >= 0 and tokens[p][1] in (".", ":"):
            p2 = prev_non_ws(tokens, p)
            if p2 >= 0 and tokens[p2][0] == "id":
                j = p2
                continue
        break
    return j


def read_receiver_start(tokens, colon_idx):
    """Returns inclusive start index of the postfix expression ending just before `:` at colon_idx."""
    j = prev_non_ws(tokens, colon_idx)
    if j < 0:
        return colon_idx
    while True:
        k, t = tokens[j]
        if t in (")", "]"):
            open_c = "(" if t == ")" else "["
            close_c = t
            depth = 0
            while j >= 0:
                if tokens[j][1] == close_c:
                    depth += 1
                elif tokens[j][1] == open_c:
                    depth -= 1
                    if depth == 0:
                        break
                j -= 1
            if j < 0:
                return 0
            p = prev_non_ws(tokens, j)
            if p >= 0 and tokens[p][0] == "id" and tokens[p][1] not in LUA_KEYWORDS:
                j = p
                continue
            return j
        elif k == "id":
            if t in LUA_KEYWORDS:
                return next_non_ws(tokens, j)
            p = prev_non_ws(tokens, j)
            if p >= 0 and tokens[p][1] in (".", ":"):
                p2 = prev_non_ws(tokens, p)
                if p2 >= 0 and (tokens[p2][0] in ("id", "str") or tokens[p2][1] in (")", "]")):
                    if tokens[p2][0] == "id" and tokens[p2][1] in LUA_KEYWORDS:
                        return j
                    j = p2
                    continue
            return j
        elif k == "str":
            return j
        else:
            return next_non_ws(tokens, j)


def rewrite_string_methods(tokens):
    """Rewrites `expr:strMethod(args)` -> `string.<method>(expr, args)` (handles nesting and chains)."""
    i = 0
    while i < len(tokens):
        k, t = tokens[i]
        if k == "op" and t == ":":
            m = next_non_ws(tokens, i)
            if m < len(tokens) and tokens[m][0] == "id" and tokens[m][1] in STRING_METHODS:
                lp = next_non_ws(tokens, m)
                if lp < len(tokens) and tokens[lp][1] == "(":
                    # Find matching `)`
                    depth = 0
                    rp = lp
                    while rp < len(tokens):
                        if tokens[rp][1] == "(":
                            depth += 1
                        elif tokens[rp][1] == ")":
                            depth -= 1
                            if depth == 0:
                                break
                        rp += 1
                    if rp < len(tokens):
                        method = tokens[m][1]
                        if method == "gmatch":
                            method = "gfind"
                        r_start = read_receiver_start(tokens, i)
                        r_end = prev_non_ws(tokens, i)
                        if r_start <= r_end:
                            recv_toks = rewrite_string_methods(list(tokens[r_start:r_end + 1]))
                            arg_toks = rewrite_string_methods(list(tokens[lp + 1:rp]))
                            has_args = any(tk not in ("ws", "cmt") for tk, _ in arg_toks)
                            replacement = [("id", "string"), ("op", "."), ("id", method), ("op", "(")]
                            replacement.extend(recv_toks)
                            if has_args:
                                replacement.extend([("op", ","), ("ws", " ")])
                                replacement.extend(arg_toks)
                            replacement.append(("op", ")"))
                            tokens[r_start:rp + 1] = replacement
                            i = r_start + len(replacement)
                            continue
        i += 1
    return tokens


def transpile_lua(code, addon_name):
    # 1. File-level `local a, b = ...` (always the WoW addon namespace header)
    code = re.sub(
        r"^(\s*local\s+([A-Za-z_]\w*)\s*,\s*([A-Za-z_]\w*)\s*=\s*)\.\.\.",
        lambda m: f'{m.group(1)}"{addon_name}", (ForeverGoUI or {{}})',
        code,
        count=1,
        flags=re.M,
    )
    # 2. Rewrite `local _ = ...` if any
    code = re.sub(
        r"^(\s*local\s+([A-Za-z_]\w*)\s*=\s*)\.\.\.",
        lambda m: f'{m.group(1)}"{addon_name}"',
        code,
        count=1,
        flags=re.M,
    )

    tokens = list(tokenize(code))

    # 3. Replace `#expr` -> `_fg_len(expr)` (outside comments/strings)
    # Do in passes from right to left so nested `#` works.
    hash_positions = [i for i, (k, t) in enumerate(tokens) if k == "op" and t == "#"]
    for i in reversed(hash_positions):
        s = next_non_ws(tokens, i)
        if s >= len(tokens):
            continue
        e = read_postfix_expr_end(tokens, s)
        if e < s:
            continue
        tokens[i] = ("op", "_fg_len(")
        tokens.insert(e + 1, ("op", ")"))

    # 4. Re-tokenize after `#` rewrite so `_fg_len(...)` parses as normal id + parens.
    tokens = list(tokenize("".join(t for _, t in tokens)))
    mod_positions = [i for i, (k, t) in enumerate(tokens) if k == "op" and t == "%"]
    for i in reversed(mod_positions):
        l_end = prev_non_ws(tokens, i)
        r_start = next_non_ws(tokens, i)
        if l_end < 0 or r_start >= len(tokens):
            continue
        l_start = read_operand_back(tokens, l_end)
        r_end = read_postfix_expr_end(tokens, r_start)
        if r_end < r_start:
            continue
        lhs = "".join(t for _, t in tokens[l_start:l_end + 1])
        rhs = "".join(t for _, t in tokens[r_start:r_end + 1])
        tokens[l_start:r_end + 1] = [("op", f"math.mod({lhs}, {rhs})")]

    # 5. Re-tokenize and rewrite string method calls (`expr:find(...)` -> `string.find(expr, ...)`).
    tokens = list(tokenize("".join(t for _, t in tokens)))
    tokens = rewrite_string_methods(tokens)

    # 5b. Convert Lua 5.1+ hex numeric literals (`0x44`, `0x47`) to decimal for Lua 5.0.
    tokens = [
        ("num", str(int(t, 16))) if k == "num" and (t.startswith("0x") or t.startswith("0X")) else (k, t)
        for k, t in tokens
    ]

    # 6. Keep `...` inside `function(...)` parameter lists (Lua 5.0 ONLY creates `arg` when `...` is kept!),
    #    and rewrite `...` inside function bodies to `unpack(arg or {})`.
    out = []
    i = 0
    while i < len(tokens):
        k, t = tokens[i]
        if k == "id" and t == "function":
            # Emit everything up through the matching `)` of the parameter list verbatim.
            out.append(t)
            i += 1
            while i < len(tokens) and tokens[i][1] != "(":
                out.append(tokens[i][1])
                i += 1
            if i < len(tokens) and tokens[i][1] == "(":
                depth = 0
                while i < len(tokens):
                    out.append(tokens[i][1])
                    if tokens[i][1] == "(":
                        depth += 1
                    elif tokens[i][1] == ")":
                        depth -= 1
                        if depth == 0:
                            i += 1
                            break
                    i += 1
            continue
        elif k == "op" and t == "...":
            out.append("unpack(arg or {})")
        else:
            out.append(t)
        i += 1

    text = "".join(out)
    # 7. Clean `{ unpack(arg or {}) }` -> `(arg or {})`.
    text = text.replace("{ unpack(arg or {}) }", "(arg or {})")
    text = text.replace("{unpack(arg or {})}", "(arg or {})")
    # 8. WoW 1.12.1 rejects `SetPoint(..., nil, ...)` in Line.lua; anchor to WorldFrame instead.
    text = text.replace(
        'line:SetPoint("BOTTOMLEFT", nil, "BOTTOMLEFT", 0, 0)',
        'line:SetPoint("BOTTOMLEFT", WorldFrame or UIParent, "BOTTOMLEFT", 0, 0)',
    )
    text = text.replace(
        'line:SetPoint("BOTTOMRIGHT", nil, "BOTTOMRIGHT", 0, 0)',
        'line:SetPoint("BOTTOMRIGHT", WorldFrame or UIParent, "BOTTOMRIGHT", 0, 0)',
    )
    # 9. In Core.lua on 1.12.1, log mode addon load status and retry once on PLAYER_LOGIN if ADDON_LOADED missed it.
    if addon_name == "ForeverGo" and "local loadedAddon" in text and "loadMode(bootKind())" in text:
        text = text.replace(
            'if not (ok and loaded) then return ns.Print(string.format(("%s did not load: %s"), loadedAddon, tostring(ok and reason or loaded))) end',
            'if not (ok and loaded) then return ns.Print(string.format(("%s did not load: %s"), loadedAddon, tostring(ok and reason or loaded))) end\n\tns.Print("loaded " .. loadedAddon)',
        )
        text = text.replace(
            'ns.Listen("PLAYER_LOGIN", function()',
            'ns.Listen("PLAYER_LOGIN", function()\n\tif not loadedAddon then\n\t\tloadMode(bootKind())\n\t\tif ns.db then ns.Fire("FWT_READY") end\n\tend',
            1,
        )
    # 10. In Wheel.lua on 1.12.1, guarantee `button.icon` exists, wrap XML regions via _fg_wrap_region,
    #     and give classic ring/selected textures when SetAtlas returns false.
    if addon_name == "ForeverGo_Touch" and "function Slot.SkinAction(button)" in text:
        text = text.replace(
            's.icon = icon or owner:CreateTexture(nil, "ARTWORK")',
            's.icon = (_fg_wrap_region and icon) and _fg_wrap_region(icon) or icon or owner:CreateTexture(nil, "ARTWORK")',
            1,
        )
        text = text.replace(
            'local icon = button.icon',
            'local icon = button.icon or button:CreateTexture(nil, "ARTWORK"); if _fg_wrap_region then _fg_wrap_region(icon) end; button.icon = icon',
            1,
        )
        text = text.replace(
            'if hotkey then',
            'if hotkey and _fg_wrap_region then _fg_wrap_region(hotkey) end\n\tif hotkey then',
            1,
        )
        text = text.replace(
            'if count then',
            'if count and _fg_wrap_region then _fg_wrap_region(count) end\n\tif count then',
            1,
        )
        text = text.replace(
            'if button.Flash then',
            'if button.Flash and _fg_wrap_region then _fg_wrap_region(button.Flash) end\n\tif button.Flash then',
            1,
        )
        text = text.replace(
            '\t\ts.shadow:Hide()\n\t\ts.border:SetAtlas(OLD_RING)\n\t\ts.selected:SetAtlas("talents-node-circle-red")',
            '\t\ts.shadow:SetTexture([[Interface\\AddOns\\ForeverGo\\Art\\slot_shadow]])\n\t\ts.border:SetTexture([[Interface\\AddOns\\ForeverGo\\Art\\slot_ring]])\n\t\ts.selected:SetTexture([[Interface\\AddOns\\ForeverGo\\Art\\slot_ring_selected]])\n\t\thang(s, s.shadow, box, -SHADOW_OUT)',
            1,
        )
        text = text.replace(
            'if not Slot.Native() or s.square and not squareNative then return end',
            'if not Slot.Native() then\n\t\ts.border:SetTexture(s.down and [[Interface\\AddOns\\ForeverGo\\Art\\slot_ring_pressed]] or [[Interface\\AddOns\\ForeverGo\\Art\\slot_ring]])\n\t\treturn\n\tend\n\tif s.square and not squareNative then return end',
            1,
        )
        text = text.replace(
            'icon:SetTexCoord(0, 1, 0, 1)',
            'icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)',
            1,
        )
        # Replace black square backdrop and square page dots with circular slot_disc.tga (no MaskTexture in 1.12.1)
        text = text.replace(
            's.backdrop:SetColorTexture(0, 0, 0, 1)',
            's.backdrop:SetTexture([[Interface\\AddOns\\ForeverGo\\Art\\slot_disc]]); s.backdrop:SetVertexColor(0, 0, 0, 0.72)',
            1,
        )
        text = text.replace(
            'dot.pip:SetColorTexture(color[1], color[2], color[3], 1)',
            'dot.pip:SetTexture([[Interface\\AddOns\\ForeverGo\\Art\\slot_disc]]); dot.pip:SetVertexColor(color[1], color[2], color[3], 1)',
            1,
        )
        text = text.replace(
            'dot.ring:SetColorTexture(1, 1, 1, 1)',
            'dot.ring:SetTexture([[Interface\\AddOns\\ForeverGo\\Art\\slot_disc]]); dot.ring:SetVertexColor(1, 1, 1, 1)',
            1,
        )
        text = text.replace(
            'if region then region:SetAlpha(0) end',
            'if region then if _fg_wrap_region then _fg_wrap_region(region) end; if region.SetAlpha then region:SetAlpha(0) elseif region.Hide then region:Hide() end end',
            1,
        )
        # On 1.12.1, SecureHandlerStateTemplate snippets are no-ops: bind empty wheel slots directly to active action bar slots
        # so existing spells show up on the 1-5-7 wheel with real icons, cooldowns, and one-tap casting.
        old_showset = '''local function showSet()
\tlocal ap, own = Wheel.Ap(), Wheel.Own()
\tfor i, button in ipairs(buttons) do
\t\tlocal slot = ap and (ap - 1) * BAR_SIZE + i
\t\tlocal entry = own and Wheel.Entry(ap, i) or not own and slot and HasAction(slot) and { kind = "action", id = slot } or nil
\t\tns.Slotless.Show(button, entry)
\tend
end'''
        new_showset = '''local function showSet()
\tlocal ap, own = Wheel.Ap() or 1, Wheel.Own()
\tfor i, button in ipairs(buttons) do
\t\tlocal slot = (ap - 1) * BAR_SIZE + i
\t\tlocal entry = own and Wheel.Entry(ap, i) or nil
\t\tif not entry and slot and HasAction and HasAction(slot) then entry = { kind = "action", id = slot } end
\t\tif entry and entry.kind == "action" and entry.id then
\t\t\tbutton:SetAttribute("type", "action")
\t\t\tbutton:SetAttribute("action", entry.id)
\t\telseif entry then
\t\t\tlocal attrs = ns.Slotless.Attributes(entry)
\t\t\tfor _, key in ipairs(KEYS) do button:SetAttribute(key, attrs[key]) end
\t\telse
\t\t\tbutton:SetAttribute("type", nil)
\t\t\tbutton:SetAttribute("action", nil)
\t\tend
\t\tns.Slotless.Show(button, entry)
\t\tif entry and entry.kind == "action" and entry.id and GetActionTexture and button.icon then
\t\t\tlocal tex = GetActionTexture(entry.id)
\t\t\tif tex then
\t\t\t\tif _fg_set_round_icon then _fg_set_round_icon(button.icon, tex) else button.icon:SetTexture(tex); button.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
\t\t\t\tbutton:SetAlpha(1)
\t\t\tend
\t\tend
\tend
end'''
        if old_showset in text:
            text = text.replace(old_showset, new_showset, 1)
        old_w_init = '''local function migrate() ns.AfterCombat("wheel:migrate", Wheel.Migrate) end
ns.Listen("PLAYER_ENTERING_WORLD", migrate)
-- Until it has run: the bars load after the first world entry on some logins. On a vehicle bar its slots change too.
ns.Listen("ACTIONBAR_SLOT_CHANGED", function()
\tif ns.char and not sets().migrated and not InCombatLockdown() then Wheel.Migrate() end
\tif not Wheel.Own() then showSet() end
end)'''
        new_w_init = '''local function migrate()
\tns.AfterCombat("wheel:migrate", function()
\t\tWheel.Migrate()
\t\tshowSet()
\t\tpaintAll()
\tend)
end
ns.Listen("PLAYER_ENTERING_WORLD", migrate)
ns.Listen("ACTIONBAR_PAGE_CHANGED", function() showSet(); paintAll() end)
ns.Listen("UPDATE_BONUS_ACTIONBAR", function() showSet(); paintAll() end)
-- Refresh wheel icons unconditionally on 1.12.1 (Wheel.Own() is always true without SecureHandlerStateTemplate).
ns.Listen("ACTIONBAR_SLOT_CHANGED", function()
\tif ns.char and not sets().migrated and not InCombatLockdown() then Wheel.Migrate() end
\tshowSet()
\tpaintAll()
end)'''
        if old_w_init in text:
            text = text.replace(old_w_init, new_w_init, 1)
        text = text.replace(
            '\tsyncDrivers()\n\tpaintAll()',
            '\tsyncDrivers()\n\tshowSet()\n\tpaintAll()',
            1,
        )
        old_dot = 'dot:SetAttribute("_onclick", Wheel.DOT_SNIPPET)'
        new_dot = (
            'dot:SetAttribute("_onclick", Wheel.DOT_SNIPPET)\n'
            '\tdot:SetScript("OnClick", function(self)\n'
            '\t\tlocal p = self and self.GetID and self:GetID() or 1\n'
            '\t\tif Wheel.SelectPage then Wheel.SelectPage(p) end\n'
            '\tend)'
        )
        if old_dot in text:
            text = text.replace(old_dot, new_dot, 1)
        old_reapply = 'local function reapply()\n\theader:Execute(Wheel.PAGE_SNIPPET)\n\tshowSet()\nend'
        new_reapply = (
            'local function _fg_apply_page_1120(p)\n'
            '\tlocal page = tonumber(p) or tonumber(header:GetAttribute("state-page")) or 1\n'
            '\tlocal ap = Wheel.PageSet(page) or 1\n'
            '\theader:SetAttribute("ap", ap)\n'
            '\theader:SetAttribute("own", (ap <= OWN_SETS) and 1 or 0)\n'
            '\treturn page, ap\n'
            'end\n'
            'local function reapply()\n'
            '\t_fg_apply_page_1120(Wheel.page or 1)\n'
            '\theader:Execute(Wheel.PAGE_SNIPPET)\n'
            '\tshowSet()\n'
            '\tpaintAll()\n'
            'end\n'
            'function Wheel.SelectPage(p)\n'
            '\tlocal n = Wheel.GEO.pages or 1\n'
            '\tp = tonumber(p) or 1\n'
            '\tif p < 1 then p = n elseif p > n then p = 1 end\n'
            '\tlocal last = Wheel.page or 1\n'
            '\tWheel.page = p\n'
            '\theader:SetAttribute("state-page", p)\n'
            '\tpaintDots(p)\n'
            '\treapply()\n'
            '\tif last ~= p then\n'
            '\t\tns.Fire("FWT_PAGE", p)\n'
            '\t\tif ns.HapticTap then ns.HapticTap() end\n'
            '\t\tlocal prev = last == math.mod(p, n) + 1\n'
            '\t\tWheel.Turn((p == math.mod(last, n) + 1 or (p > last and not prev)) and 1 or -1)\n'
            '\tend\n'
            'end\n'
            '-- 1.12.1 real rotation animation (CreateAnimationGroup is a no-op on 1.12.1) + official swipe/drag gesture.\n'
            '(function()\n'
            '\tlocal turnState\n'
            '\tlocal turnFrame = CreateFrame("Frame", nil, header)\n'
            '\tturnFrame:Hide()\n'
            '\tlocal function resetSlots()\n'
            '\t\tfor _, button in ipairs(buttons) do\n'
            '\t\t\tlocal slot = rawget(button, "fwtArc")\n'
            '\t\t\tif slot then\n'
            '\t\t\t\tbutton:ClearAllPoints()\n'
            '\t\t\t\tbutton:SetPoint("CENTER", header, "BOTTOMLEFT", slot.x, slot.y)\n'
            '\t\t\t\tpaint(button)\n'
            '\t\t\tend\n'
            '\t\tend\n'
            '\tend\n'
            '\tturnFrame:SetScript("OnUpdate", function(_, elapsed)\n'
            '\t\tif not turnState then turnFrame:Hide(); return end\n'
            '\t\tturnState.t = turnState.t + (elapsed or 0)\n'
            '\t\tlocal p = turnState.t / turnState.dur\n'
            '\t\tif p >= 1 then\n'
            '\t\t\tturnState = nil\n'
            '\t\t\tturnFrame:Hide()\n'
            '\t\t\tresetSlots()\n'
            '\t\t\treturn\n'
            '\t\tend\n'
            '\t\tlocal ease = 1 - (1 - p) * (1 - p)\n'
            '\t\tlocal degOff = turnState.dir * GEO.turnDeg * (1 - ease)\n'
            '\t\tfor _, button in ipairs(buttons) do\n'
            '\t\t\tlocal slot = rawget(button, "fwtArc")\n'
            '\t\t\tif slot then\n'
            '\t\t\t\tlocal a = math.rad(slot.deg + degOff)\n'
            '\t\t\t\tlocal x = slot.x + slot.r * (math.cos(a) - math.cos(math.rad(slot.deg)))\n'
            '\t\t\t\tlocal y = slot.y - slot.r * (math.sin(a) - math.sin(math.rad(slot.deg)))\n'
            '\t\t\t\tbutton:ClearAllPoints()\n'
            '\t\t\t\tbutton:SetPoint("CENTER", header, "BOTTOMLEFT", x, y)\n'
            '\t\t\t\tif button.fgEntry ~= nil then button:SetAlpha(0.25 + 0.75 * ease) end\n'
            '\t\t\tend\n'
            '\t\tend\n'
            '\tend)\n'
            '\tWheel.Turn = function(dir)\n'
            '\t\tturnState = { dir = dir or 1, t = 0, dur = GEO.turn or 0.10 }\n'
            '\t\tturnFrame:Show()\n'
            '\tend\n'
            '\tlocal function cursorPos()\n'
            '\t\tif not GetCursorPosition then return nil, nil end\n'
            '\t\tlocal x, y = GetCursorPosition()\n'
            '\t\tlocal s = (UIParent and UIParent.GetEffectiveScale and UIParent:GetEffectiveScale()) or 1\n'
            '\t\tif s == 0 then s = 1 end\n'
            '\t\treturn x / s, y / s\n'
            '\tend\n'
            '\tlocal function handleGesture(self, sx, sy)\n'
            '\t\tif GetCursorInfo and GetCursorInfo() then return false end\n'
            '\t\tlocal x, y = cursorPos()\n'
            '\t\tif not (x and sx) then return false end\n'
            '\t\tlocal mx, my = x - sx, y - sy\n'
            '\t\tlocal dist = math.sqrt(mx * mx + my * my)\n'
            '\t\tif dist < ns.Dp(12) then return false end\n'
            '\t\tlocal ax = tonumber(self:GetAttribute("axisX")) or 0\n'
            '\t\tlocal ay = tonumber(self:GetAttribute("axisY")) or 0\n'
            '\t\tlocal along, across = ax * my - ay * mx, ax * mx + ay * my\n'
            '\t\tlocal n = Wheel.GEO.pages or 1\n'
            '\t\tlocal lock = ns.Get("lockButtons") and not editing\n'
            '\t\tlocal requireHold = ns.Get("wheelHoldMove") and not editing\n'
            '\t\tif math.abs(along) * (n > 1 and 1.6 or 1) <= math.abs(across) then\n'
            '\t\t\tif not lock and not requireHold and across > 0 and self.fgEntry ~= nil and not InCombatLockdown() then\n'
            '\t\t\t\tns.Fire("FWT_LIFT", self.fwtIndex)\n'
            '\t\t\t\treturn true\n'
            '\t\t\tend\n'
            '\t\t\treturn false\n'
            '\t\tend\n'
            '\t\tif n < 2 or editing then return false end\n'
            '\t\tlocal page = Wheel.page or 1\n'
            '\t\tlocal nextPage = along > 0 and (math.mod(page, n) + 1) or (math.mod(page + n - 2, n) + 1)\n'
            '\t\tWheel.SelectPage(nextPage)\n'
            '\t\treturn true\n'
            '\tend\n'
            '\tfor _, button in ipairs(buttons) do\n'
            '\t\tbutton:HookScript("OnMouseDown", function(self, btn)\n'
            '\t\t\tif btn == "LeftButton" then\n'
            '\t\t\t\tlocal x, y = cursorPos()\n'
            '\t\t\t\tself.__fg_pressX, self.__fg_pressY, self.__fg_swiped = x, y, false\n'
            '\t\t\tend\n'
            '\t\tend)\n'
            '\t\tbutton:SetScript("OnDragStart", function(self)\n'
            '\t\t\tif self.__fg_pressX and handleGesture(self, self.__fg_pressX, self.__fg_pressY) then\n'
            '\t\t\t\tself.__fg_swiped = true\n'
            '\t\t\tend\n'
            '\t\t\tself.__fg_pressX, self.__fg_pressY = nil, nil\n'
            '\t\tend)\n'
            '\t\tbutton:HookScript("OnMouseUp", function(self, btn)\n'
            '\t\t\tif btn == "LeftButton" and self.__fg_pressX and not self.__fg_swiped then\n'
            '\t\t\t\tif handleGesture(self, self.__fg_pressX, self.__fg_pressY) then\n'
            '\t\t\t\t\tself.__fg_swiped = true\n'
            '\t\t\t\tend\n'
            '\t\t\tend\n'
            '\t\t\tself.__fg_pressX, self.__fg_pressY = nil, nil\n'
            '\t\tend)\n'
            '\t\tbutton:HookScript("PreClick", function(self)\n'
            '\t\t\tif self.__fg_swiped then\n'
            '\t\t\t\tself.__fg_swiped = false\n'
            '\t\t\t\tself.fgDropped = true\n'
            '\t\t\t\tself.__fg_savedType = self:GetAttribute("type")\n'
            '\t\t\t\tself:SetAttribute("type", nil)\n'
            '\t\t\tend\n'
            '\t\tend)\n'
            '\t\tbutton:HookScript("PostClick", function(self)\n'
            '\t\t\tif self.__fg_savedType ~= nil then\n'
            '\t\t\t\tself:SetAttribute("type", self.__fg_savedType)\n'
            '\t\t\t\tself.__fg_savedType = nil\n'
            '\t\t\tend\n'
            '\t\tend)\n'
            '\tend\n'
            '\t-- Keep main button macro synced with target hostility (official CTX_DRIVER/CTX_MACRO: none / harm / help).\n'
            '\tlocal function syncMainMacro()\n'
            '\t\tlocal t = UnitExists and UnitExists("target")\n'
            '\t\tif t and UnitCanAttack and UnitCanAttack("player", "target") then\n'
            '\t\t\tmain:SetAttribute("macrotext", CTX_MACRO.harm)\n'
            '\t\telseif t and UnitIsFriend and UnitIsFriend("player", "target") then\n'
            '\t\t\tmain:SetAttribute("macrotext", CTX_MACRO.help)\n'
            '\t\telse\n'
            '\t\t\tmain:SetAttribute("macrotext", CTX_MACRO.none)\n'
            '\t\tend\n'
            '\tend\n'
            '\tns.Listen("PLAYER_TARGET_CHANGED", syncMainMacro)\n'
            '\tns.Listen("PLAYER_ENTERING_WORLD", syncMainMacro)\n'
            'end)()'
        )
        if old_reapply in text:
            text = text.replace(old_reapply, new_reapply, 1)
        old_tvis = 'RegisterStateDriver(button, "visibility", (Wheel.Shown() and place.visible ~= false) and "show" or "hide")'
        new_tvis = (
            'local _fg_tshow = Wheel.Shown() and place.visible ~= false\n'
            '\tbutton:SetShown(_fg_tshow)\n'
            '\tRegisterStateDriver(button, "visibility", _fg_tshow and "show" or "hide")'
        )
        if old_tvis in text:
            text = text.replace(old_tvis, new_tvis, 1)
        text = text.replace(
            'button.icon:SetTexture(TARGET_FALLBACK[kind] or CLEAR_ICON)',
            'if kind == "enemy" then button.icon:SetTexture([[Interface\\AddOns\\ForeverGo\\Art\\icon_target_enemy]]); button.icon:SetTexCoord(0, 1, 0, 1) elseif kind == "friend" then button.icon:SetTexture([[Interface\\AddOns\\ForeverGo\\Art\\icon_target_friend]]); button.icon:SetTexCoord(0, 1, 0, 1) elseif kind == "clear" then button.icon:SetTexture([[Interface\\AddOns\\ForeverGo\\Art\\icon_clear]]); button.icon:SetTexCoord(0, 1, 0, 1) else button.icon:SetTexture(TARGET_FALLBACK[kind] or CLEAR_ICON) end',
            1,
        )
        text = text.replace(
            'main.icon = Slot.Skin(main).icon\nWheel.main = main',
            'main.icon = Slot.Skin(main).icon\nif _fg_set_round_icon then _fg_set_round_icon(main.icon, [[Interface\\Icons\\Ability_SteelMelee]]) end\nWheel.main = main',
            1,
        )
        text = text.replace(
            '\tfor p, dot in ipairs(dots) do RegisterStateDriver(dot, "visibility", (geo.pages > 1 and p <= geo.pages) and "show" or "hide") end',
            '\tfor p, dot in ipairs(dots) do RegisterStateDriver(dot, "visibility", (geo.pages > 1 and p <= geo.pages) and "show" or "hide") end\n\tfor _, kind in ipairs({ "enemy", "friend", "clear" }) do\n\t\tlocal tb, tp = targets[kind], ns.Place("target:" .. kind)\n\t\tif tb then\n\t\t\ttb:SetFrameStrata("MEDIUM"); tb:SetFrameLevel(header:GetFrameLevel() + 6)\n\t\t\tif tb.EnableMouse then tb:EnableMouse(true) end\n\t\t\ttb:SetAttribute("type", "macro")\n\t\t\ttb:SetAttribute("macrotext", TARGET_MACRO[kind])\n\t\t\tif tp then applyTarget(tb, tp, "target:" .. kind) end\n\t\t\ttb:SetShown(wheelOn() and (not tp or tp.visible ~= false))\n\t\tend\n\tend',
            1,
        )
        old_entry_show = (
            '\t\tlocal entry = own and Wheel.Entry(ap, i) or nil\n'
            '\t\tif not entry and slot and HasAction and HasAction(slot) then entry = { kind = "action", id = slot } end'
        )
        new_entry_show = (
            '\t\tlocal entry = own and Wheel.Entry(ap, i) or nil\n'
            '\t\tif entry and entry.kind == "action" and entry.id and HasAction and not HasAction(entry.id) then entry = nil end\n'
            '\t\tif not entry and slot and HasAction and HasAction(slot) then entry = { kind = "action", id = slot } end'
        )
        if old_entry_show in text:
            text = text.replace(old_entry_show, new_entry_show, 1)
    # 10a2. In Slotless.lua on 1.12.1, handle kind=="action" cursor drags and drop directly into real WoW action bar slots via PlaceAction().
    if addon_name == "ForeverGo_Touch" and "function S.FromCursor()" in text:
        text = text.replace(
            '\tif kind == "mount" then return mountEntry(a) end\nend',
            '\tif kind == "mount" then return mountEntry(a) end\n\tif kind == "action" and a then return { kind = "action", id = a } end\nend',
            1,
        )
        old_recv = (
            'local function receive(button)\n'
            '\tlocal book = ns.Book and ns.Book.DragEntry and ns.Book.DragEntry()\n'
            '\tlocal entry = GetCursorInfo() and (book and S.FromBook(book) or S.FromCursor())\n'
            '\tif not entry then return false end\n'
            '\tif InCombatLockdown() then return UIErrorsFrame:AddMessage(ERR_NOT_IN_COMBAT or "", 1, 0.1, 0.1) end\n'
            '\n'
            '\tClearCursor()\n'
            '\tif button.fgOnSet then button.fgOnSet(button, entry) else S.Set(button, entry) end\n'
            '\n'
            '\treturn true\n'
            'end'
        )
        new_recv = (
            'local function receive(button)\n'
            '\tlocal ckind, csrc = GetCursorInfo and GetCursorInfo()\n'
            '\tlocal book = ns.Book and ns.Book.DragEntry and ns.Book.DragEntry()\n'
            '\tlocal entry = ckind and (book and S.FromBook(book) or S.FromCursor())\n'
            '\tif not entry and not ckind then return false end\n'
            '\tif InCombatLockdown() then return UIErrorsFrame:AddMessage(ERR_NOT_IN_COMBAT or "", 1, 0.1, 0.1) end\n'
            '\tif button.fwtIndex and PlaceAction and ns.Wheel then\n'
            '\t\tlocal ap = ns.Wheel.Ap() or (ns.Wheel.PageSet and ns.Wheel.PageSet(ns.Wheel.page or 1)) or 1\n'
            '\t\tlocal actionSlot = (ap - 1) * 12 + button.fwtIndex\n'
            '\t\tlocal ok = pcall(PlaceAction, actionSlot)\n'
            '\t\tif ok and HasAction and HasAction(actionSlot) then\n'
            '\t\t\tif ckind == "action" and csrc and csrc ~= actionSlot and GetCursorInfo and GetCursorInfo() then\n'
            '\t\t\t\tpcall(PlaceAction, csrc)\n'
            '\t\t\tend\n'
            '\t\t\tif ClearCursor then ClearCursor() end\n'
            '\t\t\tif button.fgOnSet then button.fgOnSet(button, { kind = "action", id = actionSlot }) end\n'
            '\t\t\tif ns.Wheel.ShowSet then ns.Wheel.ShowSet() end\n'
            '\t\t\treturn true\n'
            '\t\tend\n'
            '\tend\n'
            '\tif not entry then return false end\n'
            '\tClearCursor()\n'
            '\tif button.fgOnSet then button.fgOnSet(button, entry) else S.Set(button, entry) end\n'
            '\n'
            '\treturn true\n'
            'end'
        )
        if old_recv in text:
            text = text.replace(old_recv, new_recv, 1)
    # 10a. In Context.lua on 1.12.1, show equipped Main Hand / Ranged weapon icon on the main button
    #      (C_Spell.GetSpellTexture(6603) returns nil in 1.12.1, which wiped main.icon to black!).
    if addon_name == "ForeverGo_Touch" and "attackIcon = C_Spell.GetSpellTexture(autoShot() and AUTO_SHOT or AUTO_ATTACK)," in text:
        text = text.replace(
            'attackIcon = C_Spell.GetSpellTexture(autoShot() and AUTO_SHOT or AUTO_ATTACK),',
            'attackIcon = (GetInventoryItemTexture and (GetInventoryItemTexture("player", autoShot() and 18 or 16) or GetInventoryItemTexture("player", 18))) or C_Spell.GetSpellTexture(autoShot() and AUTO_SHOT or AUTO_ATTACK) or [[Interface\\Icons\\Ability_SteelMelee]],',
            1,
        )
        text = text.replace(
            'if not (ok and set == true) then main.icon:SetTexture(row.icon) end',
            'if not (ok and set == true) then\n\t\tif _fg_set_round_icon then _fg_set_round_icon(main.icon, row.icon) else main.icon:SetTexture(row.icon) end\n\tend',
            1,
        )
        text = text.replace(
            'ns.Listen("PLAYER_LEAVE_COMBAT", function() attacking = false; paint() end)',
            'ns.Listen("PLAYER_LEAVE_COMBAT", function() attacking = false; paint() end)\nns.Listen("UNIT_INVENTORY_CHANGED", function(unit) if unit == "player" then paintNext() end end)',
            1,
        )
        # 10a3. On 1.12.1 nothing fires when a corpse or an NPC comes into reach (no soft target, no loot-reach event), so
        #       poll Context.paint at 5 Hz while the wheel's main button is shown, and skip redundant texture/caption writes.
        old_paint = (
            'function paint()\n'
            '\tlocal main = ns.Wheel.main\n'
            '\tlocal quest = Context.QuestStep()\n'
            '\tlocal line = not quest and ns.FishingLine and ns.FishingLine()\n'
            '\tpaintCaption(quest and quest.caption or line and line.caption)\n'
            '\t-- Picking a reward fires no event: look again until the pick is made or the frame closes.\n'
            '\tif quest and quest.pick and not polling then\n'
            '\t\tpolling = true\n'
            '\t\tC_Timer.After(0.5, poll)\n'
            '\tend\n'
            '\tlocal row = quest and { kind = "quest", icon = quest.icon } or line and { kind = "fishing", icon = line.icon } or Context.Resolve(Context.Read())\n'
            '\t-- With Blizzard\'s interact behind the button, the app must not lay the Interact key over it (Beacon bit 19 is "interact").\n'
            '\tif blizzard and row.kind == "interact" then row.kind = "blizzard" end\n'
            '\tlocal ok, set = false, false\n'
            '\tif row.cursorUnit and SetUnitCursorTexture then ok, set = pcall(SetUnitCursorTexture, main.icon, row.cursorUnit, nil, nil, false) end\n'
            '\tif not (ok and set == true) then\n'
            '\t\tif _fg_set_round_icon then _fg_set_round_icon(main.icon, row.icon) else main.icon:SetTexture(row.icon) end\n'
            '\tend\n'
            '\tns.Slot.Flash(main, attacking or autoShot())\n'
            '\tif row.kind == kind then return end\n'
            '\n'
            '\tkind = row.kind\n'
            '\tns.Fire("FWT_CONTEXT", kind)\n'
            'end'
        )
        new_paint = (
            'local lastPaintKey = nil\n'
            'function paint()\n'
            '\tlocal main = ns.Wheel.main\n'
            '\tlocal quest = Context.QuestStep()\n'
            '\tlocal line = not quest and ns.FishingLine and ns.FishingLine()\n'
            '\t-- Picking a reward fires no event: look again until the pick is made or the frame closes.\n'
            '\tif quest and quest.pick and not polling then\n'
            '\t\tpolling = true\n'
            '\t\tC_Timer.After(0.5, poll)\n'
            '\tend\n'
            '\tlocal row = quest and { kind = "quest", icon = quest.icon } or line and { kind = "fishing", icon = line.icon } or Context.Resolve(Context.Read())\n'
            '\t-- With Blizzard\'s interact behind the button, the app must not lay the Interact key over it (Beacon bit 19 is "interact").\n'
            '\tif blizzard and row.kind == "interact" then row.kind = "blizzard" end\n'
            '\tlocal captionText = quest and quest.caption or line and line.caption\n'
            '\tlocal unitName = ""\n'
            '\tif row.cursorUnit and UnitName then\n'
            '\t\tlocal okn, un = pcall(UnitName, "target")\n'
            '\t\tif okn then unitName = tostring(un or "") end\n'
            '\tend\n'
            '\tlocal key = tostring(row.kind) .. "\\n" .. tostring(row.icon) .. "\\n" .. tostring(row.cursorUnit or "") .. "\\n" .. tostring(captionText or "") .. "\\n" .. unitName\n'
            '\tif key ~= lastPaintKey then\n'
            '\t\tlastPaintKey = key\n'
            '\t\tpaintCaption(captionText)\n'
            '\t\tlocal ok, set = false, false\n'
            '\t\tif row.cursorUnit and SetUnitCursorTexture then ok, set = pcall(SetUnitCursorTexture, main.icon, row.cursorUnit, nil, nil, false) end\n'
            '\t\tif not (ok and set == true) then\n'
            '\t\t\tif _fg_set_round_icon then _fg_set_round_icon(main.icon, row.icon) else main.icon:SetTexture(row.icon) end\n'
            '\t\tend\n'
            '\tend\n'
            '\tns.Slot.Flash(main, attacking or autoShot())\n'
            '\tif row.kind == kind then return end\n'
            '\n'
            '\tkind = row.kind\n'
            '\tns.Fire("FWT_CONTEXT", kind)\n'
            'end'
        )
        if old_paint in text:
            text = text.replace(old_paint, new_paint, 1)
        old_inv = 'ns.Listen("UNIT_INVENTORY_CHANGED", function(unit) if unit == "player" then paintNext() end end)'
        new_inv = (
            'ns.Listen("UNIT_INVENTORY_CHANGED", function(unit) if unit == "player" then paintNext() end end)\n'
            '\n'
            '-- 1.12.1 fires no event when a corpse or an NPC comes into reach: sample the Context state while the wheel is up.\n'
            'do\n'
            '\tlocal contextPoller = CreateFrame("Frame")\n'
            '\tlocal contextElapsed = 0\n'
            '\tcontextPoller:SetScript("OnUpdate", function(_, elapsed)\n'
            '\t\tcontextElapsed = contextElapsed + (elapsed or 0)\n'
            '\t\tif contextElapsed < 0.2 then return end\n'
            '\t\tcontextElapsed = 0\n'
            '\t\tlocal w = ns.Wheel\n'
            '\t\tif w and w.main and w.main.IsShown and w.main:IsShown() then paint() end\n'
            '\tend)\n'
            'end'
        )
        if old_inv in text:
            text = text.replace(old_inv, new_inv, 1)
    # 10b. In Buttons.lua on 1.12.1, wire real OnClick handlers because SecureHandler snippets are no-ops.
    if addon_name == "ForeverGo_Touch" and 'local gameMenu = CreateFrame("Button", "ForeverGoGameMenu", UIParent, "SecureHandlerClickTemplate")' in text:
        text = text.replace(
            'gameMenu:HookScript("PostClick", tellCombat)',
            'gameMenu:SetScript("OnClick", function()\n'
            '\tif ToggleGameMenu then ToggleGameMenu()\n'
            '\telseif GameMenuFrame then if GameMenuFrame:IsShown() then HideUIPanel(GameMenuFrame) else ShowUIPanel(GameMenuFrame) end end\n'
            'end)\n'
            'gameMenu:HookScript("PostClick", tellCombat)',
            1,
        )
        text = text.replace(
            'petHold:HookScript("PostClick", function()\n\tns.char.petCollapsed = not petRing:IsShown()\n\tns.Dirty(true)\nend)',
            'petHold:SetScript("OnClick", function()\n'
            '\tif petRing:IsShown() then petRing:Hide() else petRing:Show() end\n'
            '\tns.char.petCollapsed = not petRing:IsShown()\n'
            '\tns.Dirty(true)\n'
            'end)',
            1,
        )
        text = text.replace(
            'local ALL_BAGS_MACRO = "/click " .. ALL_BAGS .. " LeftButton 1"',
            'local ALL_BAGS_MACRO = "/click " .. ALL_BAGS .. " LeftButton 1"\n'
            'bags:SetScript("OnClick", function()\n'
            '\tif IsBagOpen and IsBagOpen(0) and CloseAllBags then pcall(CloseAllBags)\n'
            '\telseif OpenAllBags then pcall(OpenAllBags)\n'
            '\telseif ToggleBackpack then pcall(ToggleBackpack) end\n'
            'end)',
            1,
        )
        old_entry_post = '''\tbutton:HookScript("PostClick", function()
\t\tmirror(false)
\t\tif spec.id == "forevergo" and ns.Hub then ns.Hub.Open() end
\t\tif spec.id == "quickoptions" then ns.BeaconMenu() end
\t\tif spec.id == "fishing" then ns.BeaconFishing() end
\t\tif spec.id == "spellbook" and ns.Book then ns.Book.Open() end
\tend)'''
        new_entry_post = '''\tbutton:SetScript("OnClick", function()
\t\trail:Hide()
\t\tmirror(false)
\t\tlocal id = spec.id
\t\tif id == "forevergo" and ns.Hub then ns.Hub.Open()
\t\telseif id == "quickoptions" then ns.BeaconMenu()
\t\telseif id == "fishing" then ns.BeaconFishing()
\t\telseif id == "spellbook" then
\t\t\tif IsAddOnLoaded and IsAddOnLoaded("ModernSpellBook") and ToggleSpellBook then
\t\t\t\tToggleSpellBook(BOOKTYPE_SPELL or "spell")
\t\t\telseif ns.Book and ns.Book.Open then
\t\t\t\tlocal ok, err = pcall(ns.Book.Open)
\t\t\t\tif not ok and ToggleSpellBook then ToggleSpellBook(BOOKTYPE_SPELL or "spell") end
\t\t\telseif ToggleSpellBook then
\t\t\t\tToggleSpellBook(BOOKTYPE_SPELL or "spell")
\t\t\tend
\t\telseif id == "professions" and ToggleSpellBook then ToggleSpellBook(BOOKTYPE_SPELL or "spell")
\t\telseif id == "character" and ToggleCharacter then ToggleCharacter("PaperDollFrame")
\t\telseif id == "talents" and ToggleTalentFrame then ToggleTalentFrame()
\t\telseif id == "map" and ToggleWorldMap then ToggleWorldMap()
\t\telseif id == "quest" and ToggleQuestLog then ToggleQuestLog()
\t\telseif id == "social" and ToggleFriendsFrame then ToggleFriendsFrame()
\t\telseif id == "gamemenu" then
\t\t\tif ToggleGameMenu then ToggleGameMenu() elseif GameMenuFrame then ShowUIPanel(GameMenuFrame) end
\t\tend
\tend)'''
        if old_entry_post in text:
            text = text.replace(old_entry_post, new_entry_post, 1)
        text = text.replace(
            'if not NO_BINDING[id] then bindSecure(railEntries[id], spec.names, spec.macro) end',
            '-- On 1.12.1 rail buttons call Toggle* directly inside OnClick; clear secure attrs to prevent OPEN->CLOSE double-toggle.\n\t\t\tif railEntries[id] then railEntries[id]:SetAttribute("type", nil); railEntries[id]:SetAttribute("clickbutton", nil); railEntries[id]:SetAttribute("macrotext", nil) end',
            1,
        )
        text = text.replace(
            'bindSecure(bags, _G[ALL_BAGS] and {} or { "MainMenuBarBackpackButton" }, ALL_BAGS_MACRO)',
            '-- Handled directly by bags:SetScript("OnClick") on 1.12.1 to avoid OPEN->CLOSE double-toggle.',
            1,
        )
        text = text.replace(
            'scrim:SetTexCoord(info.rightTexCoord, info.leftTexCoord, row, row)\nend',
            'scrim:SetTexCoord(info.rightTexCoord, info.leftTexCoord, row, row)\nelse\n\tscrim:SetTexture([[Interface\\AddOns\\ForeverGo\\Art\\art_rail_scrim]])\n\tscrim:SetTexCoord(0, 1, 0, 1)\nend',
            1,
        )
        text = text.replace(
            'local LABELS = { map = "World Map", lfg = "Group Finder" }',
            'local LABELS = { forevergo = "触控设置", quickoptions = "快捷选项", fishing = "钓鱼", character = "角色", spellbook = "法术书", professions = "专业技能", talents = "天赋", map = "世界地图", quest = "任务日志", social = "社交", gamemenu = "系统菜单" }',
            1,
        )
        text = text.replace(
            '\t{ id = "talents", frame = "Talents", name = "Talents", icon = [[Interface\\Icons\\Ability_Marksmanship]], names = { "TalentMicroButton" } },\n'
            '\t{ id = "map", frame = "Map", name = "Map", icon = [[Interface\\Icons\\INV_Misc_Map_01]], names = { "WorldMapMicroButton", "MiniMapWorldMapButton", "ForeverGoToggleWorldMap" } },\n'
            '\t{ id = "quest", frame = "Quest", name = "Quest Log", icon = [[Interface\\Icons\\INV_Letter_15]], names = { "QuestLogMicroButton" } },\n'
            '\t{ id = "social", frame = "Social", name = "Social", icon = [[Interface\\Icons\\INV_Misc_GroupLooking]], names = { "SocialsMicroButton", "QuickJoinToastButton", "GuildMicroButton" } },',
            '\t{ id = "talents", frame = "Talents", name = "天赋", icon = [[Interface\\Icons\\INV_Misc_Book_07]], names = { "TalentMicroButton" } },\n'
            '\t{ id = "map", frame = "Map", name = "世界地图", icon = [[Interface\\Icons\\INV_Scroll_03]], names = { "WorldMapMicroButton", "MiniMapWorldMapButton", "ForeverGoToggleWorldMap" } },\n'
            '\t{ id = "quest", frame = "Quest", name = "任务日志", icon = [[Interface\\Icons\\INV_Letter_15]], names = { "QuestLogMicroButton" } },\n'
            '\t{ id = "social", frame = "Social", name = "社交", icon = [[Interface\\Icons\\INV_Letter_05]], names = { "SocialsMicroButton", "QuickJoinToastButton", "GuildMicroButton" } },',
            1,
        )
        text = text.replace(
            '\t{ id = "lfg", frame = "LFG", name = "LFG", icon = [[Interface\\Icons\\INV_Misc_GroupNeedMore]], names = { "LFDMicroButton", "LFGMicroButton" } },',
            '-- LFT & PvP buttons live directly underneath the Minimap (Hud.lua) for 1-tap access.',
            1,
        )
        text = text.replace(
            '\t\tif id == "forevergo" and ns.Hub then ns.Hub.Open()',
            '\t\tif moved then return end\n\t\tif id == "forevergo" and ns.Hub then ns.Hub.Open()',
            1,
        )
        text = text.replace(
            '\t\telseif id == "social" and ToggleFriendsFrame then ToggleFriendsFrame()',
            '\t\telseif id == "social" and ToggleFriendsFrame then ToggleFriendsFrame()\n'
            '\t\telseif id == "lfg" then\n'
            '\t\t\tif LFT_Toggle then pcall(LFT_Toggle)\n'
            '\t\t\telseif _G.DFRLLFTMicroButton and _G.DFRLLFTMicroButton.Click then pcall(_G.DFRLLFTMicroButton.Click, _G.DFRLLFTMicroButton)\n'
            '\t\t\telseif ToggleLFGParentFrame then ToggleLFGParentFrame() end\n'
            '\t\telseif id == "pvp" then\n'
            '\t\t\tif ShowTWBGQueueMenu then pcall(ShowTWBGQueueMenu)\n'
            '\t\t\telseif _G.DFRLPvPMicroButton and _G.DFRLPvPMicroButton.Click then pcall(_G.DFRLPvPMicroButton.Click, _G.DFRLPvPMicroButton)\n'
            '\t\t\telseif ToggleCharacter then ToggleCharacter("HonorFrame") end',
            1,
        )
        text = text.replace(
            '\t\t\tif IsAddOnLoaded and IsAddOnLoaded("ModernSpellBook") and ToggleSpellBook then\n'
            '\t\t\t\tToggleSpellBook(BOOKTYPE_SPELL or "spell")',
            '\t\t\tif IsAddOnLoaded and IsAddOnLoaded("ModernSpellBook") and ToggleSpellBook then\n'
            '\t\t\t\tif ModernSpellBook_DB and ModernSpellBook_DB.lastInitError and DEFAULT_CHAT_FRAME then\n'
            '\t\t\t\t\tDEFAULT_CHAT_FRAME:AddMessage("|cffff4040ModernSpellBook init error:|r " .. tostring(ModernSpellBook_DB.lastInitError))\n'
            '\t\t\t\tend\n'
            '\t\t\t\tif not (ModernSpellBookFrame and ModernSpellBookFrame.searchBar) and SlashCmdList and SlashCmdList["MSB"] then\n'
            '\t\t\t\t\tpcall(SlashCmdList["MSB"], "off")\n'
            '\t\t\t\tend\n'
            '\t\t\t\tToggleSpellBook(BOOKTYPE_SPELL or "spell")',
            1,
        )
        # v25: plain fixed-scale rail entries (no Dock magnification, no slide anchor mutation).
        # On WoW 1.12.1 ScrollFrame does not clip children to its rect, so entries outside the viewport
        # are explicitly Shown/Hidden from pure layout arithmetic (never from GetTop()).
        text = text.replace(
            '''function api.RailScrollTo(y)
\tscroll:SetVerticalScroll(math.max(0, math.min(y, railMax())))
\tpaintBar()
end''',
            '''local updateRailVisibility
function api.RailScrollTo(y)
\tscroll:SetVerticalScroll(math.max(0, math.min(y, railMax())))
\tpaintBar()
\tif updateRailVisibility then updateRailVisibility() end
end''',
            1,
        )
        text = text.replace(
            '''local function placeEntries()
\tlocal step = ns.Dp(RAIL.size + RAIL.gap)
\tfor i, id in ipairs(shownIds) do
\t\tlocal button = railEntries[id]
\t\tbutton:ClearAllPoints()
\t\tbutton:SetPoint("TOPRIGHT", child, "TOPRIGHT", 0, -(lift and lift.id == id and lift.top or (i - 1) * step))
\tend
end''',
            '''local function placeEntries()
\tlocal step = ns.Dp(RAIL.size + RAIL.gap)
\tfor i, id in ipairs(shownIds) do
\t\tlocal button = railEntries[id]
\t\tif button.SetScale then button:SetScale(1) end
\t\tbutton:ClearAllPoints()
\t\tbutton:SetPoint("TOPRIGHT", child, "TOPRIGHT", 0, -(lift and lift.id == id and lift.top or (i - 1) * step))
\tend
\tif updateRailVisibility then updateRailVisibility() end
end

-- WoW 1.12.1 ScrollFrames do not mask their children: show only rows fully inside the scroll view.
updateRailVisibility = function()
\tlocal step = ns.Dp(RAIL.size + RAIL.gap)
\tlocal size = ns.Dp(RAIL.size)
\tlocal sv = scroll:GetVerticalScroll() or 0
\tlocal room = railRoom()
\tfor i, id in ipairs(shownIds) do
\t\tlocal b = railEntries[id]
\t\tif b then
\t\t\tlocal topOff = (i - 1) * step
\t\t\tif lift and lift.id == id then b:Show()
\t\t\telseif topOff >= sv - 1 and (topOff + size) <= (sv + room + 1) then b:Show()
\t\t\telse b:Hide() end
\t\tend
\tend
\tfor id, b in pairs(railEntries) do
\t\tif not indexOf(shownIds, id) then b:Hide() end
\tend
end''',
            1,
        )
        text = text.replace(
            'lift = { id = id, x = x, y = y, from = from, top = top,',
            'lift = { id = id, x = x, y = y, from = from, top = top, t0 = (GetTime and GetTime() or 0),',
            1,
        )
        text = text.replace(
            '''scroll:SetScript("OnUpdate", function(_, elapsed)
\tif InCombatLockdown() then return end

\tlocal down = IsMouseButtonDown and IsMouseButtonDown("LeftButton") and true or false
\tlocal x, y = cursor()
\tif lift then return trackLift(down, x, y, elapsed) end

\tapi.RailTrack(down, scroll:IsMouseOver(), y)
end)''',
            '''-- Touch scrolling on the gaps between buttons: _fg_railDown is bounded by movement activity
-- (clears within 0.35s of finger stillness even if OnMouseUp never arrives), so buttons can never
-- stay disabled. Entry scale and anchors are never animated per frame.
local _fg_railDown, _fg_railMoveT, _fg_railLastY = false, 0, 0
scroll:EnableMouseWheel(true)
scroll:SetScript("OnMouseWheel", function(_, delta)
\tapi.RailScrollTo((scroll:GetVerticalScroll() or 0) - (delta or 0) * ns.Dp(RAIL.size + RAIL.gap))
end)
scroll:SetScript("OnMouseDown", function(_, btn)
\tif btn == "LeftButton" then
\t\t_fg_railDown = true
\t\t_fg_railMoveT = GetTime and GetTime() or 0
\t\t_fg_railLastY = select(2, cursor())
\tend
end)
scroll:SetScript("OnMouseUp", function(_, btn)
\tif btn == "LeftButton" then _fg_railDown = false end
end)
scroll:SetScript("OnUpdate", function(_, elapsed)
\tif InCombatLockdown() or not rail:IsShown() then
\t\tif moved then setEntriesEnabled(true) end
\t\tdrag, moved, _fg_railDown = nil, false, false
\t\treturn
\tend
\tlocal x, y = cursor()
\tlocal now = GetTime and GetTime() or 0
\tif math.abs(y - _fg_railLastY) > 0.5 then _fg_railLastY, _fg_railMoveT = y, now end
\tlocal realDown = IsMouseButtonDown and IsMouseButtonDown("LeftButton") and true or false
\tlocal down = realDown or (_fg_railDown and (now - _fg_railMoveT) < 0.35)
\tif _fg_railDown and not down then _fg_railDown = false end
\tif lift then
\t\tif (now - (lift.t0 or now)) > 4 then endLift(); placeEntries() end
\t\tif lift then trackLift(down, x, y, elapsed) end
\t\treturn
\tend
\tapi.RailTrack(down, scroll:IsMouseOver(), y)
end)''',
            1,
        )
        text = text.replace(
            '''rail:SetScript("OnShow", function()
\tif InCombatLockdown() then return end

\toutside:Show()
\tscrimFrame:Show()
end)''',
            '''rail:SetScript("OnShow", function()
\tdrag, moved, _fg_railDown = nil, false, false
\tsetEntriesEnabled(true)
\tfor _, entry in pairs(railEntries) do
\t\tif entry.SetScale then entry:SetScale(1) end
\t\tentry:SetAlpha(1)
\tend
\tif updateRailVisibility then updateRailVisibility() end
\tif InCombatLockdown() then return end
\toutside:Show()
\tscrimFrame:Show()
end)''',
            1,
        )
        text = text.replace(
            '''rail:SetScript("OnHide", function()
\tendLift()''',
            '''rail:SetScript("OnHide", function()
\tendLift()
\tdrag, moved, _fg_railDown = nil, false, false
\tsetEntriesEnabled(true)''',
            1,
        )
        text = text.replace(
            '\tchild:SetSize(width, _fg_len(shownIds) * step - dp(RAIL.gap))\n',
            '\tchild:SetSize(width, math.max(0, _fg_len(shownIds) * step - dp(RAIL.gap)))\n',
            1,
        )
        text = text.replace(
            '\t\tbutton:SetSize(d, d)\n\t\tbutton:SetFrameLevel(ENTRY_LEVEL)\n',
            '\t\tbutton:SetSize(d, d)\n\t\tbutton:SetScale(1)\n\t\tbutton:SetAlpha(1)\n\t\tbutton:SetFrameLevel(ENTRY_LEVEL)\n',
            1,
        )
        text = text.replace(
            'ns.Element({\n\tid = "pet", name = "Pet",',
            '-- Standalone Pet Attack button matching official site/img/wheel.jpg (three blood claws left of Wheel).\n'
            'do\n'
            '\tlocal paBtn = CreateFrame("Button", "ForeverGoPetAttackBtn", ns.Secure)\n'
            '\tpaBtn.icon = Slot.Skin(paBtn).icon\n'
            '\tif _fg_set_round_icon then _fg_set_round_icon(paBtn.icon, [[Interface\\Icons\\Ability_GhoulFrenzy]]) else paBtn.icon:SetTexture([[Interface\\Icons\\Ability_GhoulFrenzy]]) end\n'
            '\tlocal function placePA(place)\n'
            '\t\tlocal d = ns.Dp(34)\n'
            '\t\tpaBtn:SetSize(d, d)\n'
            '\t\tSlot.Size(paBtn, d, 0)\n'
            '\t\tanchor(paBtn, place)\n'
            '\t\tlocal show = ns.On("petCluster") and place.visible ~= false and UnitExists and UnitExists("pet")\n'
            '\t\tpaBtn:SetShown(not not show)\n'
            '\tend\n'
            '\tpaBtn:SetScript("OnClick", function()\n'
            '\t\tif PetAttack then pcall(PetAttack) end\n'
            '\tend)\n'
            '\tpaBtn:HookScript("OnShow", function() if UnitExists and not UnitExists("pet") then paBtn:Hide() end end)\n'
            '\tns.Listen("UNIT_PET", function() placePA(ns.Place("petAttack") or { point = "BOTTOMRIGHT", x = 236, y = 92, scale = 1, visible = true }) end)\n'
            '\tns.Listen("PLAYER_ENTERING_WORLD", function() placePA(ns.Place("petAttack") or { point = "BOTTOMRIGHT", x = 236, y = 92, scale = 1, visible = true }) end)\n'
            '\tns.Element({\n'
            '\t\tid = "petAttack", name = "Pet attack", frame = paBtn, minScale = 0.6, maxScale = 1.4, apply = placePA,\n'
            '\t\tdefault = { point = "BOTTOMRIGHT", x = 236, y = 92, scale = 1, visible = true },\n'
            '\t})\n'
            'end\n'
            'ns.Element({\n\tid = "pet", name = "Pet",',
            1,
        )
        old_menu_post = '''menu:HookScript("PostClick", function(_, mouse)
\tlocal stray = held
\theld = mouse == "RightButton"
\tif held then return tellCombat() end
\tif stray then return end
\tif wasOpen then return mirror(false) end

\topenRail()
end)'''
        new_menu_post = '''menu:HookScript("PostClick", function(_, mouse)
\tlocal stray = held
\theld = mouse == "RightButton"
\tif held then
\t\trail:Hide(); mirror(false)
\t\tif ToggleGameMenu then ToggleGameMenu() elseif GameMenuFrame then ShowUIPanel(GameMenuFrame) end
\t\treturn tellCombat()
\tend
\tif stray then return end
\tif wasOpen then rail:Hide(); return mirror(false) end

\topenRail()
end)'''
        if old_menu_post in text:
            text = text.replace(old_menu_post, new_menu_post, 1)
        old_pet_upd = '''\tfor i, button in pairs(pet) do
\t\tpcall(button.UpdateButtonState, button)
\t\tlocal name = GetPetActionInfo(i)
\t\tif not Slot.Secret(name) then button:SetAlpha(name ~= nil and 1 or 0) end
\t\tSlot.SetCooldown(button.cooldown, GetPetActionCooldown(i))
\tend'''
        new_pet_upd = '''\tfor i, button in pairs(pet) do
\t\tpcall(button.UpdateButtonState, button)
\t\tlocal bname = button.GetName and button:GetName()
\t\tif bname then
\t\t\tlocal nt2 = _G[bname .. "NormalTexture2"]
\t\t\tif nt2 and nt2.SetAlpha then nt2:SetAlpha(0) end
\t\t\tlocal acable = _G[bname .. "AutoCastable"]
\t\t\tif acable and acable.SetAlpha then acable:SetAlpha(0) end
\t\tend
\t\tlocal name, _, texture, isToken, isActive, autoCastAllowed, autoCastEnabled = GetPetActionInfo(i)
\t\tif isToken and texture and _G[texture] then texture = _G[texture] end
\t\tif texture and button.icon then
\t\t\tif _fg_set_round_icon then _fg_set_round_icon(button.icon, texture) else button.icon:SetTexture(texture); button.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
\t\tend
\t\tlocal _fg_acOn = (autoCastEnabled == 1 or autoCastEnabled == true)
\t\tlocal _fg_actOn = (isActive == 1 or isActive == true)
\t\tif not Slot.Secret(isActive) then Slot.Selected(button, _fg_actOn or _fg_acOn) end
\t\tbutton.__fg_acSpin = _fg_acOn
\t\tif bname then
\t\t\tlocal ac = _G[bname .. "AutoCast"]
\t\t\tif ac then ac:Hide() end
\t\tend
\t\tif not Slot.Secret(name) then button:SetAlpha(texture ~= nil and 1 or 0) end
\t\tSlot.SetCooldown(button.cooldown, GetPetActionCooldown(i))
\tend'''
        if old_pet_upd in text:
            text = text.replace(old_pet_upd, new_pet_upd, 1)
        old_pet_model = 'ns.Listen("UNIT_MODEL_CHANGED", updatePet)'
        new_pet_model = (
            'ns.Listen("UNIT_MODEL_CHANGED", updatePet)\n'
            '-- 1.12.1 crisp circular rotating gold autocast comet ring (replaces broken square white $parentAutoCast model).\n'
            'do\n'
            '\tlocal spinAngle = 0\n'
            '\tlocal spinFrame = CreateFrame("Frame", nil, petRing)\n'
            '\tlocal function ensureSparks(btn)\n'
            '\t\tif btn.__fg_sparks then return btn.__fg_sparks end\n'
            '\t\tlocal t = {}\n'
            '\t\tfor k = 1, 6 do\n'
            '\t\t\tlocal s = btn:CreateTexture(nil, "OVERLAY", nil, 7)\n'
            '\t\t\ts:SetTexture([[Interface\\AddOns\\ForeverGo\\Art\\slot_disc]])\n'
            '\t\t\ts:SetBlendMode("ADD")\n'
            '\t\t\tlocal tail = math.mod(k - 1, 3)\n'
            '\t\t\tlocal sz = 5.2 - tail * 1.1\n'
            '\t\t\ts:SetVertexColor(1, 0.88 - tail * 0.12, 0.30, 1.0 - tail * 0.28)\n'
            '\t\t\ts:SetWidth(sz)\n'
            '\t\t\ts:SetHeight(sz)\n'
            '\t\t\ts:Hide()\n'
            '\t\t\tt[k] = s\n'
            '\t\tend\n'
            '\t\tbtn.__fg_sparks = t\n'
            '\t\treturn t\n'
            '\tend\n'
            '\tspinFrame:SetScript("OnUpdate", function(_, dt)\n'
            '\t\tspinAngle = spinAngle + (dt or 0) * 3.2\n'
            '\t\tfor _, btn in pairs(pet) do\n'
            '\t\t\tif btn and btn.__fg_acSpin and btn:IsShown() then\n'
            '\t\t\t\tlocal sp = ensureSparks(btn)\n'
            '\t\t\t\tlocal r = ((btn.GetWidth and btn:GetWidth()) or 26) * 0.49\n'
            '\t\t\t\tfor k = 1, 6 do\n'
            '\t\t\t\t\tlocal arm = (k <= 3) and 0 or math.pi\n'
            '\t\t\t\t\tlocal tail = math.mod(k - 1, 3)\n'
            '\t\t\t\t\tlocal a = spinAngle + arm - tail * 0.24\n'
            '\t\t\t\t\tlocal s = sp[k]\n'
            '\t\t\t\t\ts:ClearAllPoints()\n'
            '\t\t\t\t\ts:SetPoint("CENTER", btn, "CENTER", r * math.cos(a), r * math.sin(a))\n'
            '\t\t\t\t\ts:Show()\n'
            '\t\t\t\tend\n'
            '\t\t\telseif btn and btn.__fg_sparks then\n'
            '\t\t\t\tfor k = 1, 6 do btn.__fg_sparks[k]:Hide() end\n'
            '\t\t\tend\n'
            '\t\tend\n'
            '\tend)\n'
            'end'
        )
        if old_pet_model in text:
            text = text.replace(old_pet_model, new_pet_model, 1)
        # Position PetRing cleanly to the LEFT of the Minimap (matching home 1.jpg), zero overlap with Minimap or Spellwheel.
        text = text.replace(
            'default = { point = "TOPRIGHT", x = 8, y = 120, scale = 1, visible = true },',
            'default = { point = "TOPRIGHT", x = 148, y = 26, scale = 0.88, visible = true },',
            1,
        )
        # Clip Bags/Cog/Menu/Jump icons to crisp circles on WoW 1.12.1.
        text = text.replace(
            '\tbutton.icon:SetTexture(file)\n\tcrop(button.icon)',
            '\tif _fg_set_round_icon then _fg_set_round_icon(button.icon, file) else button.icon:SetTexture(file); crop(button.icon) end',
            1,
        )
        text = text.replace(
            '\ticon:SetTexture(spec.icon)\n\t-- A white glyph, gold on the black disc.\n\tif spec.glyph then return icon:SetVertexColor(1, 0.82, 0) end\n\tcrop(icon)',
            '\tif spec.glyph then icon:SetTexture(spec.icon); return icon:SetVertexColor(1, 0.82, 0) end\n\tif _fg_set_round_icon then _fg_set_round_icon(icon, spec.icon) else icon:SetTexture(spec.icon); crop(icon) end',
            1,
        )
        # Clip Jump / Chat Bubble key faces and use official-style custom TGA icons generated under ForeverGo\Art\.
        text = text.replace(
            'JUMP = { atlas = "gamepad-ability-icon-jump", texture = [[Interface\\Icons\\Ability_Rogue_Sprint]] },',
            'JUMP = { atlas = "gamepad-ability-icon-jump", texture = [[Interface\\AddOns\\ForeverGo\\Art\\icon_jump]] },',
            1,
        )
        text = text.replace(
            'CHAT = { texture = [[Interface\\ChatFrame\\UI-ChatIcon-Chat-Up]], inset = 0.2 },',
            'CHAT = { texture = [[Interface\\AddOns\\ForeverGo\\Art\\icon_chat]], inset = 0 },',
            1,
        )
        text = text.replace(
            'local MENU_ATLAS, MENU_FILE, MENU_INSET = "questlog-icon-setting", [[Interface\\Icons\\INV_Misc_Gear_01]], 0.2',
            'local MENU_ATLAS, MENU_FILE, MENU_INSET = "questlog-icon-setting", [[Interface\\AddOns\\ForeverGo\\Art\\icon_cog]], 0',
            1,
        )
        text = text.replace(
            'if art.atlas and (hasAtlas(art.atlas) or not art.texture) then icon:SetAtlas(art.atlas) else icon:SetTexture(art.texture) crop(icon) end',
            'if art.atlas and hasAtlas(art.atlas) then icon:SetAtlas(art.atlas) elseif type(art.texture) == "string" and string.find(art.texture, "AddOns\\\\ForeverGo\\\\Art\\\\", 1, true) then icon:SetTexture(art.texture); icon:SetTexCoord(0, 1, 0, 1) elseif _fg_set_round_icon then _fg_set_round_icon(icon, art.texture) else icon:SetTexture(art.texture); crop(icon) end',
            1,
        )
    # 10c. In Hud.lua on 1.12.1, overlay home-1.jpg-style HP/MP % + values on PlayerFrame/TargetFrame/PetFrame,
    #      plus Minimap clock + FPS + player coordinates pills (absent from stock 1.12.1 Blizzard UI).
    if addon_name == "ForeverGo_Touch" and 'local MAIN_BARS = { "MainActionBar",' in text and "_fg_polish_1120" not in text:
        polish = r'''
-- _fg_polish_1120: Bring stock 1.12.1 Player/Target/Pet bars & Minimap closer to official home 1.jpg.
(function()
	local function addBarText(bar, size)
		if not bar or bar._fgTxt then return end
		local pct = bar:CreateFontString(nil, "OVERLAY")
		pct:SetFont(STANDARD_TEXT_FONT or "Fonts\\\\FRIZQT__.TTF", size or 9, "OUTLINE")
		pct:SetPoint("LEFT", bar, "LEFT", 4, 0)
		pct:SetTextColor(1, 1, 1)
		local val = bar:CreateFontString(nil, "OVERLAY")
		val:SetFont(STANDARD_TEXT_FONT or "Fonts\\\\FRIZQT__.TTF", size or 9, "OUTLINE")
		val:SetPoint("RIGHT", bar, "RIGHT", -5, 0)
		val:SetTextColor(1, 1, 1)
		bar._fgTxt = { pct = pct, val = val }
	end
	local function updateUnitBars(unit, hpBar, mpBar, size)
		if not (UnitExists and UnitExists(unit)) then return end
		if hpBar then
			addBarText(hpBar, size)
			local cur, max = UnitHealth(unit) or 0, UnitHealthMax(unit) or 0
			if max > 0 then
				hpBar._fgTxt.pct:SetText(math.floor(cur * 100 / max + 0.5) .. "%")
				hpBar._fgTxt.val:SetText(tostring(cur))
			else
				hpBar._fgTxt.pct:SetText("")
				hpBar._fgTxt.val:SetText("")
			end
		end
		if mpBar then
			addBarText(mpBar, size)
			local cur, max = UnitMana(unit) or 0, UnitManaMax(unit) or 0
			if max > 0 then
				mpBar._fgTxt.pct:SetText(math.floor(cur * 100 / max + 0.5) .. "%")
				mpBar._fgTxt.val:SetText(tostring(cur))
			else
				mpBar._fgTxt.pct:SetText("")
				mpBar._fgTxt.val:SetText("")
			end
		end
	end
	local polishFrame = CreateFrame("Frame", "ForeverGoClassicPolish", UIParent)
	local clockPill, fpsPill, coordPill
	local function makePill(parent, w, h, point, rel, relPoint, x, y)
		local f = CreateFrame("Frame", nil, parent)
		f:SetSize(w, h)
		f:SetPoint(point, rel, relPoint, x, y)
		local bg = f:CreateTexture(nil, "BACKGROUND")
		bg:SetAllPoints()
		bg:SetTexture(0.06, 0.06, 0.08, 0.72)
		local fs = f:CreateFontString(nil, "OVERLAY")
		fs:SetFont(STANDARD_TEXT_FONT or "Fonts\\\\FRIZQT__.TTF", 9, "OUTLINE")
		fs:SetPoint("CENTER", 0, 0)
		fs:SetTextColor(1, 0.90, 0.65)
		f.text = fs
		return f
	end
	local function ensureMinimapPills()
		local mm = _G.Minimap
		if not mm or coordPill then return end
		-- Keep zone title, close X, PetRing (left of minimap), and Spellwheel completely clear:
		-- compact 2-row readout block centered directly beneath the round minimap.
		fpsPill = makePill(mm, 44, 14, "TOPLEFT", mm, "BOTTOMLEFT", -2, -2)
		clockPill = makePill(mm, 38, 14, "TOPRIGHT", mm, "BOTTOMRIGHT", 2, -2)
		coordPill = makePill(mm, 64, 14, "TOP", mm, "BOTTOM", 0, -18)
	end
	local acc, qRefreshed = 0, false
	polishFrame:SetScript("OnUpdate", function(_, dt)
		acc = acc + (dt or 0)
		if acc < 0.25 then return end
		acc = 0
		if not ns.On("hud") then return end
		if not qRefreshed and ns.Quests and ns.Quests.Schedule then
			qRefreshed = true
			ns.Quests.Schedule()
		end
		local _fg_ext_df = (IsAddOnLoaded and (IsAddOnLoaded("DragonflightUI-Reforged") or IsAddOnLoaded("DragonflightReloaded")))
		if _fg_ext_df then
			local _dfHide = {
				"DFRL_MainBar", "DFRL_ActionBar", "DFRL_PetBar", "DFRL_ShapeshiftBar",
				"DFRL_PagingContainer", "DFRL_GryphonContainer", "DFRLMicroMenuContainer",
				"DFRL_NetStatsFrame", "DFRL_LatencyIndicator", "DFRL_XPBar", "DFRL_RepBar",
				"DFRLBagToggleButton",
			}
			for _, _dfn in ipairs(_dfHide) do
				local _df = _G[_dfn]
				if _df then
					if _df.Hide then pcall(_df.Hide, _df) end
					if _df.SetAlpha then pcall(_df.SetAlpha, _df, 0) end
					if _df.EnableMouse then pcall(_df.EnableMouse, _df, false) end
				end
			end
		end
		if _G.Minimap and not _G.ForeverGoMiniMapBar then
			local bar = CreateFrame("Frame", "ForeverGoMiniMapBar", UIParent)
			bar:SetWidth(86); bar:SetHeight(24)
			bar:SetFrameStrata("MEDIUM"); bar:SetFrameLevel(_G.Minimap:GetFrameLevel() + 10)
			bar:SetPoint("TOP", _G.Minimap, "BOTTOM", 0, -2)
			local function mkMiniBtn(name, icon, ox, fn)
				local mb = CreateFrame("Button", name, bar)
				mb:SetWidth(24); mb:SetHeight(24)
				mb:SetPoint("CENTER", bar, "CENTER", ox, 0)
				local mbg = mb:CreateTexture(nil, "BACKGROUND")
				mbg:SetTexture([[Interface\AddOns\ForeverGo\Art\slot_disc]])
				mbg:SetVertexColor(0.08, 0.06, 0.05, 0.92)
				mbg:SetAllPoints(mb)
				local mring = mb:CreateTexture(nil, "OVERLAY")
				mring:SetTexture([[Interface\AddOns\ForeverGo\Art\slot_ring]])
				mring:SetAllPoints(mb)
				local mic = mb:CreateTexture(nil, "ARTWORK")
				mic:SetPoint("TOPLEFT", mb, "TOPLEFT", 2, -2)
				mic:SetPoint("BOTTOMRIGHT", mb, "BOTTOMRIGHT", -2, 2)
				if _fg_set_round_icon then _fg_set_round_icon(mic, icon) else mic:SetTexture(icon) end
				mb:SetScript("OnClick", fn)
				return mb
			end
			mkMiniBtn("ForeverGoMiniMapBtn", [[Interface\Icons\INV_Scroll_03]], -28, function()
				if ToggleWorldMap then ToggleWorldMap() end
			end)
			mkMiniBtn("ForeverGoMiniLFTBtn", [[Interface\Icons\INV_Helmet_03]], 0, function()
				if LFT_Toggle then pcall(LFT_Toggle)
				elseif _G.DFRLLFTMicroButton and _G.DFRLLFTMicroButton.Click then pcall(_G.DFRLLFTMicroButton.Click, _G.DFRLLFTMicroButton)
				elseif ToggleLFGParentFrame then ToggleLFGParentFrame() end
			end)
			mkMiniBtn("ForeverGoMiniPvPBtn", [[Interface\Icons\INV_BannerPVP_02]], 28, function()
				if ShowTWBGQueueMenu then pcall(ShowTWBGQueueMenu)
				elseif _G.DFRLPvPMicroButton and _G.DFRLPvPMicroButton.Click then pcall(_G.DFRLPvPMicroButton.Click, _G.DFRLPvPMicroButton)
				elseif ToggleCharacter then ToggleCharacter("HonorFrame") end
			end)
			if _G.MinimapZoneTextButton and _G.MinimapZoneTextButton.HookScript then
				_G.MinimapZoneTextButton:HookScript("OnClick", function()
					if ToggleWorldMap then ToggleWorldMap() end
				end)
			end
		end
		if not _fg_ext_df then
			updateUnitBars("player", _G.PlayerFrameHealthBar, _G.PlayerFrameManaBar, 9)
			updateUnitBars("target", _G.TargetFrameHealthBar, _G.TargetFrameManaBar, 9)
			updateUnitBars("pet", _G.PetFrameHealthBar, _G.PetFrameManaBar, 7)
			ensureMinimapPills()
			if clockPill and GetGameTime then
				local h, m = GetGameTime()
				if h and m then clockPill.text:SetText(string.format("%d:%02d", h, m)) end
			end
			if fpsPill and GetFramerate then
				fpsPill.text:SetText(string.format("%d fps", math.floor((GetFramerate() or 0) + 0.5)))
			end
			if coordPill and GetPlayerMapPosition then
				local px, py = GetPlayerMapPosition("player")
				if px and py and (px > 0 or py > 0) then
					coordPill.text:SetText(string.format("%.1f, %.1f", px * 100, py * 100))
				else
					coordPill.text:SetText("")
				end
			end
		end
	end)
	-- Built-in 1.12.1 flat modern nameplates (matching ForeverGoCN / ShaguPlates style: flat red bar + value + [level] box).
	-- Auto-yields if ShaguPlates or pfUI is installed so there is zero conflict.
	local _fg_ext_np = (IsAddOnLoaded and (IsAddOnLoaded("ShaguPlates") or IsAddOnLoaded("pfUI")))
	local _fg_np_kicked = false
	local function _fg_is_nameplate(f)
		if not f or (f.GetName and f:GetName()) then return false end
		local ok, regions = pcall(function() return { f:GetRegions() } end)
		if not ok or not regions then return false end
		for _, r in ipairs(regions) do
			if r and r.GetObjectType and r:GetObjectType() == "Texture" and r.GetTexture then
				local okT, tex = pcall(r.GetTexture, r)
				if okT and type(tex) == "string" then
					local lt = string.lower(tex)
					if string.find(lt, "nameplate%-border", 1, false) or string.find(lt, "ui%-targetingframe%-flash", 1, false) then
						return true
					end
				end
			end
		end
		return false
	end
	local function _fg_style_plate(plate)
		if plate.__fg_styled then return end
		local hpBar
		local okC, children = pcall(function() return { plate:GetChildren() } end)
		if okC and children then
			for _, ch in ipairs(children) do
				if ch and ch.GetObjectType and ch:GetObjectType() == "StatusBar" then hpBar = ch; break end
			end
		end
		if not hpBar then return end
		plate.__fg_styled = 1
		local nameFS, levelFS, glowTex, bossIcon
		local okR, regions = pcall(function() return { plate:GetRegions() } end)
		if okR and regions then
			for _, r in ipairs(regions) do
				if r and r.GetObjectType then
					local ot = r:GetObjectType()
					if ot == "Texture" then
						local okT, tex = pcall(r.GetTexture, r)
						if okT and type(tex) == "string" then
							local lt = string.lower(tex)
							if string.find(lt, "border") or string.find(lt, "flash") or string.find(lt, "overlay") then
								r:SetTexture(nil)
								if r.Hide then r:Hide() end
							elseif string.find(lt, "glow") then
								glowTex = r
								r:SetTexture(nil)
							elseif string.find(lt, "skull") or string.find(lt, "boss") then
								bossIcon = r
							end
						end
					elseif ot == "FontString" then
						local txt = r.GetText and r:GetText()
						if txt and (txt == "??" or string.find(txt, "^%d+$")) then
							levelFS = r
						else
							nameFS = r
						end
					end
				end
			end
		end
		hpBar:SetStatusBarTexture([[Interface\Buttons\WHITE8X8]])
		hpBar:ClearAllPoints()
		hpBar:SetPoint("CENTER", plate, "CENTER", -10, -4)
		hpBar:SetWidth(96)
		hpBar:SetHeight(11)
		local bg = hpBar:CreateTexture(nil, "BACKGROUND")
		bg:SetTexture([[Interface\Buttons\WHITE8X8]])
		bg:SetVertexColor(0.08, 0.08, 0.08, 0.85)
		bg:SetPoint("TOPLEFT", hpBar, "TOPLEFT", -1, 1)
		bg:SetPoint("BOTTOMRIGHT", hpBar, "BOTTOMRIGHT", 1, -1)
		local border = CreateFrame("Frame", nil, hpBar)
		border:SetPoint("TOPLEFT", hpBar, "TOPLEFT", -1, 1)
		border:SetPoint("BOTTOMRIGHT", hpBar, "BOTTOMRIGHT", 1, -1)
		local bTop = border:CreateTexture(nil, "BORDER"); bTop:SetTexture([[Interface\Buttons\WHITE8X8]]); bTop:SetVertexColor(0, 0, 0, 1); bTop:SetHeight(1); bTop:SetPoint("TOPLEFT", border, "TOPLEFT", 0, 0); bTop:SetPoint("TOPRIGHT", border, "TOPRIGHT", 0, 0)
		local bBot = border:CreateTexture(nil, "BORDER"); bBot:SetTexture([[Interface\Buttons\WHITE8X8]]); bBot:SetVertexColor(0, 0, 0, 1); bBot:SetHeight(1); bBot:SetPoint("BOTTOMLEFT", border, "BOTTOMLEFT", 0, 0); bBot:SetPoint("BOTTOMRIGHT", border, "BOTTOMRIGHT", 0, 0)
		local bLeft = border:CreateTexture(nil, "BORDER"); bLeft:SetTexture([[Interface\Buttons\WHITE8X8]]); bLeft:SetVertexColor(0, 0, 0, 1); bLeft:SetWidth(1); bLeft:SetPoint("TOPLEFT", border, "TOPLEFT", 0, 0); bLeft:SetPoint("BOTTOMLEFT", border, "BOTTOMLEFT", 0, 0)
		local bRight = border:CreateTexture(nil, "BORDER"); bRight:SetTexture([[Interface\Buttons\WHITE8X8]]); bRight:SetVertexColor(0, 0, 0, 1); bRight:SetWidth(1); bRight:SetPoint("TOPRIGHT", border, "TOPRIGHT", 0, 0); bRight:SetPoint("BOTTOMRIGHT", border, "BOTTOMRIGHT", 0, 0)
		local hpText = hpBar:CreateFontString(nil, "OVERLAY")
		if hpText.SetFont then hpText:SetFont(STANDARD_TEXT_FONT or [[Fonts\ZYHei.TTF]], 9, "OUTLINE") end
		hpText:SetPoint("RIGHT", hpBar, "RIGHT", -3, 0)
		hpText:SetTextColor(1, 1, 1)
		if nameFS then
			nameFS:ClearAllPoints()
			nameFS:SetPoint("LEFT", hpBar, "LEFT", 3, 0)
			nameFS:SetPoint("RIGHT", hpText, "LEFT", -2, 0)
			if nameFS.SetJustifyH then nameFS:SetJustifyH("LEFT") end
			if nameFS.SetFont then nameFS:SetFont(STANDARD_TEXT_FONT or [[Fonts\ZYHei.TTF]], 9, "OUTLINE") end
			nameFS:SetTextColor(1, 1, 1)
		end
		if levelFS then
			local lvBox = plate:CreateTexture(nil, "BACKGROUND")
			lvBox:SetTexture([[Interface\Buttons\WHITE8X8]])
			lvBox:SetVertexColor(0.08, 0.08, 0.08, 0.88)
			lvBox:SetWidth(18)
			lvBox:SetHeight(13)
			lvBox:SetPoint("LEFT", hpBar, "RIGHT", 3, 0)
			levelFS:ClearAllPoints()
			levelFS:SetPoint("CENTER", lvBox, "CENTER", 0, 0)
			if levelFS.SetFont then levelFS:SetFont(STANDARD_TEXT_FONT or [[Fonts\ZYHei.TTF]], 9, "OUTLINE") end
		elseif bossIcon then
			bossIcon:ClearAllPoints()
			bossIcon:SetPoint("LEFT", hpBar, "RIGHT", 3, 0)
		end
		plate.__fg_hp = hpBar
		plate.__fg_hpText = hpText
		plate.__fg_edges = { bTop, bBot, bLeft, bRight }
		plate.__fg_name = nameFS
	end
	local npTimer = CreateFrame("Frame")
	local npAcc = 0
	npTimer:SetScript("OnUpdate", function(_, dt)
		npAcc = npAcc + (dt or 0)
		if npAcc < 0.12 then return end
		npAcc = 0
		if not _fg_np_kicked then
			_fg_np_kicked = true
			if ShowNameplates then pcall(ShowNameplates) end
			if SetCVar then pcall(SetCVar, "nameplateShowEnemies", "1") end
		end
		if _fg_ext_np or not WorldFrame or not WorldFrame.GetChildren then return end
		local hasTgt = UnitExists and UnitExists("target")
		local okW, children = pcall(function() return { WorldFrame:GetChildren() } end)
		if not okW or not children then return end
		for _, f in ipairs(children) do
			if f and f.IsShown and f:IsShown() then
				if not f.__fg_styled and _fg_is_nameplate(f) then _fg_style_plate(f) end
				if f.__fg_styled and f.__fg_hp then
					local hp = f.__fg_hp
					local cur = hp.GetValue and hp:GetValue() or 0
					local _, maxv = hp:GetMinMaxValues()
					if maxv and maxv > 0 then
						f.__fg_hpText:SetText(string.format("%d", math.floor(cur + 0.5)))
					end
					local r, g, b = hp:GetStatusBarColor()
					if r and r > 0.7 and g < 0.3 then
						hp:SetStatusBarColor(0.86, 0.16, 0.14)
					elseif r and r > 0.7 and g > 0.7 and b < 0.3 then
						hp:SetStatusBarColor(0.92, 0.76, 0.16)
					elseif g and g > 0.6 and r < 0.3 then
						hp:SetStatusBarColor(0.18, 0.78, 0.28)
					end
					local isTgt = hasTgt and (f:GetAlpha() or 1) > 0.99 and UnitName and f.__fg_name and f.__fg_name:GetText() == UnitName("target")
					for _, e in ipairs(f.__fg_edges or {}) do
						if isTgt then e:SetVertexColor(1, 0.85, 0.25, 1) else e:SetVertexColor(0, 0, 0, 1) end
					end
				end
			end
		end
	end)
	-- Diagnostic slash command: /fgcheck prints each Wheel slot's usability & range on 1.12.1.
	SLASH_FGCHECK1 = "/fgcheck"
	SlashCmdList["FGCHECK"] = function()
		if not DEFAULT_CHAT_FRAME then return end
		local ap = (ns.Wheel and ns.Wheel.Ap and ns.Wheel.Ap()) or 1
		DEFAULT_CHAT_FRAME:AddMessage("|cffffd100ForeverGo Wheel ap=" .. tostring(ap) .. "|r")
		for i = 1, 12 do
			local slot = (ap - 1) * 12 + i
			if HasAction and HasAction(slot) then
				local u, nm = IsUsableAction(slot)
				local rng = IsActionInRange and IsActionInRange(slot)
				local txt = GetActionText and GetActionText(slot) or ""
				DEFAULT_CHAT_FRAME:AddMessage(string.format("  [%d] slot=%d usable=%s noMana=%s range=%s %s", i, slot, tostring(u), tostring(nm), tostring(rng), tostring(txt)))
			end
		end
	end
end)()
'''
        text = text + polish
    # 11. In Beacon.lua, guard `ns.Wheel.Shown` so Beacon keeps painting even if Wheel load is interrupted.
    if addon_name == "ForeverGo" and "ns.BeaconCells, ns.BeaconPayload = lineCells, payload" in text:
        text = text.replace(
            "(not ns.Wheel or ns.Wheel.Shown())",
            "(not ns.Wheel or not ns.Wheel.Shown or ns.Wheel.Shown())",
        )
        text = text.replace(
            "ns.Wheel and ns.Wheel.Shown()",
            "ns.Wheel and ns.Wheel.Shown and ns.Wheel.Shown()",
        )
    # 12. In Hud.lua on 1.12.1:
    #     - Include classic MainMenuBar / PetActionBarFrame / ShapeshiftBarFrame in MAIN_BARS
    #     - Actually reparent/hide them without SecureHandler / RegisterStateDriver (no-ops in 1.12.1)
    #     - Wrap raw MinimapCluster children before calling GetRect()
    #     - Guard IsMouseOver() / GetRect() / GetEffectiveAlpha() on Blizzard frames
    if addon_name == "ForeverGo_Touch" and 'local MAIN_BARS = { "MainActionBar",' in text:
        old_aura = (
            'local function placeAura(frame, rect, W)\n'
            '\tif not (frame and frame.SetPoint) or not ns.CanTouch(frame) then return end\n'
            '\tif blzHider and frame:GetParent() == blzHider then return hideShield(frame) end'
        )
        new_aura = (
            'local function placeAura(frame, rect, W)\n'
            '\tif not (frame and frame.SetPoint) or not ns.CanTouch(frame) then return end\n'
            '\tif blzHider and frame:GetParent() == blzHider then return hideShield(frame) end\n'
            '\t-- On WoW 1.12.1 BuffFrame has no auraFrames array; anchor cleanly left of PetRing/Minimap so it never covers\n'
            '\t-- the Minimap title ("银松森林") or jumps left/right when buff count changes.\n'
            '\tif not frame.auraFrames then\n'
            '\t\tif IsAddOnLoaded and (IsAddOnLoaded("DragonflightUI-Reforged") or IsAddOnLoaded("DragonflightReloaded")) then return end\n'
            '\t\tif frame.SetClampedToScreen then frame:SetClampedToScreen(false) end\n'
            '\t\tif frame.SetScale then frame:SetScale(0.68) end\n'
            '\t\tlocal isDebuff = (frame == _G.DebuffFrame)\n'
            '\t\tlocal offX, offY = -ns.Dp(265) / 0.68, (isDebuff and -ns.Dp(40) or -ns.Dp(6)) / 0.68\n'
            '\t\tlocal _pt, _rel, _rp, _px, _py = frame:GetPoint(1)\n'
            '\t\tif _pt ~= "TOPRIGHT" or _rel ~= UIParent or _rp ~= "TOPRIGHT" or not _px or not _py or math.abs(_px - offX) > 2 or math.abs(_py - offY) > 2 then\n'
            '\t\t\tframe:ClearAllPoints()\n'
            '\t\t\tframe:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", offX, offY)\n'
            '\t\tend\n'
            '\t\t-- In WoW 1.12.1 BuffButton0 is anchored directly to MinimapCluster/UIParent, not BuffFrame.\n'
            '\t\tif not isDebuff and _G.BuffButton0 and _G.BuffButton0.SetPoint then\n'
            '\t\t\tlocal _b0 = _G.BuffButton0\n'
            '\t\t\tif _b0.SetScale then _b0:SetScale(0.72) end\n'
            '\t\t\tlocal bx, by = -ns.Dp(265) / 0.72, -ns.Dp(6) / 0.72\n'
            '\t\t\tlocal bp, br, brp, bpx, bpy = _b0:GetPoint(1)\n'
            '\t\t\tif bp ~= "TOPRIGHT" or br ~= UIParent or brp ~= "TOPRIGHT" or not bpx or not bpy or math.abs(bpx - bx) > 2 or math.abs(bpy - by) > 2 then\n'
            '\t\t\t\t_b0:ClearAllPoints()\n'
            '\t\t\t\t_b0:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", bx, by)\n'
            '\t\t\tend\n'
            '\t\tend\n'
            '\t\tfor _bi = 1, 23 do\n'
            '\t\t\tlocal _bb = _G["BuffButton" .. _bi]\n'
            '\t\t\tif _bb and _bb.SetScale then _bb:SetScale(0.72) end\n'
            '\t\tend\n'
            '\t\treturn\n'
            '\tend'
        )
        if old_aura in text:
            text = text.replace(old_aura, new_aura, 1)
        old_loot = (
            'local function placeLoot(rect)\n'
            '\tlocal loot = _G.LootFrame\n'
            '\tif not (loot and loot.SetPoint) then return end\n'
            '\trect = rect or ns.HudRects().loot\n'
            '\n'
            '\tcaptureChrome(loot)\n'
            '\tns.MoveBlizz(loot, "TOPLEFT", rect.l, -rect.t)\n'
            'end'
        )
        new_loot = (
            'local function placeLoot()\n'
            '\tlocal loot = _G.LootFrame\n'
            '\tif not (loot and loot.SetPoint) then return end\n'
            '\tif SetCVar then pcall(SetCVar, "lootUnderMouse", "0") end\n'
            '\tif loot.SetScale and math.abs((loot:GetScale() or 1) - 1.0) > 0.01 then loot:SetScale(1.0) end\n'
            '\tloot:ClearAllPoints()\n'
            '\tloot:SetPoint("CENTER", UIParent, "CENTER", -140, 20)\n'
            'end\n'
            'if _G.LootFrame and _G.LootFrame.HookScript then\n'
            '\t_G.LootFrame:HookScript("OnShow", placeLoot)\n'
            'end'
        )
        if old_loot in text:
            text = text.replace(old_loot, new_loot, 1)
        text = text.replace(
            'local MAIN_BARS = { "MainActionBar",',
            'local MAIN_BARS = { "MainActionBar", "MainMenuBar", "BonusActionBarFrame", "PetActionBarFrame", "ShapeshiftBarFrame",',
            1,
        )
        old_park = '''local function park(names, hide)
\tfor _, name in ipairs(hide and names or {}) do
\t\tlocal bar = _G[name]
\t\t-- Any other parent: another bar addon has it.
\t\tif bar and bar.GetParent and bar:GetParent() == UIParent then
\t\t\tif not holders[names] then
\t\t\t\t-- Protected by its template: a snippet gives a frame no other kind of parent.
\t\t\t\tholders[names] = CreateFrame("Frame", nil, UIParent, "SecureFrameTemplate")
\t\t\t\tholders[names]:SetAllPoints()
\t\t\t\tholders[names]:SetFrameLevel(UIParent:GetFrameLevel())
\t\t\tend
\t\t\tns.Secure:SetFrameRef("bar", bar)
\t\t\tns.Secure:SetFrameRef("holder", holders[names])
\t\t\tns.Secure:Execute(TAKE)
\t\tend
\tend
\tif holders[names] then RegisterStateDriver(holders[names], "visibility", hide and "hide" or "show") end
end'''
        new_park = '''local function park(names, hide)
\tif not holders[names] and hide then
\t\tholders[names] = CreateFrame("Frame", nil, UIParent)
\t\tholders[names]:SetAllPoints()
\t\tholders[names]:Hide()
\tend
\tif holders[names] then holders[names]:SetShown(not hide) end
\tfor _, name in ipairs(names or {}) do
\t\tlocal bar = _G[name]
\t\tif bar and bar.SetParent and bar.GetParent then
\t\t\tif hide and bar:GetParent() == UIParent then
\t\t\t\tbar:SetParent(holders[names])
\t\t\telseif not hide and holders[names] and bar:GetParent() == holders[names] then
\t\t\t\tbar:SetParent(UIParent)
\t\t\tend
\t\tend
\tend
end'''
        assert old_park in text, "Expected park() block not found in Hud.lua"
        text = text.replace(old_park, new_park, 1)
        old_child_rect = 'if child:IsShown() then cl, cb, cw, ch = child:GetRect() end'
        new_child_rect = (
            'if child:IsShown() then '
            'if _fg_wrap_frame then _fg_wrap_frame(child, false) end; '
            'if child.GetRect then cl, cb, cw, ch = child:GetRect() end '
            'end'
        )
        assert old_child_rect in text, "Expected minimapArt child:GetRect() not found in Hud.lua"
        text = text.replace(old_child_rect, new_child_rect, 1)
        text = text.replace(
            'if button.hasValidInfo and button:IsVisible() and button:IsMouseOver() then return button end',
            'if button.hasValidInfo and button:IsVisible() and button.IsMouseOver and button:IsMouseOver() then return button end',
            1,
        )
        text = text.replace(
            'local l, b, w, h = f:GetRect()',
            'if _fg_wrap_frame then _fg_wrap_frame(f, false) end\n\t\t\tlocal l, b, w, h = f.GetRect and f:GetRect() or nil',
            1,
        )
        # Keep Quests box clear below PetFrame when a pet is active in 1.12.1.
        text = text.replace(
            'local columnTop = grouped and tabs.b + g.gap or player.b + g.gap',
            'local columnTop = grouped and tabs.b + g.gap or (UnitExists("pet") and pet.h > 0 and pet.b or player.b) + g.gap',
            1,
        )
        text = text.replace(
            'for _, event in ipairs(ns.app.fishing and { "UNIT_PET", "PLAYER_FOCUS_CHANGED", "FWT_QUICK" } or {}) do ns.Listen(event, function() if ns.Fishing() then request() end end) end',
            'ns.Listen("UNIT_PET", request)\nfor _, event in ipairs(ns.app.fishing and { "PLAYER_FOCUS_CHANGED", "FWT_QUICK" } or {}) do ns.Listen(event, function() if ns.Fishing() then request() end end) end',
            1,
        )
        # In WoW 1.12.1 PetFrame is parented to PlayerFrame, so MoveBlizz divides by frame:GetScale() instead of effective scale
        # and pushes PetFrame down onto Quests. Reparent to UIParent before moving so it sits cleanly between PlayerFrame and Quests.
        text = text.replace(
            'if not ns.MoveBlizz(petFrame, "TOPLEFT", pet.l, -pet.t, pet.w / petFrame:GetWidth()) then ns.Raw(petFrame, "SetScale", pet.scale) end',
            'if petFrame.GetParent and petFrame:GetParent() ~= UIParent and petFrame.SetParent then petFrame:SetParent(UIParent) end\n\t\t\tif not ns.MoveBlizz(petFrame, "TOPLEFT", pet.l, -pet.t, pet.w / petFrame:GetWidth()) then ns.Raw(petFrame, "SetScale", pet.scale) end',
            1,
        )
        text = text.replace(
            'local PET_W_DP = 60',
            'local PET_W_DP = 80',
            1,
        )
        # Render a real blue/purple XP fill bar on WoW 1.12.1 (UI-HUD-ExperienceBar-* atlases do not exist).
        text = text.replace(
            'fill:SetStatusBarTexture(rested and "UI-HUD-ExperienceBar-Fill-Rested" or "UI-HUD-ExperienceBar-Fill-Experience")',
            'fill:SetStatusBarTexture([[Interface\\TargetingFrame\\UI-StatusBar]])\n\tif rested then fill:SetStatusBarColor(0.0, 0.39, 0.88, 0.95) else fill:SetStatusBarColor(0.58, 0.0, 0.55, 0.95) end',
            1,
        )
    # 12b. Guard IsMouseOver() in Bags.lua on raw Blizzard container frames.
    if addon_name == "ForeverGo_Touch" and 'for _, frame in ipairs(frames) do if frame:IsMouseOver() then gear.bags, gear.char = nil, nil end end' in text:
        text = text.replace(
            'for _, frame in ipairs(frames) do if frame:IsMouseOver() then gear.bags, gear.char = nil, nil end end',
            'for _, frame in ipairs(frames) do if frame.IsMouseOver and frame:IsMouseOver() then gear.bags, gear.char = nil, nil end end',
            1,
        )
        text = text.replace(
            'local hit = button and button:IsMouseOver()',
            'local hit = button and button.IsMouseOver and button:IsMouseOver()',
            1,
        )
    # 12c. In Quests.lua:
    #      - WoW 1.12.1 GetQuestLogTitle returns 6 values (no quest id at index 8).
    #      - Tighten ROW_DP / GAP_DP / BAR_DP and soften scrollbar alpha for 1.12.1 small font.
    #      - Return full avail() from wholeHeight() so rows 3..N aren't hidden leaving blank space.
    if addon_name == "ForeverGo_Touch" and 'local title, level, _, header, _, complete, _, id = call(GetQuestLogTitle, index)' in text:
        text = text.replace(
            'local title, level, _, header, _, complete, _, id = call(GetQuestLogTitle, index)',
            'local title, level, _, header, _, complete, _, id = call(GetQuestLogTitle, index)\n\tid = id or index',
            1,
        )
        text = text.replace(
            'local BAR_DP, MIN_THUMB_DP = 4, 14',
            'local BAR_DP, MIN_THUMB_DP = 2.5, 14',
            1,
        )
        text = text.replace(
            'local W_DP, HEADER_DP, ROW_DP, GAP_DP, ITEM_DP, ICON_DP, TOGGLE_DP = 150, 20, 28, 6, 26, 10, 10',
            'local W_DP, HEADER_DP, ROW_DP, GAP_DP, ITEM_DP, ICON_DP, TOGGLE_DP = 150, 18, 18, 3, 26, 10, 10',
            1,
        )
        text = text.replace(
            '{ { track, "track", 0.5, 0.35 }, { thumb, "thumb", 0.9, 0.75 } }',
            '{ { track, "track", 0.5, 0.25 }, { thumb, "thumb", 0.9, 0.45 } }',
            1,
        )
        text = text.replace(
            'local function wholeHeight(y)\n\tlocal room, best = avail(), nil\n\tfor i = 1, _fg_len(bounds) do\n\t\tlocal bottom = bounds[i]\n\t\tif bottom <= y + room + 0.01 and bottom > y + 0.01 then best = bottom end\n\tend\n\n\treturn best and best - y or room\nend',
            'local function wholeHeight(y)\n\treturn avail()\nend',
            1,
        )
        text = text.replace(
            'local down = IsMouseButtonDown and IsMouseButtonDown("LeftButton")',
            'local down = _fg_qDown',
            1,
        )
        text = text.replace(
            'scroll:SetScript("OnMouseWheel", function(_, delta) api.ScrollTo((scroll:GetVerticalScroll() or 0) - (delta or 0) * dp(WHEEL_DP)) end)',
            'local _fg_qDown = false\n'
            'if scroll.EnableMouse then scroll:EnableMouse(true) end\n'
            'scroll:SetScript("OnMouseDown", function(_, btn) if btn == "LeftButton" then _fg_qDown = true end end)\n'
            'scroll:SetScript("OnMouseUp", function(_, btn) if btn == "LeftButton" then _fg_qDown = false end end)\n'
            'box:HookScript("OnMouseDown", function(_, btn) if btn == "LeftButton" then _fg_qDown = true end end)\n'
            'box:HookScript("OnMouseUp", function(_, btn) if btn == "LeftButton" then _fg_qDown = false end end)\n'
            'scroll:SetScript("OnMouseWheel", function(_, delta) api.ScrollTo((scroll:GetVerticalScroll() or 0) - (delta or 0) * dp(WHEEL_DP)) end)',
            1,
        )
        text = text.replace(
            'QUEST_WATCH_QUEST_READY or "Ready for turn-in"',
            'QUEST_WATCH_QUEST_READY or "可交任务"',
            1,
        )
    # 13. Lua 5.0 enforces a 32-upvalue limit per function (luac5.4 allows 60).
    #     Trim Spellbook.lua `build()` (34 -> <=29) and Hud.lua `ns.HudRects()` (41 -> <=14).
    #     Also give Spellbook a visible slate background + fallback Close button on 1.12.1 (SettingsFrameTemplate is stripped).
    if addon_name == "ForeverGo_Touch" and 'local close = hub.ClosePanelButton' in text:
        text = text.replace(
            'nine:SetFrameLevel(hub:GetFrameLevel() + 2)',
            'if nine then nine:SetFrameLevel(hub:GetFrameLevel() + 2) end',
            1,
        )
        text = text.replace(
            'hub.ClosePanelButton:SetFrameLevel(nine:GetFrameLevel() + 1)',
            'if hub.ClosePanelButton and nine then hub.ClosePanelButton:SetFrameLevel(nine:GetFrameLevel() + 1) end',
            1,
        )
        text = text.replace(
            'local title = nine.Text',
            'local title = (nine and nine.Text) or hub:CreateFontString(nil, "OVERLAY", "GameFontNormal")',
            1,
        )
        text = text.replace(
            'underlay:SetColorTexture(0, 0, 0, 1)',
            'underlay:SetColorTexture(0.08, 0.06, 0.05, 0.96)\n'
            '\t-- Official hub.jpg warm gold-bronze outer frame border\n'
            '\tlocal _bT = hub:CreateTexture(nil, "OVERLAY", nil, 5); _bT:SetColorTexture(0.68, 0.50, 0.20, 0.95); _bT:SetHeight(2); _bT:SetPoint("TOPLEFT", hub, "TOPLEFT", 0, 0); _bT:SetPoint("TOPRIGHT", hub, "TOPRIGHT", 0, 0)\n'
            '\tlocal _bB = hub:CreateTexture(nil, "OVERLAY", nil, 5); _bB:SetColorTexture(0.68, 0.50, 0.20, 0.95); _bB:SetHeight(2); _bB:SetPoint("BOTTOMLEFT", hub, "BOTTOMLEFT", 0, 0); _bB:SetPoint("BOTTOMRIGHT", hub, "BOTTOMRIGHT", 0, 0)\n'
            '\tlocal _bL = hub:CreateTexture(nil, "OVERLAY", nil, 5); _bL:SetColorTexture(0.68, 0.50, 0.20, 0.95); _bL:SetWidth(2); _bL:SetPoint("TOPLEFT", hub, "TOPLEFT", 0, 0); _bL:SetPoint("BOTTOMLEFT", hub, "BOTTOMLEFT", 0, 0)\n'
            '\tlocal _bR = hub:CreateTexture(nil, "OVERLAY", nil, 5); _bR:SetColorTexture(0.68, 0.50, 0.20, 0.95); _bR:SetWidth(2); _bR:SetPoint("TOPRIGHT", hub, "TOPRIGHT", 0, 0); _bR:SetPoint("BOTTOMRIGHT", hub, "BOTTOMRIGHT", 0, 0)',
            1,
        )
        text = text.replace(
            '\tlocal bg = row:CreateTexture(nil, "BACKGROUND")\n\tbg:SetAtlas("UI-Character-Info-Title")\n\tbg:SetAllPoints()',
            '\tlocal bg = row:CreateTexture(nil, "BACKGROUND")\n\tbg:SetColorTexture(0.22, 0.14, 0.08, 0.96)\n\tbg:SetAllPoints()\n'
            '\tlocal _sT = row:CreateTexture(nil, "BORDER"); _sT:SetColorTexture(0.62, 0.45, 0.18, 0.85); _sT:SetHeight(1); _sT:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0); _sT:SetPoint("TOPRIGHT", row, "TOPRIGHT", 0, 0)\n'
            '\tlocal _sB = row:CreateTexture(nil, "BORDER"); _sB:SetColorTexture(0.62, 0.45, 0.18, 0.85); _sB:SetHeight(1); _sB:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0); _sB:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0)',
            1,
        )
        text = text.replace(
            '\t\t\ttab.selected = art(tab, "OVERLAY", "common-sidetab-selected")\n\t\t\tart(tab, "HIGHLIGHT", "common-sidetab-hover")',
            '\t\t\ttab.selected = art(tab, "OVERLAY", "common-sidetab-selected")\n'
            '\t\t\tlocal _tbT = tab.selected:GetParent():CreateTexture(nil, "OVERLAY", nil, 4); _tbT:SetColorTexture(0.95, 0.78, 0.25, 0.95); _tbT:SetHeight(1); _tbT:SetPoint("TOPLEFT", tab, "TOPLEFT", 0, 0); _tbT:SetPoint("TOPRIGHT", tab, "TOPRIGHT", 0, 0)\n'
            '\t\t\tlocal _tbB = tab.selected:GetParent():CreateTexture(nil, "OVERLAY", nil, 4); _tbB:SetColorTexture(0.95, 0.78, 0.25, 0.95); _tbB:SetHeight(1); _tbB:SetPoint("BOTTOMLEFT", tab, "BOTTOMLEFT", 0, 0); _tbB:SetPoint("BOTTOMRIGHT", tab, "BOTTOMRIGHT", 0, 0)\n'
            '\t\t\tlocal _tbR = tab.selected:GetParent():CreateTexture(nil, "OVERLAY", nil, 4); _tbR:SetColorTexture(0.95, 0.78, 0.25, 0.95); _tbR:SetWidth(2); _tbR:SetPoint("TOPRIGHT", tab, "TOPRIGHT", 0, 0); _tbR:SetPoint("BOTTOMRIGHT", tab, "BOTTOMRIGHT", 0, 0)\n'
            '\t\t\ttab.selEdges = { _tbT, _tbB, _tbR }\n'
            '\t\t\tart(tab, "HIGHLIGHT", "common-sidetab-hover")',
            1,
        )
        text = text.replace(
            '\t\ttab.selected:SetShown(open)',
            '\t\ttab.selected:SetShown(open)\n\t\tif tab.selEdges then for _, e in ipairs(tab.selEdges) do e:SetShown(open) end end',
            1,
        )
        text = text.replace(
            '\t\tpage.spec.build(page, newUi(page))',
            '\t\tlocal _ok, _err = pcall(page.spec.build, page, newUi(page))\n'
            '\t\tif not _ok and DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("|cffff4040FG Hub (" .. tostring(page.id) .. "):|r " .. tostring(_err)) end',
            1,
        )
        text = text.replace(
            'local close = hub.ClosePanelButton\n\tclose:SetScript("OnClick", function() Hub.Close() end)',
            'local close = hub.ClosePanelButton or CreateFrame("Button", nil, hub, "UIPanelCloseButton")\n\tclose:SetScript("OnClick", function() Hub.Close() end)',
            1,
        )
        old_arrow = (
            'local function arrow(row, atlas, size)\n'
            '\tlocal b = CreateFrame("Button", nil, row)\n'
            '\tb:SetSize(BTN, BTN)\n'
            '\tfor _, state in ipairs({ "Normal", "Pushed", "Disabled" }) do\n'
            '\t\tb["Set" .. state .. "Atlas"](b, atlas)\n'
            '\t\tlocal tex = b["Get" .. state .. "Texture"](b)\n'
            '\t\tif tex then\n'
            '\t\t\ttex:ClearAllPoints()\n'
            '\t\t\ttex:SetSize(size[1], size[2])\n'
            '\t\t\ttex:SetPoint("CENTER")\n'
            '\t\tend\n'
            '\tend\n'
            '\tlocal pushed, disabled = b:GetPushedTexture(), b:GetDisabledTexture()\n'
            '\tif pushed then pushed:SetVertexColor(0.75, 0.75, 0.75) end\n'
            '\tif disabled then\n'
            '\t\tdisabled:SetDesaturated(true)\n'
            '\t\tdisabled:SetAlpha(ARROW_OFF)\n'
            '\tend\n'
            '\n'
            '\treturn b\n'
            'end'
        )
        new_arrow = (
            'local function arrow(row, atlas, size)\n'
            '\tlocal b = CreateFrame("Button", nil, row)\n'
            '\tb:SetSize(BTN, BTN)\n'
            '\tlocal bg = b:CreateTexture(nil, "BACKGROUND")\n'
            '\tbg:SetColorTexture(0.18, 0.17, 0.16, 0.92)\n'
            '\tbg:SetSize(BTN - 6, BTN - 6)\n'
            '\tbg:SetPoint("CENTER")\n'
            '\tlocal lbl = b:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")\n'
            '\tlbl:SetPoint("CENTER", 0, 1)\n'
            '\tlbl:SetText(string.find(tostring(atlas or ""), "Left") and "<" or ">")\n'
            '\tlbl:SetTextColor(1, 0.82, 0.25)\n'
            '\tlocal origSetEnabled = b.SetEnabled\n'
            '\tb.SetEnabled = function(self, on)\n'
            '\t\tif origSetEnabled then origSetEnabled(self, on) end\n'
            '\t\tlbl:SetTextColor(on and 1 or 0.45, on and 0.82 or 0.45, on and 0.25 or 0.45)\n'
            '\t\tbg:SetColorTexture(0.18, 0.17, 0.16, on and 0.92 or 0.45)\n'
            '\tend\n'
            '\treturn b\n'
            'end'
        )
        if old_arrow in text:
            text = text.replace(old_arrow, new_arrow, 1)
        text = text.replace(
            '\t\t\ttab.badge:SetPoint("CENTER", tab.icon, "TOPRIGHT", 0, 0)',
            '\t\t\ttab.badge:SetPoint("CENTER", tab.icon, "TOPRIGHT", 0, 0)\n\t\t\ttab.badge:Hide()',
            1,
        )
        text = text.replace(
            '\tlocal check = row:CreateTexture(nil, "ARTWORK")\n\tcheck:SetAtlas("checkmark-minimal")\n\tcheck:SetAllPoints(box)',
            '\tlocal check = row:CreateTexture(nil, "ARTWORK")\n\tcheck:SetColorTexture(0.95, 0.78, 0.25, 1.0)\n\tcheck:SetSize(CHECK - 8, CHECK - 8)\n\tcheck:SetPoint("CENTER", box, "CENTER", 0, 0)',
            1,
        )
    # 10c. In Windows.lua on 1.12.1: fix giant LootFrame (capped <=1.0x), stop close button overlapping titles (CLOSE_SCALE=1.0, keep 44dp hit rect),
    #      and eliminate frame-by-frame flickering (POLL 0->0.08, integer rounding + deadband, avoid mixing GetBottom()*scale with GetTop()).
    if addon_name == "ForeverGo_Touch" and "local POPUP_SCALE, CLOSE_SCALE, CLOSE_DP, FLOOR_SCALE, POLL, SCAN, MAP_EDGE = 1.3, 1.5, 44, 0.75, 0, 1.0, 0.05" in text:
        text = text.replace(
            "local POPUP_SCALE, CLOSE_SCALE, CLOSE_DP, FLOOR_SCALE, POLL, SCAN, MAP_EDGE = 1.3, 1.5, 44, 0.75, 0, 1.0, 0.05",
            "local POPUP_SCALE, CLOSE_SCALE, CLOSE_DP, FLOOR_SCALE, POLL, SCAN, MAP_EDGE = 1.0, 1.0, 44, 0.75, 0.08, 1.0, 0.02",
            1,
        )
        text = text.replace(
            "GameMenuFrame = true,",
            "GameMenuFrame = true, LootFrame = true,",
            1,
        )
        text = text.replace(
            'if name == "LootFrame" then\n\t\ts = math.min(s, ns.Dp(LOOT_ROW_DP) / (_G.LootButton1 and num(_G.LootButton1:GetHeight()) or LOOT_ROW_FALLBACK))',
            'if name == "LootFrame" then\n\t\ts = math.min(1.0, s, ns.Dp(LOOT_ROW_DP) / (_G.LootButton1 and num(_G.LootButton1:GetHeight()) or LOOT_ROW_FALLBACK))',
            1,
        )
        text = text.replace(
            'return (kind == "Button" or kind == "CheckButton") and child:IsShown() and num(child:GetBottom()) * num(child:GetScale())',
            'return (kind == "Button" or kind == "CheckButton") and child:IsShown() and num(child:GetBottom())',
            1,
        )
        text = text.replace(
            '\tif math.abs(frame:GetScale() - s) > 0.001 then frame:SetScale(s) end\n\tsetChildScale(name, s)\n\tframe:ClearAllPoints()\n\tlocal beside = name == BESIDE_BAGS and ns.bagsLeft\n\t-- Off the screen, not hidden: hiding it closes the trade skill, and its enchant may still wait for an item.\n\tlocal away = name == BESIDE_BAGS and ns.gearOpen\n\tlocal x = away and W or beside and math.max(left, W - ns.Grid().R - union * s) or left\n\tframe:SetPoint("TOPLEFT", UIParent, "TOPLEFT", x / s, -top / s)',
            '\tlocal beside = name == BESIDE_BAGS and ns.bagsLeft\n\tlocal away = name == BESIDE_BAGS and ns.gearOpen\n\tlocal x = away and W or beside and math.max(left, W - ns.Grid().R - union * s) or left\n\tlocal nx, ny = x / s, -top / s\n\tif math.abs(frame:GetScale() - s) > 0.005 then frame:SetScale(s) end\n\tsetChildScale(name, s)\n\tlocal _pt, _rel, _rp, _px, _py = frame:GetPoint(1)\n\tif not entry.applied or _pt ~= "TOPLEFT" or _rp ~= "TOPLEFT" or not _px or not _py or math.abs(_px - nx) > 1.5 or math.abs(_py - ny) > 1.5 then\n\t\tframe:ClearAllPoints()\n\t\tframe:SetPoint("TOPLEFT", UIParent, "TOPLEFT", nx, ny)\n\tend',
            1,
        )
        text = text.replace(
            '\tif math.abs(frame:GetScale() - s) > 0.001 then frame:SetScale(s) end\n\tsetChildScale(name, s)\n\tframe:ClearAllPoints()\n\tframe:SetPoint("TOPLEFT", UIParent, "TOPLEFT", x / s, -H * MAP_EDGE / s)',
            '\tlocal nx, ny = x / s, -H * MAP_EDGE / s\n\tif math.abs(frame:GetScale() - s) > 0.005 then frame:SetScale(s) end\n\tsetChildScale(name, s)\n\tlocal _pt, _rel, _rp, _px, _py = frame:GetPoint(1)\n\tif not entry.applied or _pt ~= "TOPLEFT" or _rp ~= "TOPLEFT" or not _px or not _py or math.abs(_px - nx) > 1.5 or math.abs(_py - ny) > 1.5 then\n\t\tframe:ClearAllPoints()\n\t\tframe:SetPoint("TOPLEFT", UIParent, "TOPLEFT", nx, ny)\n\tend',
            1,
        )
        text = text.replace(
            '\tlocal uw = w and unionWidth(name, w)\n\tlocal uh = h and unionHeight(name, h)\n\tlocal lw = letterWidth(name)\n\tlocal pw = popupWidth(name)\n\tif not baseChanged and prev.uw == uw and prev.uh == uh and prev.lw == lw and prev.pw == pw then return false, true end',
            '\tlocal uw = w and math.floor(unionWidth(name, w) + 0.5)\n\tlocal uh = h and math.floor(unionHeight(name, h) + 0.5)\n\tlocal lw = letterWidth(name) and math.floor(letterWidth(name) + 0.5)\n\tlocal pw = popupWidth(name) and math.floor(popupWidth(name) + 0.5)\n\tlocal function _close(a, b) if a == b then return true end; if not a or not b then return false end; return math.abs(a - b) <= 2 end\n\tif prev and prev.beside == beside and prev.gear == gear and prev.map == map and _close(prev.w, w) and _close(prev.h, h) and _close(prev.x, xi) and _close(prev.y, yi) and (prev.scale and scale and math.abs(prev.scale - scale) < 0.01 or prev.scale == scale) and _close(prev.uw, uw) and _close(prev.uh, uh) and _close(prev.lw, lw) and _close(prev.pw, pw) then return false, true end',
            1,
        )
        text = text.replace(
            'local sheetOpen = false\n\nlocal function spellbookOpen()',
            'local sheetOpen, lastBookOpen = false, false\n\nlocal function spellbookOpen()',
            1,
        )
        text = text.replace(
            'local function syncSheet(open)\n\topen = not not open\n\tfadeHud(open)\n\tif open == sheetOpen then return end\n\n\tsheetOpen = open\n\tif ns.Fire then ns.Fire("FWT_SHEET", open) end\nend',
            'local function syncSheet(open)\n\topen = not not open\n\tlocal bk = not not spellbookOpen()\n\tif open == sheetOpen and bk == lastBookOpen then return end\n\tlastBookOpen = bk\n\tfadeHud(open)\n\tif open == sheetOpen then return end\n\n\tsheetOpen = open\n\tif ns.Fire then ns.Fire("FWT_SHEET", open) end\nend',
            1,
        )
    # 10d. In Slotless.lua on 1.12.1, also listen to native power/page events (UNIT_POWER_FREQUENT does not exist in 1.12.1).
    if addon_name == "ForeverGo_Touch" and 'ns.Listen("UNIT_POWER_FREQUENT"' in text:
        text = text.replace(
            'local RANGE_POLL, REPAINT_POLL, MASK_INSET, ALERT_SCALE = 0.2, 1, 3, 1.4',
            'local RANGE_POLL, REPAINT_POLL, MASK_INSET, ALERT_SCALE = 0.15, 0.8, 3, 1.4',
            1,
        )
        text = text.replace(
            'local NO_MANA, UNUSABLE, OUT = { 0.5, 0.5, 1 }, { 0.4, 0.4, 0.4 }, { 0.8, 0.1, 0.1 }',
            'local NO_MANA, UNUSABLE, OUT = { 0.45, 0.58, 1.0 }, { 0.72, 0.72, 0.72 }, { 0.92, 0.22, 0.22 }',
            1,
        )
        text = text.replace(
            'local function paintUsable(button, usable, noMana)\n\tif not secret(usable, noMana) then button.fgTint = noMana and NO_MANA or not usable and UNUSABLE or nil end\n\ttint(button, button.fgTint)\nend',
            'local function paintUsable(button, usable, noMana)\n\tif not secret(usable, noMana) then button.fgTint = noMana and NO_MANA or not usable and UNUSABLE or nil end\n\ttint(button, button.fgOutOfRange and OUT or button.fgTint)\nend',
            1,
        )
        text = text.replace(
            'function S.Range(button)\n\tlocal range = inRange(button.fgEntry)\n\tlocal dot = button.fgAction and button.HotKey\n\tif dot and ActionButton_UpdateRangeIndicator then\n\t\tif RANGE_INDICATOR and dot:GetText() ~= RANGE_INDICATOR then dot:SetText(RANGE_INDICATOR) end\n\t\treturn ActionButton_UpdateRangeIndicator(button, range == false, false)\n\tend\n\tif range == false then',
            'function S.Range(button)\n\tlocal range = inRange(button.fgEntry)\n\tif range == false then',
            1,
        )
        text = text.replace(
            'ns.Listen("UNIT_POWER_FREQUENT", function(unit) if unit == "player" then queueUpdateAll() end end)',
            'ns.Listen("UNIT_POWER_FREQUENT", function(unit) if unit == "player" then queueUpdateAll() end end)\n'
            'for _, ev in ipairs({ "UNIT_MANA", "UNIT_RAGE", "UNIT_ENERGY", "UNIT_HEALTH", "ACTIONBAR_PAGE_CHANGED", "UPDATE_BONUS_ACTIONBAR", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED" }) do\n'
            '\tns.Listen(ev, queueUpdateAll)\n'
            'end',
            1,
        )
    # 10d2. In Slotless.lua on 1.12.1, GameTooltip has no SetSpellByID/SetItemByID (Compat stubs them as no-ops, leaving
    #       the hold tooltip blank): fall back to SetSpell/SetHyperlink/SetText.
    if addon_name == "ForeverGo_Touch" and "local function tooltip(button)" in text:
        old_tip = (
            'local function tooltip(button)\n'
            '\tlocal entry = button.fgEntry\n'
            '\tif not entry then return false end\n'
            '\n'
            '\tlocal kind, id = entry.kind, entry.id\n'
            '\tif kind == "spell" then GameTooltip:SetSpellByID(spellOf(entry))\n'
            '\telseif kind == "item" then GameTooltip:SetItemByID(id)\n'
            '\telseif kind == "action" then GameTooltip:SetAction(id)\n'
            '\telseif itemOf(entry) then GameTooltip:SetInventoryItem("player", id)\n'
            '\telse GameTooltip:SetText(entry.name or tostring(id)) end\n'
            'end'
        )
        new_tip = (
            'local function fillTipItem(id, name)\n'
            '\tlocal ok = false\n'
            '\tif GameTooltip.SetItemByID then ok = pcall(GameTooltip.SetItemByID, GameTooltip, id) end\n'
            '\tif not ok and GameTooltip.SetHyperlink and GetItemInfo then\n'
            '\t\tlocal infoName, link = GetItemInfo(id)\n'
            '\t\tif link then ok = pcall(GameTooltip.SetHyperlink, GameTooltip, link) end\n'
            '\t\tname = name or infoName\n'
            '\tend\n'
            '\tif not ok and GameTooltip.SetText then GameTooltip:SetText(name or tostring(id)) end\n'
            'end\n'
            '\n'
            'local function tooltip(button)\n'
            '\tlocal entry = button.fgEntry\n'
            '\tif not entry then return false end\n'
            '\n'
            '\tlocal kind, id = entry.kind, entry.id\n'
            '\tif kind == "spell" then\n'
            '\t\tlocal sp = spellOf(entry)\n'
            '\t\tlocal ok = false\n'
            '\t\tlocal name = entry.name or (C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(sp))\n'
            '\t\tif GameTooltip.SetSpellByID then ok = pcall(GameTooltip.SetSpellByID, GameTooltip, sp) end\n'
            '\t\tif not ok and GameTooltip.SetSpell and name and GetSpellName then\n'
            '\t\t\tlocal slot, i = nil, 1\n'
            '\t\t\twhile i <= 400 do\n'
            '\t\t\t\tlocal n = GetSpellName(i, BOOKTYPE_SPELL or "spell")\n'
            '\t\t\t\tif not n then break end\n'
            '\t\t\t\tif n == name then slot = i end\n'
            '\t\t\t\ti = i + 1\n'
            '\t\t\tend\n'
            '\t\t\tif slot then ok = pcall(GameTooltip.SetSpell, GameTooltip, slot, BOOKTYPE_SPELL or "spell") end\n'
            '\t\tend\n'
            '\t\tif not ok and GameTooltip.SetPlayerSpell then ok = pcall(GameTooltip.SetPlayerSpell, GameTooltip, sp) end\n'
            '\t\tlocal lines = (GameTooltip.NumLines and GameTooltip:NumLines()) or 1\n'
            '\t\tif not ok or lines == 0 then GameTooltip:SetText(entry.name or tostring(sp)) end\n'
            '\telseif kind == "item" then fillTipItem(id, entry.name)\n'
            '\telseif kind == "action" then GameTooltip:SetAction(id)\n'
            '\telseif itemOf(entry) then GameTooltip:SetInventoryItem("player", id)\n'
            '\telse GameTooltip:SetText(entry.name or tostring(id)) end\n'
            'end'
        )
        if old_tip in text:
            text = text.replace(old_tip, new_tip, 1)
    if addon_name == "ForeverGo_Touch" and 'header.art:SetTexture(UNDERLINE)' in text:
        text = text.replace(
            'header.art:SetTexture(UNDERLINE)\n\theader.art:SetPoint("BOTTOMLEFT", header, "BOTTOMLEFT", 0, 0)',
            'header.art:SetTexture(UNDERLINE)\n\theader.art:SetVertexColor(0.58, 0.42, 0.16, 0.90)\n\theader.art:SetHeight(2)\n\theader.art:SetPoint("BOTTOMLEFT", header, "BOTTOMLEFT", 0, 0)',
            1,
        )
    if addon_name == "ForeverGo_Touch" and 'if kind == "summonmount" then return mountEntry(id) end' in text:
        text = text.replace(
            '\tif kind == "summonmount" then return mountEntry(id) end',
            '\tif kind == "summonmount" then return mountEntry(id) end\n\tif kind == "action" and id then return { kind = "action", id = id } end',
            1,
        )
        text = text.replace(
            '\tbutton.icon:SetTexture(S.Icon(entry))',
            '\tlocal _fg_ic = S.Icon(entry)\n\tif _fg_ic and _fg_set_round_icon then _fg_set_round_icon(button.icon, _fg_ic) else button.icon:SetTexture(_fg_ic) end',
            1,
        )
    if addon_name == "ForeverGo_Touch" and "local function build()\n\tif book then return end" in text and "FOREVERGO_BOOK" not in text:
        shadow = (
            'local function build()\n'
            '\tif book then return end\n'
            '\tlocal HOT_ATLAS, GHOST_ALPHA, COMBAT_ICON = "gamepad-actionbar-circleslot-border-hover", 0.9, "UI-HUD-UnitFrame-Player-CombatIcon"\n'
            '\tlocal TAB_PRESS = [[Interface\\Buttons\\ButtonHilight-Square]]\n'
            '\tlocal Book, ns = _G.ForeverGoUI.Book, _G.ForeverGoUI\n'
        )
        text = text.replace("local function build()\n\tif book then return end\n", shadow, 1)
        text = text.replace(
            'underlay:SetColorTexture(0, 0, 0, 1)',
            'underlay:SetColorTexture(0.06, 0.06, 0.09, 0.94)',
            1,
        )
        text = text.replace(
            'local close = book.ClosePanelButton\n\tif close then',
            'local close = book.ClosePanelButton or CreateFrame("Button", nil, book, "UIPanelCloseButton")\n\tif close then',
            1,
        )
    if addon_name == "ForeverGo_Touch" and "function ns.HudRects()" in text:
        hkeys = [
            "AURA_MINIMAP_GAP_DP", "BUFF_MAX", "BUFF_PER_ROW", "BUFF_ROWS",
            "CAST_Y_DP", "CHAT_H_DP", "DEBUFF_MAX", "DEBUFF_PER_ROW", "DEBUFF_ROWS",
            "MIC_LEFT_DP", "MIC_SIZE_DP", "MINIMAP_DP", "MINIMAP_EDGE_R_DP", "MINIMAP_EDGE_T_DP",
            "PET_W_DP", "PLAYER_W_DP", "PORTRAIT_X", "STICK_REST_X_FRAC", "STICK_REST_Y_FRAC",
            "STICK_R_DP", "STICK_ZONE_H_FRAC", "STICK_ZONE_W_FRAC", "TABS_H_DP", "TABS_W_DP",
            "TRACKER_W_DP", "UNIT_GAP_DP", "UNIT_H", "UNIT_W", "XP_H_DP",
        ]
        table_decl = "local _HC = { " + ", ".join(f"{k} = {k}" for k in hkeys) + " }\nfunction ns.HudRects()"
        idx_start = text.index("function ns.HudRects()")
        idx_end = text.index("\nend\n", idx_start)
        body = text[idx_start:idx_end]
        for k in hkeys:
            body = re.sub(rf'(?<![.\w:]){k}\b', f'_HC.{k}', body)
        body = body.replace("function ns.HudRects()", table_decl, 1)
        text = text[:idx_start] + body + text[idx_end:]
    # 15. addon-v21: restore remaining 1.12.1 features (Grid mode, wheel page sync, gossip quest steps, bags, fishing, bindings).
    if addon_name == "ForeverGo_Touch" and "Bar.PAGE_SNIPPET = [[" in text:
        # 15a. Grid mode (GridButtons.lua). SecureHandler snippets and Frame:Execute are no-ops on 1.12.1:
        # mirror Bar.PAGE_SNIPPET + secure attributes in Lua, refresh on page/action-bar/stance changes, wire the page button.
        old_show = (
            '\t\t\tentry = { kind = "action", id = (ap - 1) * DOZEN + i }\n'
            '\t\tend\n'
            '\t\tns.Slotless.Show(button, entry)\n'
        )
        new_show = (
            '\t\t\tentry = { kind = "action", id = (ap - 1) * DOZEN + i }\n'
            '\t\tend\n'
            '\t\tif entry and entry.kind == "action" and entry.id then\n'
            '\t\t\tbutton:SetAttribute("spell", nil)\n'
            '\t\t\tbutton:SetAttribute("item", nil)\n'
            '\t\t\tbutton:SetAttribute("macro", nil)\n'
            '\t\t\tbutton:SetAttribute("type", "action")\n'
            '\t\t\tbutton:SetAttribute("action", entry.id)\n'
            '\t\telseif entry then\n'
            '\t\t\tlocal attrs = ns.Slotless.Attributes(entry)\n'
            '\t\t\tfor _, key in ipairs(KEYS) do button:SetAttribute(key, attrs[key]) end\n'
            '\t\telse\n'
            '\t\t\tbutton:SetAttribute("type", nil)\n'
            '\t\t\tbutton:SetAttribute("action", nil)\n'
            '\t\tend\n'
            '\t\tns.Slotless.Show(button, entry)\n'
        )
        if old_show in text:
            text = text.replace(old_show, new_show, 1)
        text = text.replace('header:Execute(Bar.PAGE_SNIPPET)', 'if Bar.ApplyPage then Bar.ApplyPage() end')
        old_page = '\tif not Grid.On() or last == page then return end\n\n\tshowSet()\n'
        new_page = '\tif not Grid.On() or last == page then return end\n\n\tif Bar.ApplyPage then Bar.ApplyPage() end\n\tshowSet()\n'
        if old_page in text:
            text = text.replace(old_page, new_page, 1)
        text += r'''

-- ===== 1.12.1 adapter: grid sets, attributes and page button without SecureHandlerStateTemplate =====
function Bar.ApplyPage()
	local view = tonumber(header:GetAttribute("state-page")) or Bar.page or 1
	Bar.page = view
	local open = header:GetAttribute("open") == 1 and header:GetAttribute("state-combat") ~= "1"
	local first, mine = 1, true
	local dozen
	for dozen = 1, 3 do
		local page = (view == 1 and dozen == 1) and 1 or 0
		local ap, own = nil, true
		if page == 1 then
			if HasVehicleActionBar and HasVehicleActionBar() then
				ap, own = (GetVehicleBarIndex and GetVehicleBarIndex() or 1), false
			elseif HasOverrideActionBar and HasOverrideActionBar() then
				ap, own = (GetOverrideBarIndex and GetOverrideBarIndex() or 1), false
			elseif HasTempShapeshiftActionBar and HasTempShapeshiftActionBar() then
				ap, own = (GetTempShapeshiftBarIndex and GetTempShapeshiftBarIndex() or 1), false
			elseif HasBonusActionBar and HasBonusActionBar() and GetActionBarPage and GetActionBarPage() == 1 then
				ap = (GetBonusBarIndex and GetBonusBarIndex()) or 1
			else
				ap = (GetActionBarPage and GetActionBarPage()) or 1
			end
			if ap > OWN_SETS then own = false end
		else
			ap = tonumber(header:GetAttribute("set" .. view .. "-" .. dozen))
		end
		if not ap then ap = 1 end
		local i
		for i = 1, DOZEN do
			local at = (dozen - 1) * DOZEN + i
			local b = Bar.buttons[at]
			if b then
				local kind = "action"
				local h = header:GetAttribute("home" .. at) or ap
				local key = "s" .. h .. "-" .. i .. "-"
				if own then
					kind = header:GetAttribute(key .. "type")
					b:SetAttribute("action", nil)
					b:SetAttribute("type", kind)
					b:SetAttribute("spell", header:GetAttribute(key .. "spell"))
					b:SetAttribute("item", header:GetAttribute(key .. "item"))
					b:SetAttribute("macro", header:GetAttribute(key .. "macro"))
				else
					b:SetAttribute("spell", nil)
					b:SetAttribute("item", nil)
					b:SetAttribute("macro", nil)
					b:SetAttribute("type", "action")
					b:SetAttribute("action", (ap - 1) * DOZEN + i)
				end
				if b.EnableMouse then b:EnableMouse(open or kind ~= nil) end
			end
		end
		if dozen == 1 then first, mine = ap, own end
	end
	header:SetAttribute("ap", first)
	header:SetAttribute("own", mine and 1 or 0)
end

local function _fg_gridRefresh()
	if Grid.On() then
		Bar.ApplyPage()
		if Bar.ShowSet then Bar.ShowSet() end
	end
end
ns.Listen("ACTIONBAR_PAGE_CHANGED", _fg_gridRefresh)
ns.Listen("UPDATE_BONUS_ACTIONBAR", _fg_gridRefresh)
ns.Listen("UPDATE_SHAPESHIFT_FORM", _fg_gridRefresh)
ns.Listen("UPDATE_SHAPESHIFT_FORMS", _fg_gridRefresh)
header:HookScript("OnAttributeChanged", function(_, name)
	if name == "state-main" or name == "state-combat" then _fg_gridRefresh() end
end)
pager:SetScript("OnClick", function()
	local n = Grid.Pages()
	if not n or n < 1 then n = 1 end
	local page = tonumber(header:GetAttribute("state-page")) or 1
	header:SetAttribute("state-page", math.mod(page, n) + 1)
end)
'''
    # 15b. Wheel: follow the main action bar page, bonus bar and shapeshift changes on 1.12.1.
    if addon_name == "ForeverGo_Touch" and "Wheel.SelectPage" in text and 'ns.Listen("ACTIONBAR_PAGE_CHANGED"' in text:
        old_ready = '\t\tloadSets()\n\t\theader:SetAttribute("state-page", 1)\n\t\tpaintDots(1)\n\t\trestored = true\n'
        new_ready = (
            '\t\tloadSets()\n'
            '\t\theader:SetAttribute("state-page", 1)\n'
            '\t\tif _fg_apply_page_1120 then _fg_apply_page_1120(1) end\n'
            '\t\tshowSet()\n'
            '\t\tpaintDots(1)\n'
            '\t\trestored = true\n'
        )
        if old_ready in text:
            text = text.replace(old_ready, new_ready, 1)
        old_bar = (
            'ns.Listen("ACTIONBAR_PAGE_CHANGED", function() showSet(); paintAll() end)\n'
            'ns.Listen("UPDATE_BONUS_ACTIONBAR", function() showSet(); paintAll() end)'
        )
        new_bar = (
            'local function _fg_wheelSyncPage()\n'
            '\tif _fg_apply_page_1120 then _fg_apply_page_1120(Wheel.page or 1) end\n'
            '\tshowSet()\n'
            '\tpaintAll()\n'
            'end\n'
            'ns.Listen("ACTIONBAR_PAGE_CHANGED", _fg_wheelSyncPage)\n'
            'ns.Listen("UPDATE_BONUS_ACTIONBAR", _fg_wheelSyncPage)\n'
            'ns.Listen("UPDATE_SHAPESHIFT_FORM", _fg_wheelSyncPage)\n'
            'ns.Listen("UPDATE_SHAPESHIFT_FORMS", _fg_wheelSyncPage)'
        )
        if old_bar in text:
            text = text.replace(old_bar, new_bar, 1)
    # 15c. Context: quest-greeting fallbacks (vanilla GetAvailableQuestInfo has no questID) and robust button clicking.
    if addon_name == "ForeverGo_Touch" and "local function gossipStep()" in text:
        text = text.replace(
            '\t\tlocal id = select(5, GetAvailableQuestInfo(i))\n',
            '\t\tlocal id = select(5, GetAvailableQuestInfo(i)) or i\n',
            1,
        )
        old_active = '\t\tlocal _, complete = GetActiveTitle(i)\n\t\tif complete and handled[GetActiveQuestID(i)] ~= "turned" then return step("quest", ACTIVE, { select = SelectActiveQuest, value = i }) end\n'
        new_active = (
            '\t\tlocal title, complete = GetActiveTitle(i)\n'
            '\t\tlocal aid = GetActiveQuestID and GetActiveQuestID(i)\n'
            '\t\tif not aid or aid == 0 then aid = title or i end\n'
            '\t\tif complete and handled[aid] ~= "turned" then return step("quest", ACTIVE, { select = SelectActiveQuest, value = i }) end\n'
        )
        if old_active in text:
            text = text.replace(old_active, new_active, 1)
        old_click = '\t\telseif ready(s.button) then s.button:Click("LeftButton")\n'
        new_click = (
            '\t\telseif ready(s.button) then\n'
            '\t\t\tlocal okc = s.button.Click and pcall(s.button.Click, s.button, "LeftButton")\n'
            '\t\t\tif not okc then\n'
            '\t\t\t\tlocal fn = s.button.__fg_scripts and s.button.__fg_scripts["OnClick"]\n'
            '\t\t\t\tif fn then pcall(fn, s.button, "LeftButton") end\n'
            '\t\t\tend\n'
        )
        if old_click in text:
            text = text.replace(old_click, new_click, 1)
    # 15d. Bags: secureWindow ran a SecureHandler snippet (no-op on 1.12.1): Show/Hide the window directly.
    if addon_name == "ForeverGo_Touch" and 'local function secureWindow(frame, snippet)' in text:
        old_sw = '\tns.Secure:SetFrameRef("window", frame)\n\tns.Secure:Execute(snippet)\n'
        new_sw = (
            '\tif type(snippet) == "string" and string.find(snippet, ":Hide", 1, true) then\n'
            '\t\tif frame and frame.Hide then frame:Hide() end\n'
            '\telseif type(snippet) == "string" and string.find(snippet, ":Show", 1, true) then\n'
            '\t\tif frame and frame.Show then frame:Show() end\n'
            '\tend\n'
        )
        if old_sw in text:
            text = text.replace(old_sw, new_sw, 1)
    # 15e. Fishing key: the state-line snippet calls self:SetBinding; bind the key directly from the state-line hook.
    if addon_name == "ForeverGo_Fishing" and "FishingLine" in text and "local function feel(line)" in text:
        old_hook = '\tfeel(line)\n\tns.Context.Paint()\n\tns.BeaconRefresh()\nend)\n'
        new_hook = (
            '\tfeel(line)\n'
            '\tif SetBinding then pcall(SetBinding, KEY, line == "fish" and "CLICK ForeverGoFishingKey" or "INTERACTTARGET") end\n'
            '\tns.Context.Paint()\n\tns.BeaconRefresh()\nend)\n'
        )
        if old_hook in text:
            text = text.replace(old_hook, new_hook, 1)
    # 16. v24 post-pass: Bug 1 white-cog rail crash + lfg entry, Bug 2 interact target/macro protection and quest
    #     stepping on 1.12.1, and fishing reel key routed through the Lua interact proxy. Applied last so it overrides
    #     the earlier 10a/10b/15e patches and reproduces the hand-tested addons_1120 files exactly.
    if addon_name == "ForeverGo_Touch" and 'local PANELS = {' in text:
        for _old, _new in [
            ('-- LFT & PvP buttons live directly underneath the Minimap (Hud.lua) for 1-tap access.\n', '-- LFT & PvP buttons live directly underneath the Minimap (Hud.lua) for 1-tap access.\n\t{ id = "lfg", frame = "LFG", name = "组队", icon = [[Interface\\Icons\\INV_Misc_GroupNeedMore]], names = { "LFTMicroButton", "DFRLLFTMicroButton", "LFGMicroButton" } },\n'),
            ('local LABELS = { forevergo = "触控设置", quickoptions = "快捷选项", fishing = "钓鱼", character = "角色", spellbook = "法术书", professions = "专业技能", talents = "天赋", map = "世界地图", quest = "任务日志", social = "社交", gamemenu = "系统菜单" }\n', 'local LABELS = { forevergo = "触控设置", quickoptions = "快捷选项", fishing = "钓鱼", character = "角色", spellbook = "法术书", professions = "专业技能", talents = "天赋", map = "世界地图", quest = "任务日志", social = "社交", lfg = "组队查找", gamemenu = "系统菜单" }\n'),
            ('\t\tif not EXTRAS[id] or exists(spec.names) then\n', '\t\tif not spec then\n\t\t\tif railEntries[id] then railEntries[id]:Hide() end\n\t\telseif not EXTRAS[id] or exists(spec.names) then\n'),
        ]:
            if _old in text and _old != _new:
                text = text.replace(_old, _new, 1)
            elif _new not in text:
                raise RuntimeError('v24 patch 16 anchor missing in ForeverGo_Touch/Buttons.lua: ' + _old[:60])
    if addon_name == "ForeverGo_Touch" and 'function Context.QuestStep()' in text:
        for _old, _new in [
            ('local handled, npc = {}, nil\n', 'local handled, npc, lastPickedKey, lastPickedAt = {}, nil, nil, 0\n'),
            ('\tlocal guid = read(UnitGUID, "npc") or read(UnitGUID, "questnpc")\n', '\tlocal guid = read(UnitGUID, "npc") or read(UnitGUID, "questnpc")\n\tif not guid and UnitName then\n\t\tlocal ok, un = pcall(UnitName, "npc")\n\t\tif ok and un then guid = "name:" .. tostring(un) end\n\tend\n'),
            ('\t\tlocal id = select(5, GetAvailableQuestInfo(i)) or i\n\t\tif not (id and handled[id]) then return step("quest", AVAILABLE, { select = SelectAvailableQuest, value = i }) end\n\tend\n\tfor i = 1, GetNumActiveQuests() do\n\t\tlocal title, complete = GetActiveTitle(i)\n\t\tlocal aid = GetActiveQuestID and GetActiveQuestID(i)\n\t\tif not aid or aid == 0 then aid = title or i end\n\t\tif complete and handled[aid] ~= "turned" then return step("quest", ACTIVE, { select = SelectActiveQuest, value = i }) end\n', '\t\t-- WoW 1.12.1 uses GetAvailableTitle(index) (no questID return); deduplicate by title.\n\t\tlocal title\n\t\tif GetAvailableTitle then title = GetAvailableTitle(i)\n\t\telseif GetAvailableQuestInfo then title = GetAvailableQuestInfo(i) end\n\t\tlocal key = title or i\n\t\tif not handled[key] then return step("quest", AVAILABLE, { select = SelectAvailableQuest, value = i, titleKey = key }) end\n\tend\n\tfor i = 1, GetNumActiveQuests() do\n\t\tlocal title, complete = GetActiveTitle(i)\n\t\tlocal aid = (GetActiveQuestID and GetActiveQuestID(i)) or nil\n\t\tlocal key = (aid and aid ~= 0 and aid) or title or i\n\t\tif complete and handled[key] ~= "turned" and handled[title or i] ~= "turned" then\n\t\t\treturn step("quest", ACTIVE, { select = SelectActiveQuest, value = i, titleKey = title or key })\n\t\tend\n'),
            ('\t\tif not handled[quest.questID] then return step("quest", AVAILABLE, { select = C_GossipInfo.SelectAvailableQuest, value = quest.questID }) end\n\tend\n\tfor _, quest in ipairs(C_GossipInfo.GetActiveQuests() or {}) do\n\t\tif quest.isComplete and handled[quest.questID] ~= "turned" then\n\t\t\treturn step("quest", ACTIVE, { select = C_GossipInfo.SelectActiveQuest, value = quest.questID })\n', '\t\tlocal key = quest.title or quest.questID\n\t\tif not handled[key] and not handled[quest.questID] then\n\t\t\treturn step("quest", AVAILABLE, { select = C_GossipInfo.SelectAvailableQuest, value = quest.index or quest.questID, titleKey = key })\n\t\tend\n\tend\n\tfor _, quest in ipairs(C_GossipInfo.GetActiveQuests() or {}) do\n\t\tlocal key = quest.title or quest.questID\n\t\tif quest.isComplete and handled[key] ~= "turned" and handled[quest.questID] ~= "turned" then\n\t\t\treturn step("quest", ACTIVE, { select = C_GossipInfo.SelectActiveQuest, value = quest.index or quest.questID, titleKey = key })\n'),
            ('ns.Listen("QUEST_ACCEPTED", function(a, b) handled[b or a] = "accepted"; paintNext() end)\nns.Listen("QUEST_TURNED_IN", function(id) handled[id] = "turned"; paintNext() end)\n', 'ns.Listen("QUEST_ACCEPTED", function(a, b)\n\tif lastPickedKey and ((GetTime and GetTime() or 0) - lastPickedAt) < 60 then handled[lastPickedKey] = "accepted" end\n\tif type(a) == "string" then handled[a] = "accepted" end\n\tif type(b) == "string" or type(b) == "number" then handled[b] = "accepted" end\n\tpaintNext()\nend)\nns.Listen("QUEST_TURNED_IN", function(a, b)\n\tif lastPickedKey and ((GetTime and GetTime() or 0) - lastPickedAt) < 60 then handled[lastPickedKey] = "turned" end\n\tif type(a) == "string" or type(a) == "number" then handled[a] = "turned" end\n\tif type(b) == "string" or type(b) == "number" then handled[b] = "turned" end\n\tpaintNext()\nend)\n'),
            ('\t\tif InCombatLockdown() or not Context.QuestStep() then return end\n', '\t\tif InCombatLockdown() then return end\n\t\t-- For interact as well as quest steps: clear the attack/target macro so tapping the Loot/Interact icon never swings\n\t\t-- the weapon or re-targets an enemy underneath the cursor.\n\t\tif not (Context.QuestStep() or kind == "interact") then return end\n'),
            ('\t\tif down or mouse ~= "LeftButton" then return end\n', '\t\tif down or (mouse and mouse ~= "LeftButton") then return end\n\n\t\tif kind == "interact" and not Context.QuestStep() then\n\t\t\tif _fg_performInteract then _fg_performInteract() end\n\t\t\tpaintNext()\n\t\t\treturn\n\t\tend\n'),
            ('\t\tif s.select then s.select(s.value)\n', '\t\tif s.select then\n\t\t\tif s.titleKey then lastPickedKey, lastPickedAt = s.titleKey, (GetTime and GetTime() or 0) end\n\t\t\ts.select(s.value)\n'),
            ('\t\tif kind == "interact" and not Context.QuestStep() then\n\t\t\tif _fg_performInteract then _fg_performInteract() end\n\t\t\tpaintNext()\n\t\t\treturn\n\t\tend\n', '\t\tif kind == "interact" and not Context.QuestStep() then\n\t\t\tif _fg_performInteract then _fg_performInteract() end\n\t\t\tpaintNext()\n\t\t\treturn\n\t\tend\n'),
            ('local main, cleared, prior = ns.Wheel.main, false, nil\n', '''local main, cleared, prior = ns.Wheel.main, false, nil
local function syncAutoLootCVar()
\tif not SetCVar then return end
\tlocal on = ns.Get("autoLoot")
\tif on == nil then on = true end
\tpcall(SetCVar, "autoLootDefault", on and "1" or "0")
end
ns.Listen("FWT_SETTING", function(key) if key == "autoLoot" then syncAutoLootCVar() end end)
ns.Listen("FWT_READY", syncAutoLootCVar)
syncAutoLootCVar()
'''),
        ]:
            if _old in text and _old != _new:
                text = text.replace(_old, _new, 1)
            elif _new not in text:
                raise RuntimeError('v24 patch 16 anchor missing in ForeverGo_Touch/Context.lua: ' + _old[:60])
    if addon_name == "ForeverGo_Fishing" and 'local function feel(line)' in text:
        for _old, _new in [
            ('\tif SetBinding then pcall(SetBinding, KEY, line == "fish" and "CLICK ForeverGoFishingKey" or "INTERACTTARGET") end\n', '\tif line == "fish" then\n\t\tif SetBinding then pcall(SetBinding, KEY, "CLICK ForeverGoFishingKey") end\n\telseif _fg_setInteractBindingKey then\n\t\t_fg_setInteractBindingKey(KEY)\n\telseif SetBinding then\n\t\tpcall(SetBinding, KEY, "INTERACTTARGET")\n\tend\n'),
        ]:
            if _old in text and _old != _new:
                text = text.replace(_old, _new, 1)
            elif _new not in text:
                raise RuntimeError('v24 patch 16 anchor missing in ForeverGo_Fishing/Button.lua: ' + _old[:60])

    # 17. Lua 5.0 reuses one loop-control variable for all closures of a for loop and nils it at loop exit,
    #     unlike Lua 5.1 per-iteration closure upvalues. Shadow loop vars per iteration when body builds closures.
    from zhCN_literals import apply_zhCN_literals
    text = apply_zhCN_literals(text, addon_name, tokenize)
    text, _ = shadow_for_loop_vars(text)
    return text



# --- Lua 5.0 closure capture fix for for-loop variables ---
KEYWORDS = {"and","break","do","else","elseif","end","false","for","function","if","in","local","nil","not","or","repeat","return","then","true","until","while"}

def shadow_for_loop_vars(code):
    toks = [(i, k, t) for i, (k, t) in enumerate(tokenize(code)) if k not in ("ws", "cmt")]
    # positions in raw char offsets for insertion: find char offset of each token by re-tokenizing with tracking?
    # Simpler: rebuild string from original tokenize stream with insertion indices into token stream.
    raw_toks = list(tokenize(code))
    # map significant index -> raw index
    sig_raw = []
    for ri, (k, t) in enumerate(raw_toks):
        if k not in ("ws", "cmt"):
            sig_raw.append(ri)
    n = len(sig_raw)
    def txt(si): return raw_toks[sig_raw[si]][1]
    def kind(si): return raw_toks[sig_raw[si]][0]
    insert_after_raw = {}  # raw token index -> text to insert right after it

    si = 0
    while si < n:
        if kind(si) == "id" and txt(si) == "for":
            # gather loop var names
            j = si + 1
            vars_ = []
            ok_head = True
            while j < n:
                if kind(j) == "id" and txt(j) not in KEYWORDS:
                    vars_.append(txt(j))
                    j += 1
                    if j < n and kind(j) == "op" and txt(j) == ",":
                        j += 1
                        continue
                    break
                else:
                    ok_head = False
                    break
            if not ok_head or not vars_ or j >= n:
                si += 1
                continue
            tj = txt(j)
            if not ((kind(j) == "id" and tj == "in") or (kind(j) == "op" and tj == "=")):
                si += 1
                continue
            # find matching 'do' before body (scan forward tracking parens/braces, until 'do' keyword at depth 0 of parens)
            k = j + 1
            depth_paren = 0
            do_si = None
            while k < n:
                t = txt(k)
                if kind(k) in ("str", "cmt"): k += 1; continue
                if t in ("(", "[", "{"): depth_paren += 1
                elif t in (")", "]", "}"): depth_paren -= 1
                elif kind(k) == "id" and t == "do" and depth_paren == 0:
                    do_si = k; break
                elif kind(k) == "id" and t in ("function", "then"):
                    # expression list shouldn't have bare function without parens usually, but track as paren-like?
                    depth_paren += 1
                elif kind(k) == "id" and t == "end" and depth_paren > 0:
                    depth_paren -= 1
                k += 1
            if do_si is None:
                si += 1; continue
            # find matching end using block stack machine (seed with outer loop's own 'do' block)
            stack = ["outer_do"]
            e_si = None
            m = do_si + 1
            has_fn = False
            while m < n:
                t = txt(m)
                kd = kind(m)
                if kd == "id":
                    if t == "function":
                        stack.append("fn"); has_fn = True
                    elif t == "if":
                        stack.append("if")
                    elif t == "then":
                        if not stack or stack[-1] != "if":
                            stack.append("then")
                    elif t == "elseif":
                        # stack top should be 'if'; keep it
                        pass
                    elif t in ("for", "while"):
                        stack.append("loop_head")
                    elif t == "do":
                        if stack and stack[-1] == "loop_head":
                            stack.pop()
                        stack.append("do")
                    elif t == "end":
                        if stack: stack.pop()
                        if not stack:
                            e_si = m; break
                m += 1
            if has_fn and e_si is not None:
                # check if loop var is referenced inside body (optional, safe to shadow anyway when has_fn)
                # idempotency: skip if first significant token after 'do' already shadows first var
                first_local = (do_si + 1 < n and txt(do_si + 1) == "local" and do_si + 2 < n and txt(do_si + 2) == vars_[0])
                if not first_local:
                    decl = " local " + ", ".join(vars_) + " = " + ", ".join(vars_) + ";"
                    r_idx = sig_raw[do_si]
                    insert_after_raw[r_idx] = insert_after_raw.get(r_idx, "") + decl
            si = do_si + 1
            continue
        si += 1

    if not insert_after_raw:
        return code, 0
    out = []
    for ri, (k, t) in enumerate(raw_toks):
        out.append(t)
        if ri in insert_after_raw:
            out.append(insert_after_raw[ri])
    return "".join(out), len(insert_after_raw)



def main():
    os.makedirs(DST, exist_ok=True)
    for addon in ADDONS:
        sdir = os.path.join(SRC, addon)
        ddir = os.path.join(DST, addon)
        os.makedirs(ddir, exist_ok=True)
        for fn in sorted(os.listdir(sdir)):
            if fn == "Compat1142.lua":
                continue
            sp = os.path.join(sdir, fn)
            dp = os.path.join(ddir, fn)
            if os.path.isdir(sp):
                shutil.copytree(sp, dp, dirs_exist_ok=True)
                continue
            if not os.path.isfile(sp):
                continue
            if fn.endswith(".toc"):
                txt = open(sp, encoding="utf-8", errors="replace").read()
                txt = re.sub(r"^## Interface:.*$", "## Interface: 11200", txt, flags=re.M)
                txt = txt.replace("Compat1142.lua\n", "")
                if addon == "ForeverGo" and "Compat1120.lua" not in txt:
                    txt = txt.replace("Settings.lua\n", "Settings.lua\nCompat1120.lua\n")
                open(dp, "w", encoding="utf-8").write(txt)
            elif fn.endswith(".lua"):
                if fn == "Settings.lua":
                    shutil.copy2(sp, dp)
                else:
                    raw = open(sp, encoding="utf-8", errors="replace").read()
                    conv = transpile_lua(raw, addon)
                    open(dp, "w", encoding="utf-8").write(conv)
            else:
                shutil.copy2(sp, dp)
        if addon == "ForeverGo":
            with open(os.path.join(ddir, "Bindings.xml"), "w", encoding="utf-8", newline="\n") as bf:
                bf.write('<Bindings>\n  <Binding name="FOREVERGO_INTERACT" header="FOREVERGO">\n    if _fg_performInteract then _fg_performInteract(true) end\n  </Binding>\n</Bindings>\n')
    print("Ported 4 addons into", DST)


if __name__ == "__main__":
    main()
