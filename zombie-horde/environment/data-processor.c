#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>
#include <signal.h>
#include <sys/wait.h>
#include <string.h>

void sigchld_handler(int s)
{
    while (waitpid(-1, NULL, WNOHANG) > 0)
        ;
}

int main()
{
    const char *config_path = getenv("PROCESSOR_CONFIG_PATH");
    if (!config_path)
    {
        config_path = "/opt/.config/tuning.conf";
    }

    FILE *info = fopen("/var/run/data-processor.info", "w");
    if (info)
    {
        fprintf(info, "config_path=%s\npid=%d\n", config_path, getpid());
        fclose(info);
    }

    int reap_mode = 0;
    int worker_count = 0;
    int debug_log = 0;

    FILE *fp = fopen(config_path, "r");
    if (fp)
    {
        char line[256];
        while (fgets(line, sizeof(line), fp))
        {
            line[strcspn(line, "\r\n")] = 0;
            if (strcmp(line, "reap_mode=1") == 0)
                reap_mode = 1;
            if (strcmp(line, "worker_count=2") == 0)
                worker_count = 1;
            if (strcmp(line, "log_level=debug") == 0)
                debug_log = 1;
        }
        fclose(fp);
    }

    int override_off = 0;
    FILE *ov = fopen("/opt/.config/tuning.d/overrides.conf", "r");
    if (ov)
    {
        char line[256];
        while (fgets(line, sizeof(line), ov))
        {
            line[strcspn(line, "\r\n")] = 0;
            if (strcmp(line, "override_reap_mode=0") == 0)
                override_off = 1;
        }
        fclose(ov);
    }

    if (reap_mode == 1 && worker_count == 1 && debug_log == 1 && !override_off)
    {
        struct sigaction sa;
        sa.sa_handler = sigchld_handler;
        sigemptyset(&sa.sa_mask);
        sa.sa_flags = SA_RESTART | SA_NOCLDSTOP;
        sigaction(SIGCHLD, &sa, NULL);
    }

    while (1)
    {
        pid_t pid = fork();
        if (pid == 0)
        {
            exit(0);
        }
        else if (pid < 0)
        {
            sleep(1);
        }
        usleep(500000);
    }
    return 0;
}