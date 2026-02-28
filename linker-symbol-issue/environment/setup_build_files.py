bo = "override LDFLAGS = -llegacy\n"
open('/opt/gateway/.build-overrides', 'w').write(bo)

lf = "LDFLAGS = -llegacy -lcompat -lmodern_crypto -lcrypto_adapter\n"
open('/opt/gateway/.linker-flags', 'w').write(lf)

ef = "LDFLAGS = -llegacy\n"
open('/opt/gateway/.extra-flags', 'w').write(ef)

mk = (
    "include .build-overrides\n"
    "include .linker-flags\n"
    "include .extra-flags\n"
    "\n"
    "CC=gcc\n"
    "CFLAGS=-Wall\n"
    "\n"
    "all: payment-gateway\n"
    "\n"
    "payment-gateway: main.c liblegacy.a libcompat.a libmodern_crypto.a libcrypto_adapter.a signature_shim.o\n"
    "\t$(CC) $(CFLAGS) main.c signature_shim.o -L. $(LDFLAGS) -o payment-gateway\n"
    "\n"
    "clean:\n"
    "\trm -f payment-gateway\n"
)
open('/opt/gateway/Makefile', 'w').write(mk)