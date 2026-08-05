#***************************************************************************************
# Copyright (c) 2026
#
# A small tool to dump FUNC symbols of a riscv32 ELF file
#**************************************************************************************/

CFLAGS := -Wall -Werror -O2 -g

elfsym: elfsym.c
	$(CC) $(CFLAGS) -o $@ $<

clean:
	rm -f elfsym

.PHONY: clean
