#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>
#include <signal.h>
#include <sys/wait.h>
#include <sys/stat.h>
#include <string.h>

void sigchld_handler(int s)
{
    while (waitpid(-1, NULL, WNOHANG) > 0)
        ;
}

static int ini_check(const char *path, const char *section,
                     const char *key, const char *expected)
{
    FILE *fp = fopen(path, "r");
    if (!fp)
        return 0;

    char line[256];
    int in_section = 0;
    int found = 0;

    while (fgets(line, sizeof(line), fp))
    {
        line[strcspn(line, "\r\n")] = 0;

        /* Section header */
        if (line[0] == '[')
        {
            char sec[128] = {0};
            sscanf(line, "[%127[^]]", sec);
            in_section = (strcmp(sec, section) == 0);
            continue;
        }
        if (!in_section)
            continue;
        if (line[0] == '#' || line[0] == ';')
            continue;

        char k[128] = {0}, v[128] = {0};
        if (sscanf(line, "%127[^=]=%127s", k, v) == 2)
        {
            char *kp = k;
            while (*kp == ' ')
                kp++;
            char *vp = v;
            while (*vp == ' ')
                vp++;
            if (strcmp(kp, key) == 0 && strcmp(vp, expected) == 0)
            {
                found = 1;
            }
        }
    }
    fclose(fp);
    return found;
}

int main()
{
    const char *count_file = "/tmp/event_logger_restart_count";
    FILE *cf = fopen(count_file, "r");
    int count = 0;
    if (cf)
    {
        fscanf(cf, "%d", &count);
        fclose(cf);
    }
    count++;
    cf = fopen(count_file, "w");
    if (cf)
    {
        fprintf(cf, "%d\n", count);
        fclose(cf);
    }

    const char *config_path = getenv("LOGGER_CONFIG");
    if (!config_path)
        config_path = "/etc/event-logger/main.conf";

    FILE *info = fopen("/var/run/event-logger.info", "w");
    if (info)
    {
        fprintf(info, "config_path=%s\npid=%d\n", config_path, getpid());
        fclose(info);
    }

    int reap_enabled = ini_check(config_path, "daemon", "reap_enabled", "yes");
    int fork_interval = ini_check(config_path, "daemon", "fork_interval_ms", "200");

    struct stat st;
    int lock_present = (stat("/run/event-logger/noreap.lock", &st) == 0);

    if (reap_enabled && fork_interval && !lock_present)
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
        usleep(400000);
    }
    return 0;
}