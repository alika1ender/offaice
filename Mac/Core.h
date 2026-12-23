#include <stdbool.h>
#include <stddef.h>
// Callbacks must copy the UTF-8 bytes before returning. They can run on any thread.
void office_start(void (*callback)(const char *, size_t));
void office_configure(bool enabled);
void office_history(void (*callback)(const char *, size_t));
void office_report(void (*callback)(const char *, size_t));
// The decision is a PermissionRequest JSON object. NULL leaves the question to Claude Code.
void office_answer(const char *id, const char *decision);
