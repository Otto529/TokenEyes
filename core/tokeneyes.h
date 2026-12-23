#pragma once
#ifdef __cplusplus
extern "C" {
#endif
// UTF-8 JSON, NUL terminated. Returns NULL for invalid requests.
// Release each non-NULL result exactly once with tokeneyes_free.
char *tokeneyes_read(const char *request);
void tokeneyes_free(char *result);
// 1 = newer release, 0 = current or ahead, -1 = invalid version.
int tokeneyes_update_available(const char *current, const char *latest);
#ifdef __cplusplus
}
#endif
