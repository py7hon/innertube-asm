NASM   ?= nasm
CC     ?= gcc
TARGET  = innertube-asm
SRC     = innertube.asm $(wildcard src/*.inc)

all: $(TARGET)

$(TARGET): $(SRC)
	$(NASM) -f elf64 innertube.asm -o innertube.o
	$(CC) innertube.o -o $(TARGET) -l:libcurl.so.4
	rm -f innertube.o

libinnertube.so: $(SRC)
	$(NASM) -f elf64 innertube.asm -o innertube.o
	$(CC) -shared innertube.o -o libinnertube.so -l:libcurl.so.4
	rm -f innertube.o

test: $(TARGET)
	python3 tests/test.py --bin ./$(TARGET)

bench: $(TARGET)
	python3 tests/bench.py --bin ./$(TARGET)

clean:
	rm -f innertube.o $(TARGET) libinnertube.so

.PHONY: all test bench clean
