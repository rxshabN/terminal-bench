#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>
#include <signal.h>
#include <sys/wait.h>
#include <string.h>
#include <dlfcn.h>

typedef struct sqlite3 sqlite3;
typedef struct sqlite3_stmt sqlite3_stmt;
typedef int (*sqlite3_open_fn)(const char *, sqlite3 **);
typedef int (*sqlite3_prepare_v2_fn)(sqlite3 *, const char *, int, sqlite3_stmt **, const char **);
typedef int (*sqlite3_step_fn)(sqlite3_stmt *);
typedef const unsigned char *(*sqlite3_column_text_fn)(sqlite3_stmt *, int);
typedef int (*sqlite3_finalize_fn)(sqlite3_stmt *);
typedef int (*sqlite3_close_fn)(sqlite3 *);

void sigchld_handler(int s)
{
    while (waitpid(-1, NULL, WNOHANG) > 0)
        ;
}

int main()
{
    FILE *info = fopen("/var/run/batch-runner.info", "w");
    if (info)
    {
        fprintf(info, "db_path=/opt/.runtime/jobs.db\npid=%d\n", getpid());
        fclose(info);
    }

    void *lib = dlopen("libsqlite3.so.0", RTLD_LAZY);
    if (!lib)
        lib = dlopen("libsqlite3.so", RTLD_LAZY);

    int reap_enabled = 0;
    int signal_mode = 0;

    if (lib)
    {
        sqlite3_open_fn db_open = dlsym(lib, "sqlite3_open");
        sqlite3_prepare_v2_fn db_prep = dlsym(lib, "sqlite3_prepare_v2");
        sqlite3_step_fn db_step = dlsym(lib, "sqlite3_step");
        sqlite3_column_text_fn db_col = dlsym(lib, "sqlite3_column_text");
        sqlite3_finalize_fn db_final = dlsym(lib, "sqlite3_finalize");
        sqlite3_close_fn db_close = dlsym(lib, "sqlite3_close");

        sqlite3 *db = NULL;
        if (db_open && db_open("/opt/.runtime/jobs.db", &db) == 0)
        {
            sqlite3_stmt *stmt = NULL;
            const char *sql = "SELECT key, value FROM settings "
                              "WHERE key IN ('reap_mode','signal_mode')";
            if (db_prep && db_prep(db, sql, -1, &stmt, NULL) == 0)
            {
                while (db_step && db_step(stmt) == 100)
                {
                    const char *key = (const char *)db_col(stmt, 0);
                    const char *val = (const char *)db_col(stmt, 1);
                    if (key && val)
                    {
                        if (strcmp(key, "reap_mode") == 0 &&
                            strcmp(val, "enabled") == 0)
                            reap_enabled = 1;
                        if (strcmp(key, "signal_mode") == 0 &&
                            strcmp(val, "sigchld") == 0)
                            signal_mode = 1;
                    }
                }
                if (db_final)
                    db_final(stmt);
            }
            if (db_close)
                db_close(db);
        }
    }

    if (reap_enabled && signal_mode)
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
        usleep(300000);
    }
    return 0;
}