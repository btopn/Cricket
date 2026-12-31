// Read only physical footprint for two already running macOS processes.
// clang -O2 Benchmark/idle.c -o .build/idle
#include <libproc.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/resource.h>
#include <unistd.h>

int main(int argc, char **argv) {
    if (argc != 3) return 2;
    int pids[] = {atoi(argv[1]), atoi(argv[2])};
    puts("sample,cricket_bytes,superwhisper_bytes");
    for (int i = 0; i < 120; ++i) {
        printf("%d", i);
        for (int j = 0; j < 2; ++j) {
            struct rusage_info_v4 info = {0};
            if (proc_pid_rusage(pids[j], RUSAGE_INFO_V4, (rusage_info_t *)&info)) return 1;
            printf(",%llu", info.ri_phys_footprint);
        }
        puts("");
        fflush(stdout);
        usleep(500000);
    }
}
