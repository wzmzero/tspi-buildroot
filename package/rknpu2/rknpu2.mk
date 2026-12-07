################################################################################
#
# rknpu2
#
################################################################################

# Individual files of the toolkit; the full repository carries GBs of wheels.
RKNPU2_VERSION = 2.3.2
RKNPU2_RAW = https://raw.githubusercontent.com/airockchip/rknn-toolkit2/v$(RKNPU2_VERSION)/rknpu2
RKNPU2_SITE = $(RKNPU2_RAW)/runtime/Linux/librknn_api/aarch64
RKNPU2_SOURCE = librknnrt.so
RKNPU2_EXTRA_DOWNLOADS = \
	$(RKNPU2_RAW)/runtime/Linux/librknn_api/include/rknn_api.h \
	$(RKNPU2_RAW)/runtime/Linux/librknn_api/include/rknn_custom_op.h \
	$(RKNPU2_RAW)/runtime/Linux/librknn_api/include/rknn_matmul_api.h \
	$(RKNPU2_RAW)/runtime/Linux/rknn_server/aarch64/usr/bin/rknn_server \
	$(RKNPU2_RAW)/examples/rknn_benchmark/src/rknn_benchmark.cpp \
	$(RKNPU2_RAW)/examples/rknn_benchmark/src/cnpy/cnpy.cpp \
	$(RKNPU2_RAW)/examples/rknn_benchmark/src/cnpy/cnpy.h \
	$(RKNPU2_RAW)/examples/3rdparty/stb/stb_image.h \
	$(RKNPU2_RAW)/examples/3rdparty/stb/stb_image_resize.h \
	$(RKNPU2_RAW)/examples/rknn_mobilenet_demo/model/RK3566_RK3568/mobilenet_v1.rknn
RKNPU2_LICENSE = Rockchip proprietary (runtime), BSD-3-Clause (examples)
RKNPU2_INSTALL_STAGING = YES

define RKNPU2_EXTRACT_CMDS
	mkdir -p $(@D)/include $(@D)/src/cnpy $(@D)/3rdparty/stb
	cp $(RKNPU2_DL_DIR)/librknnrt.so $(RKNPU2_DL_DIR)/rknn_server \
		$(RKNPU2_DL_DIR)/mobilenet_v1.rknn $(@D)/
	cp $(RKNPU2_DL_DIR)/rknn_*.h $(@D)/include/
	cp $(RKNPU2_DL_DIR)/rknn_benchmark.cpp $(@D)/src/
	cp $(RKNPU2_DL_DIR)/cnpy.cpp $(RKNPU2_DL_DIR)/cnpy.h $(@D)/src/cnpy/
	cp $(RKNPU2_DL_DIR)/stb_image.h $(RKNPU2_DL_DIR)/stb_image_resize.h $(@D)/3rdparty/stb/
endef

define RKNPU2_BUILD_CMDS
	$(TARGET_CXX) $(TARGET_CXXFLAGS) -std=c++14 \
		-I$(@D)/include -I$(@D)/3rdparty \
		$(@D)/src/rknn_benchmark.cpp $(@D)/src/cnpy/cnpy.cpp \
		-o $(@D)/rknn_benchmark $(TARGET_LDFLAGS) -L$(@D) -lrknnrt
endef

define RKNPU2_INSTALL_STAGING_CMDS
	$(INSTALL) -D -m 0755 $(@D)/librknnrt.so $(STAGING_DIR)/usr/lib/librknnrt.so
	$(INSTALL) -d $(STAGING_DIR)/usr/include
	$(INSTALL) -m 0644 $(@D)/include/rknn_*.h $(STAGING_DIR)/usr/include/
endef

define RKNPU2_INSTALL_TARGET_CMDS
	$(INSTALL) -D -m 0755 $(@D)/librknnrt.so $(TARGET_DIR)/usr/lib/librknnrt.so
	$(INSTALL) -D -m 0755 $(@D)/rknn_server $(TARGET_DIR)/usr/bin/rknn_server
	$(INSTALL) -D -m 0755 $(@D)/rknn_benchmark $(TARGET_DIR)/usr/bin/rknn_benchmark
	$(INSTALL) -D -m 0644 $(@D)/mobilenet_v1.rknn \
		$(TARGET_DIR)/usr/share/rknn/mobilenet_v1.rknn
endef

$(eval $(generic-package))
