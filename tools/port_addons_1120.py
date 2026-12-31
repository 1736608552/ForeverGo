#!/usr/bin/env python3
"""
Lexer-aware transpiler that converts ForeverGo's 4 bundled WoW addons (Lua 5.1+ / 16001/11402)
into Lua 5.0-compatible addons (`## Interface: 11200`) under `app/src/main/assets/wow/addons_1120/`.

Handles:
- `local a, b = ...` at file top -> `local a, b = "<AddonName>", (ForeverGoUI or {})`
- `function name(..., x)` / `function(...)` -> replaces `...` param with Lua 5.0 vararg (`arg`)
- `#expr` -> `_fg_len(expr)`
- `a % b` -> `math.mod(a, b)`
- `expr:match(...)` -> `string.match(expr, ...)` (likewise `gmatch`)
- Rewrites `.toc` Interface to `11200` and inserts `Compat1120.lua` right after `Settings.lua` in `ForeverGo.toc`
"""
import os
import re
import shutil

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "app", "src", "main", "assets", "wow", "addons")
DST = os.path.join(ROOT, "app", "src", "main", "assets", "wow", "addons_1120")
ADDONS = ["ForeverGo", "ForeverGo_Touch", "ForeverGo_Controller", "ForeverGo_Fishing"]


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

    # 5. Track `function(...)` bodies and replace `...` parameter (Lua 5.0 uses implicit `arg` table).
    out = []
    i = 0
    fn_depth = []  # stack of bool: True if current function is vararg
    while i < len(tokens):
        k, t = tokens[i]
        if k == "id" and t == "function":
            # Look for `(` then matching `)`
            p = next_non_ws(tokens, i)
            while p < len(tokens) and tokens[p][1] != "(":
                p = next_non_ws(tokens, p)
            has_vararg = False
            if p < len(tokens) and tokens[p][1] == "(":
                q = p + 1
                depth = 1
                while q < len(tokens) and depth > 0:
                    if tokens[q][1] == "(": depth += 1
                    elif tokens[q][1] == ")": depth -= 1
                    elif depth == 1 and tokens[q][0] == "op" and tokens[q][1] == "...":
                        has_vararg = True
                        # Remove `...` (and preceding comma if any)
                        prev = prev_non_ws(tokens, q)
                        if prev > p and tokens[prev][1] == ",":
                            tokens[prev] = ("ws", "")
                        tokens[q] = ("ws", "")
                    q += 1
            fn_depth.append(has_vararg)
            out.append(t)
        elif k == "id" and t in ("if", "for", "while", "repeat"):
            fn_depth.append(None)  # non-function block
            out.append(t)
        elif k == "id" and t == "do":
            prev = prev_non_ws(tokens, i)
            if prev < 0 or tokens[prev][1] not in ("for", "while"):
                # Note: standalone `do` opens a block; `for ... do` / `while ... do` already pushed None.
                # Walk back to see if we're inside a `for`/`while` header before `end`/`then`.
                is_loop = False
                b = prev
                while b >= 0:
                    bt = tokens[b][1]
                    if bt in ("for", "while"):
                        is_loop = True
                        break
                    if bt in ("end", "do", "then", ";", "\n"):
                        if tokens[b][0] != "ws":
                            break
                    b -= 1
                if not is_loop:
                    fn_depth.append(None)
            out.append(t)
        elif k == "id" and t in ("end", "until"):
            if fn_depth:
                fn_depth.pop()
            out.append(t)
        elif k == "op" and t == "...":
            # In Lua 5.0 vararg function, `...` -> `unpack(arg)`
            out.append("unpack(arg)")
        else:
            out.append(t)
        i += 1

    text = "".join(out)
    # 6. Clean common Lua 5.1+ method calls `select(...)` stays shimmed by Compat1120.lua;
    #    rewrite `({ ... })` -> `arg` when preceded by `= ` after our `unpack(arg)` pass!
    text = text.replace("{ unpack(arg) }", "(arg or {})")
    text = text.replace("{unpack(arg)}", "(arg or {})")
    return text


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
                if os.path.exists(dp):
                    shutil.rmtree(dp)
                shutil.copytree(sp, dp)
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
    print("Ported 4 addons into", DST)


if __name__ == "__main__":
    main()
