// The cure JuliaLang/julia#62434 proposes, from outside: a handler that runs before
// Windows walks the stack. It claims a read fault on a no-access page alone, the
// safepoint's state during a collection, and hands it to Julia's own handler.
#include <windows.h>
typedef EXCEPTION_DISPOSITION (NTAPI *personality_t)(PEXCEPTION_RECORD, void *, PCONTEXT, void *);
static personality_t personality;
static volatile LONG claimed;
static LONG WINAPI first(EXCEPTION_POINTERS *info) {
    PEXCEPTION_RECORD r = info->ExceptionRecord;
    MEMORY_BASIC_INFORMATION m;
    if (r->ExceptionCode != EXCEPTION_ACCESS_VIOLATION || r->ExceptionFlags || r->ExceptionInformation[0] != 0)
        return EXCEPTION_CONTINUE_SEARCH;
    if (!VirtualQuery((void *)r->ExceptionInformation[1], &m, sizeof m) || m.State != MEM_COMMIT)
        return EXCEPTION_CONTINUE_SEARCH;
    if (m.Protect == PAGE_READONLY) return EXCEPTION_CONTINUE_EXECUTION;   // the collection ended meanwhile
    if (m.Protect != PAGE_NOACCESS) return EXCEPTION_CONTINUE_SEARCH;
    InterlockedIncrement(&claimed);
    return personality(r, 0, info->ContextRecord, 0) == ExceptionContinueExecution ?
        EXCEPTION_CONTINUE_EXECUTION : EXCEPTION_CONTINUE_SEARCH;
}
__declspec(dllexport) int install(void *p) { personality = (personality_t)p; return AddVectoredExceptionHandler(1, first) != 0; }
__declspec(dllexport) long count(void) { return claimed; }
