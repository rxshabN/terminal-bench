include .linker-flags
include .extra-flags

CC=gcc
CFLAGS=-Wall

all: payment-gateway

payment-gateway: main.c liblegacy.a libcompat.a libmodern_crypto.a libcrypto_adapter.a signature_shim.o
	$(CC) $(CFLAGS) main.c signature_shim.o -L. $(LDFLAGS) -o payment-gateway

clean:
	rm -f payment-gateway