CC ?= aarch64-linux-gnu-gcc
CFLAGS ?= -O2 -Wall -Wextra -Werror -std=gnu11

all: bin/pulse-reclaim-aarch64

bin/pulse-reclaim-aarch64: src/pulse-reclaim.c
	mkdir -p bin
	$(CC) -static $(CFLAGS) $< -o $@
	$(CROSS_COMPILE)strip $@

host:
	mkdir -p bin
	gcc $(CFLAGS) src/pulse-reclaim.c -o bin/pulse-reclaim-host
	bin/pulse-reclaim-host --self-test

clean:
	rm -f bin/pulse-reclaim-aarch64 bin/pulse-reclaim-host
