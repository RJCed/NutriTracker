# NutriTracker — Agent Instructions

## Overview

Terminal-based nutrition and diet management system. Single-file C11 program
(`main.c`), standard libraries only, no external dependencies. Persists data
in plain CSV files under `data/`.

## Stack

- Language: C11
- Compiler: GCC 13+ (developed on Linux)
- Build: `gcc` directly or `make` (see Makefile)
- No package manager, no external libraries, no database engine

## Layout

```
main.c              — entire application (single translation unit)
data/               — runtime CSV data (foods.csv, food_log.csv, settings.csv)
tests/smoke.sh      — basic smoke test (11 checks, piped stdin)
tests/run_tests.sh  — comprehensive suite (64 checks, backs up/restores data/)
Makefile            — build targets (all, debug, test, test-full, clean)
README.md           — user-facing docs
AGENTS.md           — this file
```

## Conventions

- C11, strict warnings: `-Wall -Wextra -Wpedantic -Wconversion -Wshadow -Wstrict-prototypes`
- Fixed-size static arrays only — no `malloc`/`free`, no dynamic allocation
- All file I/O is atomic: write to `*.csv.tmp`, then `rename()` over the original
- CSV has no quoting; food names reject commas/quotes on input and on load
- User input is never used as a file path
- Run from project root so `data/` is found; the program does not create directories

## Build & Test Commands

```sh
make            # strict build -> ./nutritracker
make debug      # ASan+UBSan build -> ./nutritracker-debug
make test       # quick smoke test (11 checks)
make test-full  # full test suite (64 checks, auto backup/restore data/)
make clean      # remove binaries
```

## Key Constraints

- Never delete or overwrite existing CSV files; a corrupted file is reported, not replaced
- Capacities: 100 foods, 200 log entries (compile-time constants in main.c)
- Dates use local system timezone; daily report covers current date only
- Preserve the single-file architecture — do not split main.c into multiple files
  unless explicitly asked
