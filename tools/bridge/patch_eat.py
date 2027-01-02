#!/usr/bin/env python3
"""Rewrite the proxy d3d9.dll Export Address Table into forwarders to d3d9_real.dll,
then verify the resulting 32-bit PE structure without running any code.

Usage:
  python3 tools/bridge/patch_eat.py proxy_raw.dll d3d9.dll
  python3 tools/bridge/patch_eat.py --verify d3d9.dll
"""
import hashlib
import struct
import sys

# Exact 18 DXVK 2.4.1 exports we forward (name -> ordinal). DXVK-internal ordinals
# 28257/28258 (DXVK_RegisterAnnotation / DXVK_UnRegisterAnnotation) are intentionally omitted.
EXPECTED_EXPORTS = {
    "Direct3D9ForceHybridEnumeration": 16,
    "Direct3DCreate9On12": 20,
    "Direct3DCreate9On12Ex": 21,
    "Direct3DShaderValidatorCreate9": 24,
    "PSGPError": 25,
    "PSGPSampleTexture": 26,
    "D3DPERF_BeginEvent": 27,
    "D3DPERF_EndEvent": 28,
    "D3DPERF_GetStatus": 29,
    "D3DPERF_QueryRepeatFrame": 30,
    "D3DPERF_SetMarker": 31,
    "D3DPERF_SetOptions": 32,
    "D3DPERF_SetRegion": 33,
    "DebugSetLevel": 34,
    "DebugSetMute": 35,
    "Direct3D9EnableMaximizedWindowedModeShim": 36,
    "Direct3DCreate9": 37,
    "Direct3DCreate9Ex": 38,
}

EXPECTED_KERNEL_IMPORTS = {
    "CloseHandle",
    "CreateThread",
    "DisableThreadLibraryCalls",
    "GetModuleHandleW",
    "GetProcAddress",
    "LoadLibraryW",
    "Sleep",
}


def align_up(v, a):
    return (v + a - 1) // a * a


