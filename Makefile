CC      = gcc
CFLAGS  = -std=c11 -Wall -Wextra -Wpedantic -Wconversion -Wshadow -Wstrict-prototypes -g
SRC     = main.c

# On Windows (MinGW), the output gets a .exe suffix automatically.
# MSVC: cl /std:c11 /W4 main.c

.PHONY: all debug test test-full clean

all: nutritracker

nutritracker: $(SRC)
	$(CC) $(CFLAGS) $(SRC) -o $@

debug: nutritracker-debug

nutritracker-debug: $(SRC)
	$(CC) -std=c11 -Wall -Wextra -Wpedantic -g \
	    -fsanitize=address,undefined -fno-omit-frame-pointer $(SRC) -o $@

test: nutritracker
	@bash tests/smoke.sh

test-full: nutritracker
	@bash tests/run_tests.sh

clean:
	rm -f nutritracker nutritracker-debug nutritracker.exe nutritracker-debug.exe
