#include "CSystemResolver.h"

#include <netdb.h>
#include <netinet/in.h>
#include <resolv.h>
#include <string.h>
#include <sys/socket.h>

#if defined(__APPLE__)

static int format_address(const union res_sockaddr_union *server, char *output) {
    const struct sockaddr *address = (const struct sockaddr *)server;
    socklen_t length = sizeof(server->sin);
    if (address->sa_family == AF_INET6) {
        length = sizeof(server->sin6);
    }
    return getnameinfo(address, length, output, STILLHEDGE_ADDRESS_LENGTH, NULL, 0, NI_NUMERICHOST) == 0;
}

int stillhedge_read_resolvers(char *addresses) {
    struct __res_state state;
    union res_sockaddr_union servers[STILLHEDGE_MAXIMUM_RESOLVERS];
    memset(&state, 0, sizeof(state));
    if (res_ninit(&state) != 0) {
        return 0;
    }
    int found = res_getservers(&state, servers, STILLHEDGE_MAXIMUM_RESOLVERS);
    int count = 0;
    for (int index = 0; index < found; index++) {
        count += format_address(&servers[index], addresses + count * STILLHEDGE_ADDRESS_LENGTH);
    }
    res_ndestroy(&state);
    return count;
}

#else

int stillhedge_read_resolvers(char *addresses) {
    struct __res_state state;
    memset(&state, 0, sizeof(state));
    if (res_ninit(&state) != 0) {
        return 0;
    }
    int count = 0;
    for (int index = 0; index < state.nscount && index < STILLHEDGE_MAXIMUM_RESOLVERS; index++) {
        const struct sockaddr *address = (const struct sockaddr *)&state.nsaddr_list[index];
        count += getnameinfo(address, sizeof(struct sockaddr_in), addresses + count * STILLHEDGE_ADDRESS_LENGTH, STILLHEDGE_ADDRESS_LENGTH, NULL, 0,
                             NI_NUMERICHOST) == 0;
    }
    res_nclose(&state);
    return count;
}

#endif
