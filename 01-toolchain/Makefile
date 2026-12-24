CROSS_COMPILE ?=
CC = $(CROSS_COMPILE)gcc

CFLAGS = -Wall -Wextra -O2

TARGET = hello
LIB = libmessage.so

.PHONY: all clean

all: $(TARGET) $(LIB)

# Compile the library object
message.o: message.c message.h
	$(CC) $(CFLAGS) -fPIC -c message.c -o $@

# Create the shared library
$(LIB): message.o
	$(CC) -shared $^ -o $@

# Compile the application object
main.o: main.c message.h
	$(CC) $(CFLAGS) -c main.c -o $@

# Link the application against the shared library
$(TARGET): main.o $(LIB)
	$(CC) main.o -L. -lmessage -Wl,-rpath,'$$ORIGIN' -o $@

# Remove generated files
clean:
	rm -f $(TARGET) $(LIB) *.o