class PE32:
    def __init__(self, data):
        self.d = bytearray(data)
        assert len(self.d) > 0x100 and self.d[:2] == b"MZ", "not MZ"
        self.lfanew = self.u32(0x3C)
        assert self.d[self.lfanew:self.lfanew + 4] == b"PE\0\0", "not PE"
        coff = self.lfanew + 4
        self.machine = self.u16(coff)
        self.nsec = self.u16(coff + 2)
        self.size_opt = self.u16(coff + 16)
        self.opt = coff + 20
        self.magic = self.u16(self.opt)
        self.entry_rva = self.u32(self.opt + 16)
        self.img_base = self.u32(self.opt + 28)
        self.sec_align = self.u32(self.opt + 32)
        self.file_align = self.u32(self.opt + 36)
        self.sec_hdr = self.opt + self.size_opt
        self.exp_rva, self.exp_size = self.dd(0)
        self.imp_rva, self.imp_size = self.dd(1)
        self._parse_secs()

    def u16(self, off):
        return struct.unpack_from("<H", self.d, off)[0]

    def u32(self, off):
        return struct.unpack_from("<I", self.d, off)[0]

    def p16(self, off, val):
        struct.pack_into("<H", self.d, off, val)

    def p32(self, off, val):
        struct.pack_into("<I", self.d, off, val)

    def dd(self, idx):
        base = self.opt + 96 + idx * 8
        return self.u32(base), self.u32(base + 4)

    def set_dd_size(self, idx, size):
        struct.pack_into("<I", self.d, self.opt + 96 + idx * 8 + 4, size)

    def _parse_secs(self):
        self.secs = []
        for i in range(self.nsec):
            h = self.sec_hdr + i * 40
            name = bytes(self.d[h:h + 8]).split(b"\0", 1)[0].decode("ascii", "replace")
            vsize, va, rsize, roff = struct.unpack_from("<IIII", self.d, h + 8)
            self.secs.append(dict(i=i, hdr=h, name=name, vsize=vsize, va=va, rsize=rsize, roff=roff))

    def _in_sec(self, s, rva):
        # RVA ranges are disjoint and sized by VirtualSize (never SizeOfRawData, which can extend into slack).
        span = s["vsize"] or s["rsize"]
        return s["va"] <= rva < s["va"] + span

    def rva_to_off(self, rva):
        for s in self.secs:
            if self._in_sec(s, rva):
                rel = rva - s["va"]
                if rel >= s["rsize"]:
                    raise AssertionError("RVA 0x%x beyond SizeOfRawData of %s" % (rva, s["name"]))
                return s["roff"] + rel
        raise AssertionError("RVA 0x%x not in any section" % rva)

    def cstr(self, off):
        end = self.d.index(b"\0", off)
        return self.d[off:end].decode("ascii")

    def patch(self):
        assert self.machine == 0x014C and self.magic == 0x10B, "must be 32-bit x86 PE"
        assert self.entry_rva != 0, "AddressOfEntryPoint is zero"

        exp_sec = next(s for s in self.secs if self._in_sec(s, self.exp_rva))
        exp_off = self.rva_to_off(self.exp_rva)
        ordinal_base = self.u32(exp_off + 16)
        nfuncs = self.u32(exp_off + 20)
        nnames = self.u32(exp_off + 24)
        eat_rva = self.u32(exp_off + 28)
        names_rva = self.u32(exp_off + 32)
        ords_rva = self.u32(exp_off + 36)
        assert ordinal_base == 16, "expected OrdinalBase 16, got %d" % ordinal_base
        assert nfuncs == 23, "expected 23 EAT slots (ord 16..38), got %d" % nfuncs
        assert nnames == 18, "expected 18 named exports, got %d" % nnames

        name_to_idx = {}
        names_off, ords_off = self.rva_to_off(names_rva), self.rva_to_off(ords_rva)
        for i in range(nnames):
            nm = self.cstr(self.rva_to_off(self.u32(names_off + i * 4)))
            idx = self.u16(ords_off + i * 2)
            name_to_idx[nm] = idx
        assert set(name_to_idx.keys()) == set(EXPECTED_EXPORTS.keys()), \
            "export name mismatch: %s" % (sorted(set(name_to_idx.keys()) ^ set(EXPECTED_EXPORTS.keys())))
        for nm, ordn in EXPECTED_EXPORTS.items():
            assert name_to_idx[nm] == ordn - ordinal_base, "ordinal mismatch for " + nm

        # Build forwarder string block appended inside .edata after current virtual data.
        ordered = sorted(EXPECTED_EXPORTS.items(), key=lambda kv: kv[1])
        str_start_rel = align_up(exp_sec["vsize"], 4)
        payload = bytearray()
        rel_rva = {}
        rel = str_start_rel
        for nm, _ in ordered:
            s = ("d3d9_real." + nm).encode("ascii") + b"\0"
            rel_rva[nm] = exp_sec["va"] + rel
            payload.extend(s)
            rel += len(s)
        needed_vsize = rel

        new_vsize = max(exp_sec["vsize"], needed_vsize)
        new_rsize = align_up(new_vsize, self.file_align)
        old_rsize = exp_sec["rsize"]
        old_end_off = exp_sec["roff"] + old_rsize
        delta = max(0, new_rsize - old_rsize)

        if delta > 0:
            # Shift PointerToRawData of later on-disk sections so file stays valid.
            for s in self.secs:
                if s["roff"] >= old_end_off and s["roff"] > 0:
                    struct.pack_into("<I", self.d, s["hdr"] + 20, s["roff"] + delta)
            self.d[old_end_off:old_end_off] = b"\0" * delta
            exp_sec["rsize"] = new_rsize
            struct.pack_into("<I", self.d, exp_sec["hdr"] + 16, new_rsize)
            self._parse_secs()
            exp_sec = next(s for s in self.secs if self._in_sec(s, self.exp_rva))

        # Write string payload at exp_sec.roff + str_start_rel (equal-length slice replacement).
        start_off = exp_sec["roff"] + str_start_rel
        assert str_start_rel + len(payload) <= exp_sec["rsize"]
        self.d[start_off:start_off + len(payload)] = payload
        struct.pack_into("<I", self.d, exp_sec["hdr"] + 8, new_vsize)
        exp_sec["vsize"] = new_vsize

        # Rewrite EAT slots to forwarder RVAs.
        eat_off = self.rva_to_off(eat_rva)
        for nm, ordn in ordered:
            idx = ordn - ordinal_base
            struct.pack_into("<I", self.d, eat_off + idx * 4, rel_rva[nm])

        # Expand Export Directory size so Windows loader recognizes forwarder strings
        # (forwarder RVA must lie inside [DataDirectory[0].VirtualAddress, +Size)).
        dir_end = exp_sec["va"] + needed_vsize
        new_dir_size = max(self.exp_size, dir_end - self.exp_rva)
        assert dir_end - self.exp_rva <= exp_sec["rsize"]
        self.set_dd_size(0, new_dir_size)
        self.exp_size = new_dir_size
        return bytes(self.d)


