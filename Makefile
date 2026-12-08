tevs-objs := tevs_main.o
obj-m += tevs.o

KDIR = ~/imx95-var-dart-linux/
PWD = $(shell pwd)
BUILD = $(shell pwd)/build/

all:
	mkdir -p $(BUILD)
	make -j$(nproc) -C $(KDIR) M=$(PWD) MO=$(BUILD) modules
	rm -f $(BUILD)/source

clean:
	make -C $(KDIR) M=$(PWD) MO=$(BUILD) clean
	rm -f $(BUILD)/source
