#include <stdbool.h>
#include <stddef.h>
// The callback must copy the UTF-8 bytes before returning. It can run on any thread.
void office_start(void (*callback)(const char *, size_t));
void office_configure(bool enabled);