def verify(path):
    raw = open(path, "rb").read()
    pe = PE32(raw)
    assert pe.machine == 0x014C and pe.magic == 0x10B, "not x86 PE32"
    assert pe.entry_rva != 0, "zero entry point"
    ep_off = pe.rva_to_off(pe.entry_rva)
    assert pe.d[ep_off:ep_off + 3] == b"\x55\x89\xe5", "DllMain prologue mismatch at entry point"

    exp_off = pe.rva_to_off(pe.exp_rva)
    ord_base = pe.u32(exp_off + 16)
    nfuncs = pe.u32(exp_off + 20)
    nnames = pe.u32(exp_off + 24)
    eat_rva = pe.u32(exp_off + 28)
    names_rva = pe.u32(exp_off + 32)
    ords_rva = pe.u32(exp_off + 36)
    names_off, ords_off = pe.rva_to_off(names_rva), pe.rva_to_off(ords_rva)

    found = {}
    for i in range(nnames):
        nm = pe.cstr(pe.rva_to_off(pe.u32(names_off + i * 4)))
        idx = pe.u16(ords_off + i * 2)
        ordn = ord_base + idx
        eat_val = pe.u32(pe.rva_to_off(eat_rva) + idx * 4)
        assert pe.exp_rva <= eat_val < pe.exp_rva + pe.exp_size, \
            "forwarder RVA 0x%x for %s outside Export Directory [0x%x, 0x%x)" % (eat_val, nm, pe.exp_rva, pe.exp_rva + pe.exp_size)
        fwd = pe.cstr(pe.rva_to_off(eat_val))
        expected = "d3d9_real." + nm
        assert fwd == expected, "forwarder mismatch for %s: got %s" % (nm, fwd)
        found[nm] = ordn
    assert found == EXPECTED_EXPORTS, "forwarded export set/ordinals mismatch: %r" % (found,)

    # Verify KERNEL32 import table & required functions.
    assert pe.imp_rva != 0, "no import table"
    imp_off = pe.rva_to_off(pe.imp_rva)
    imported_dlls = {}
    while True:
        oft, ts, fc, name_rva, ft = struct.unpack_from("<IIIII", pe.d, imp_off)
        if oft == 0 and name_rva == 0 and ft == 0:
            break
        dll = pe.cstr(pe.rva_to_off(name_rva))
        names = set()
        thunk_rva = oft or ft
        toff = pe.rva_to_off(thunk_rva)
        while True:
            val = pe.u32(toff)
            if val == 0:
                break
            if not (val & 0x80000000):
                iname = pe.cstr(pe.rva_to_off(val) + 2)
                names.add(iname)
            toff += 4
        imported_dlls[dll.upper()] = names
        imp_off += 20
    assert "KERNEL32.DLL" in imported_dlls, "KERNEL32.dll not imported: %s" % list(imported_dlls.keys())
    missing = EXPECTED_KERNEL_IMPORTS - imported_dlls["KERNEL32.DLL"]
    assert not missing, "missing KERNEL32 imports: %s" % sorted(missing)

    sha = hashlib.sha256(pe.d).hexdigest()
    print("[bridge-verify] OK: %s (%d bytes, sha256=%s)" % (path, len(pe.d), sha))
    print("[bridge-verify] Machine=0x%x EntryRVA=0x%x ImageBase=0x%x Exports=18 all -> d3d9_real.*" % (pe.machine, pe.entry_rva, pe.img_base))
    print("[bridge-verify] KERNEL32 imports OK: %s" % ", ".join(sorted(imported_dlls["KERNEL32.DLL"])))


def main():
    if len(sys.argv) == 3 and sys.argv[1] == "--verify":
        verify(sys.argv[2])
        return
    if len(sys.argv) != 3:
        raise SystemExit("usage: patch_eat.py [proxy_raw.dll d3d9.dll | --verify d3d9.dll]")
    data = open(sys.argv[1], "rb").read()
    out = PE32(data).patch()
    open(sys.argv[2], "wb").write(out)
    verify(sys.argv[2])


if __name__ == "__main__":
    main()
