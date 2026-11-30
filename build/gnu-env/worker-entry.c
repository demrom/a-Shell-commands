// Run a WASI command in a separate a-Shell worker and return its wait status.
#define _POSIX_C_SOURCE 200809L
#include <errno.h>
#include <spawn.h>
#include <stdio.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>

extern char **environ;

int main(int argc, char **argv) {
    if (argc < 2) {
        fputs("usage: worker-entry COMMAND [ARG ...]\n", stderr);
        return 2;
    }
    pid_t child;
    int error = posix_spawn(&child, argv[1], NULL, NULL, argv + 1, environ);
    if (error) {
        fprintf(stderr, "%s: %s\n", argv[1], strerror(error));
        return error == ENOENT ? 127 : 126;
    }
    int status;
    pid_t result;
    do {
        result = waitpid(child, &status, 0);
    } while (result < 0 && errno == EINTR);
    if (result != child) {
        perror("worker-entry: waitpid");
        return 125;
    }
    if (WIFEXITED(status)) return WEXITSTATUS(status);
    if (WIFSIGNALED(status)) return 128 + WTERMSIG(status);
    return 125;
}
