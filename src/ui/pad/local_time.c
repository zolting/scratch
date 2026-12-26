#include <stdint.h>
#include <time.h>

// Keep platform-specific timezone and daylight-saving rules out of layout.
int32_t scratch_local_minute(int64_t second) {
    time_t t = (time_t)second;
    struct tm local;
    if (!localtime_r(&t, &local)) return -1;
    return local.tm_hour * 60 + local.tm_min;
}

int32_t scratch_local_day(int64_t second) {
    time_t t = (time_t)second;
    struct tm local;
    if (!localtime_r(&t, &local)) return 0;
    return (local.tm_year + 1900) * 10000 + (local.tm_mon + 1) * 100 + local.tm_mday;
}
