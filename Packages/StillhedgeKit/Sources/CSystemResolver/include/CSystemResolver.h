#ifndef C_SYSTEM_RESOLVER_H
#define C_SYSTEM_RESOLVER_H

#include <stddef.h>

#define STILLHEDGE_ADDRESS_LENGTH 64
#define STILLHEDGE_MAXIMUM_RESOLVERS 8

int stillhedge_read_resolvers(char *addresses);

#endif
