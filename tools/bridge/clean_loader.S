/* ForeverGo 1.12 Touch - DXVK d3d9 proxy loader for ClassicAPI.
 *
 * Built ONLY in GitHub Actions (as --32 + ld -m i386pe, 32-bit PE).
 * Runtime role on the phone:
 *  1. WoW.exe loads d3d9.dll from the game root (G:\) via DXVK normally; our proxy takes its place
 *     and forwards every exported symbol to the renamed original DXVK d3d9_real.dll via EAT forwarders.
 *  2. DllMain (DLL_PROCESS_ATTACH) synchronously LoadLibraryW("ClassicAPI.dll") so ClassicAPI's own
 *     DllMain runs early (before WinMain parses config/command line), then starts a delayed worker
 *     thread which also calls ClassicAPI's exported idempotent Load() once for safety.
 */
    .text
    .globl _fg_dllmain
_fg_dllmain:
    pushl %ebp
    movl %esp, %ebp
    andl $-16, %esp              /* 16-byte stack alignment for Wine internal calls */
    cmpl $1, 12(%ebp)            /* 8(%ebp)=hinst, 12(%ebp)=reason, 16(%ebp)=reserved */
    jne .Ldllmain_done
    pushl 8(%ebp)
    call _DisableThreadLibraryCalls

    pushl $fg_lc_simple
    call _LoadLibraryW
    movl %eax, fg_capi_handle

    pushl $0                     /* lpThreadId = NULL */
    pushl $0                     /* dwCreationFlags = 0 */
    pushl $0                     /* lpParameter = NULL */
    pushl $_fg_worker            /* lpStartAddress */
    pushl $0                     /* dwStackSize = 0 */
    pushl $0                     /* lpThreadAttributes = NULL */
    call _CreateThread
    cmpl $0, %eax
    je .Ldllmain_done
    pushl %eax
    call _CloseHandle

.Ldllmain_done:
    movl $1, %eax                /* TRUE */
    leave                        /* movl %ebp, %esp; popl %ebp (undoes andl $-16) */
    ret $12

/* Background safety net: once ClassicAPI module is loaded, invoke its exported Load()
 * which internally runs EnsureInitialized() guarded by InterlockedCompareExchange. */
    .globl _fg_worker
_fg_worker:
    pushl %ebp
    movl %esp, %ebp
    andl $-16, %esp              /* 16-byte aligned before every call; counter lives in frame memory */
    subl $32, %esp
    movl $0, -4(%ebp)            /* retry counter (up to 5 tries, 2s apart) */
    pushl $4000                  /* 4 seconds after DllMain */
    call _Sleep

.Lworker_loop:
    cmpl $5, -4(%ebp)
    jge .Lworker_exit
    pushl $fg_lc_simple
    call _GetModuleHandleW
    cmpl $0, %eax
    jne .Lworker_have_mod
    pushl $2000
    call _Sleep
    incl -4(%ebp)
    jmp .Lworker_loop

.Lworker_have_mod:
    pushl $fg_lc_loadfn
    pushl %eax
    call _GetProcAddress
    cmpl $0, %eax
    je .Lworker_exit
    call *%eax                   /* ClassicAPI!Load() -> DWORD */

.Lworker_exit:
    xorl %eax, %eax
    leave
    ret $4                       /* LPTHREAD_START_ROUTINE is stdcall (1 arg = 4 bytes) */

/* Data strings (UTF-16LE for W APIs, ASCII for GetProcAddress).
 * Kept in .rodata (NOT at start of .edata, which ld reserves for export directory). */
    .section .rodata,"a",@progbits
    .align 2
fg_lc_simple:
    .short 0x0043, 0x006c, 0x0061, 0x0073, 0x0073, 0x0069, 0x0063, 0x0041, 0x0050, 0x0049, 0x002e, 0x0064, 0x006c, 0x006c, 0x0000
fg_lc_loadfn:
    .asciz "Load"

    .data
    .align 4
fg_capi_handle:
    .long 0

/* Placeholder export bodies for the 18 DXVK exports.
 * patch_eat.py rewrites every EAT slot into a "d3d9_real.<name>" forwarder RVA,
 * so these stubs are never executed at runtime. */
    .text
    .macro EXPORT_STUB name
    .globl \name
\name:
    ret
    .endm

    EXPORT_STUB _Direct3DShaderValidatorCreate9
    EXPORT_STUB _PSGPError
    EXPORT_STUB _PSGPSampleTexture
    EXPORT_STUB _D3DPERF_BeginEvent
    EXPORT_STUB _D3DPERF_EndEvent
    EXPORT_STUB _D3DPERF_GetStatus
    EXPORT_STUB _D3DPERF_QueryRepeatFrame
    EXPORT_STUB _D3DPERF_SetMarker
    EXPORT_STUB _D3DPERF_SetOptions
    EXPORT_STUB _D3DPERF_SetRegion
    EXPORT_STUB _DebugSetLevel
    EXPORT_STUB _DebugSetMute
    EXPORT_STUB _Direct3D9EnableMaximizedWindowedModeShim
    EXPORT_STUB _Direct3DCreate9
    EXPORT_STUB _Direct3DCreate9Ex
    EXPORT_STUB _Direct3D9ForceHybridEnumeration
    EXPORT_STUB _Direct3DCreate9On12
    EXPORT_STUB _Direct3DCreate9On12Ex
