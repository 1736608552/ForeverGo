#!/usr/bin/env bash
# Runs ONLY on GitHub Actions (ubuntu-latest). Compiles the 32-bit proxy d3d9.dll,
# patches EAT into d3d9_real forwarders, verifies PE structure, downloads the official
# ClassicAPI v1.27.9 DLL (pinned sha256), verifies its export table, and packages
# ForeverGo-Interact-Bridge-$TAG.zip for the game's root folder (G:\).
set -euo pipefail

TAG="${TAG:-$(basename "$(pwd)")}"
WORKSPACE="${GITHUB_WORKSPACE:-$(pwd)}"
cd "$WORKSPACE"

BUILD_DIR="build/bridge"
STAGE_DIR="dist-bridge/stage"
OUT_ZIP="dist/ForeverGo-Interact-Bridge-${TAG}.zip"
mkdir -p "$BUILD_DIR" "$STAGE_DIR" dist

MINGW_PREFIX="i686-w64-mingw32"
AS_BIN="${MINGW_PREFIX}-as"
LD_BIN="${MINGW_PREFIX}-ld"
DLLTOOL_BIN="${MINGW_PREFIX}-dlltool"
OBJDUMP_BIN="${MINGW_PREFIX}-objdump"
for b in "$AS_BIN" "$LD_BIN" "$DLLTOOL_BIN"; do command -v "$b" >/dev/null || { echo "missing $b"; exit 1; }; done

echo "== Toolchain (MinGW PE cross binutils) =="
"$AS_BIN" --version | head -n1
"$LD_BIN" -V | head -n2

echo "== 1. KERNEL32 import library via dlltool (links real kernel32.dll imports, nothing extra shipped) =="
"$DLLTOOL_BIN" -m i386 -d tools/bridge/k32.def -D KERNEL32.dll -l "$BUILD_DIR/libkernel32.a"
"$LD_BIN" --version >/dev/null

echo "== 2. Build proxy d3d9.dll and rewrite EAT to d3d9_real forwarders =="
"$AS_BIN" --32 -o "$BUILD_DIR/clean_loader.o" tools/bridge/clean_loader.S
LD_LOG="$BUILD_DIR/ld.log"
"$LD_BIN" -m i386pe --shared --subsystem windows --entry _fg_dllmain --enable-stdcall-fixup \
  --image-base 0x10000000 --file-alignment 0x1000 --section-alignment 0x1000 \
  -o "$BUILD_DIR/proxy_raw.dll" \
  "$BUILD_DIR/clean_loader.o" "$BUILD_DIR/libkernel32.a" tools/bridge/d3d9_keep.def 2>"$LD_LOG" || { cat "$LD_LOG"; exit 1; }
cat "$LD_LOG"
if grep -qi "cannot find entry symbol" "$LD_LOG"; then echo "entry symbol _fg_dllmain not found"; exit 1; fi

python3 tools/bridge/patch_eat.py "$BUILD_DIR/proxy_raw.dll" "$STAGE_DIR/d3d9.dll"
python3 tools/bridge/patch_eat.py --verify "$STAGE_DIR/d3d9.dll"
"$OBJDUMP_BIN" -p "$STAGE_DIR/d3d9.dll" | sed -n '/Export Tables/,/Import Tables/p' | head -n 60 || true

echo "== 3. Download official ClassicAPI v1.27.9 and verify sha256 + export table =="
CAPI_VERSION="v1.27.9"
CAPI_SHA256="d83a52d09a8942a5e94a81c639d3f40cd902f4a5ae276693dfc70080cb5bc506"
curl -fL --http1.1 --retry 10 --retry-all-errors --connect-timeout 20 --max-time 300 \
  -o "$STAGE_DIR/ClassicAPI.dll" \
  "https://github.com/brues-code/ClassicAPI/releases/download/${CAPI_VERSION}/ClassicAPI.dll"
echo "${CAPI_SHA256}  ${STAGE_DIR}/ClassicAPI.dll" | sha256sum -c -
python3 - "$STAGE_DIR/ClassicAPI.dll" <<'PY'
import sys
sys.path.insert(0, "tools/bridge")
from patch_eat import PE32
pe = PE32(bytearray(open(sys.argv[1], "rb").read()))
assert pe.machine == 0x14C and pe.magic == 0x10B, "ClassicAPI.dll must be x86 PE32"
exp_off = pe.rva_to_off(pe.exp_rva)
n = pe.u32(exp_off + 24)
names_rva = pe.u32(exp_off + 32)
names_off = pe.rva_to_off(names_rva)
names = set()
for i in range(n):
    names.add(pe.cstr(pe.rva_to_off(pe.u32(names_off + i * 4))))
assert "Load" in names, "ClassicAPI.dll missing Load export: %r" % sorted(names)
print("[capi-verify] OK: x86 PE32, %d exports, exports 'Load', size %d" % (n, len(pe.d)))
PY

cp tools/bridge/安装说明.txt "$STAGE_DIR/安装说明.txt"
cat > "$STAGE_DIR/ClassicAPI-来源与GPL许可.txt" <<'EOF'
ClassicAPI.dll 来源与许可说明（GPL v3 or later）
================================================

1. 本文件来自官方作者 brues-code 的正式发布页（未做任何修改、未重新编译）：
   - 项目主页：https://github.com/brues-code/ClassicAPI
   - 版本标签：v1.27.9
   - 官方下载直链：https://github.com/brues-code/ClassicAPI/releases/download/v1.27.9/ClassicAPI.dll
   - 文件大小：4,945,920 字节
   - 官方公布 SHA256：d83a52d09a8942a5e94a81c639d3f40cd902f4a5ae276693dfc70080cb5bc506
   - 许可证：GNU General Public License v3.0 or later

2. 对应源代码（Corresponding Source，GPL v3 第 6 条书面提供）：
   - 与该二进制对应的官方完整源码树：
     https://github.com/brues-code/ClassicAPI/tree/v1.27.9
   - 源码归档（tar.gz）：
     https://github.com/brues-code/ClassicAPI/archive/refs/tags/v1.27.9.tar.gz
   - 构建方法见源码 README（CMake 3.10+ + MSVC Win32，-DCLASSICAPI_TAG=v1.27.9）。
   - 若上述链接将来失效，可通过 https://github.com/brues-code/ClassicAPI/issues
     向作者或向 ForeverGo 本仓库提交 issue 索取对应版本的完整源码。

3. ForeverGo 桥接代理 d3d9.dll 是本仓库自研代码，源码位于 ForeverGo 仓库的
   tools/bridge/ 目录（clean_loader.S、k32.def、d3d9_keep.def、patch_eat.py），
   由 GitHub Actions 公开流水线自动编译并附带本 zip 发布。

4. 本桥接包为免费社区技术整合，不提供任何商业担保。ClassicAPI 官方推荐的
   加载器为 VanillaFixes；本包提供免 VanillaFixes 的 d3d9 代理加载方式。
EOF

(cd "$STAGE_DIR" && zip -q -X "$WORKSPACE/$OUT_ZIP" d3d9.dll ClassicAPI.dll 安装说明.txt ClassicAPI-来源与GPL许可.txt)
ls -lh "$OUT_ZIP"
python3 - "$OUT_ZIP" <<'PY'
import sys, zipfile, hashlib
z = zipfile.ZipFile(sys.argv[1])
names = sorted(z.namelist())
assert names == sorted(["d3d9.dll", "ClassicAPI.dll", "安装说明.txt", "ClassicAPI-来源与GPL许可.txt"]), names
for n in names:
    assert z.testzip() is None
print("[zip-verify] OK:", names)
PY
